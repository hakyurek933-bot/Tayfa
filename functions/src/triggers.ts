/**
 * Tayfa — Firestore/Auth tetikleyicileri
 * ------------------------------------------------------------------
 * 1. Mesaj oluşturulunca: filtre → sansür → ebeveyn bildirimi → moderatör kaydı
 * 2. Oda mesajı: aynı filtre, farklı koleksiyon
 * 3. Şikayet: ebeveyne anında bildirim
 * 4. Arkadaşlık isteği: ebeveyn onayı zorunluysa ebeveyne bildirim
 */

import { onDocumentCreated } from 'firebase-functions/v2/firestore';
import { onDocumentWritten } from 'firebase-functions/v2/firestore';
import { logger } from 'firebase-functions';
import { FieldValue, Firestore, Timestamp } from 'firebase-admin/firestore';
import { checkText } from './moderation/textFilter';
import { evaluateBehavior } from './moderation/behavior';

const REGION = 'europe-west1';

function db(): Firestore {
  // firebase-admin index.ts içinde başlatılır
  return require('firebase-admin/firestore').getFirestore();
}

export async function notifyParent(
  dbi: Firestore,
  parentUid: string,
  childUid: string,
  type: string,
  title: string,
  message: string,
  severity: 'low' | 'medium' | 'high' = 'medium'
) {
  if (!parentUid) return;
  await dbi.collection('parentNotifications').add({
    parentUid,
    childUid,
    type,
    title,
    message,
    severity,
    isRead: false,
    createdAt: FieldValue.serverTimestamp(),
  });
  logger.info(`[notify] ${type} → parent ${parentUid}`);
}

async function resolveParent(dbi: Firestore, childUid: string): Promise<string | null> {
  const link = await dbi.collection('parentLinks').doc(childUid).get();
  return link.exists ? (link.data()?.parentUid as string) : null;
}

/* ------------------------------------------------------------------ */
/* 1. BİREBİR / GRUP MESAJI                                            */
/* ------------------------------------------------------------------ */
export const onChatMessageCreated = onDocumentCreated(
  { document: 'chats/{chatId}/messages/{messageId}', region: REGION },
  async (event) => {
    const dbi = db();
    const snap = event.data;
    if (!snap) return;

    const data = snap.data();
    const chatId = event.params.chatId;
    const messageId = event.params.messageId;
    const senderId: string = data.senderId;

    if (!senderId || data.type !== 'text' || typeof data.text !== 'string') {
      await snap.ref.delete();
      return;
    }

    const result = checkText(data.text);

    // Sohbet önizlemesi her durumda güncellenir
    const chatRef = dbi.collection('chats').doc(chatId);
    await chatRef
      .set(
        {
          lastMessage: result.blocked ? '⚠️ Filtrelenen mesaj' : data.text.slice(0, 80),
          lastMessageAt: FieldValue.serverTimestamp(),
        },
        { merge: true }
      )
      .catch(() => undefined);

    if (!result.blocked) return;

    await snap.ref.update({
      text: '⚠️ [Bu mesaj Tayfa güvenlik filtresi tarafından engellendi]',
      isBlocked: true,
      blockReason: result.reason,
      blockedCategories: result.categories,
    });

    const parentUid = await resolveParent(dbi, senderId);
    if (parentUid) {
      await notifyParent(
        dbi,
        parentUid,
        senderId,
        'filter_alert',
        'Güvenlik filtresi uyarısı',
        `Çocuğunuzun bir mesajı filtrelendi: ${result.reason}`,
        result.severity
      );
    }

    await dbi.collection('reports').add({
      reporterId: 'SYSTEM_AUTO_FILTER',
      reporterType: 'system',
      reportedUserId: senderId,
      chatId,
      messageId,
      reason: result.reason,
      categories: result.categories,
      originalText: data.text,
      status: 'pending',
      createdAt: FieldValue.serverTimestamp(),
    });

    const behavior = await evaluateBehavior(dbi, senderId, {
      reason: chatId,
      categories: result.categories,
    });

    if (behavior.action === 'suspend') {
      await dbi.collection('users').doc(senderId).update({
        status: 'suspended',
        suspendedReason: 'auto_behavior_' + behavior.flags.join(','),
      });
      if (parentUid) {
        await notifyParent(
          dbi, parentUid, senderId, 'account_suspended',
          'Hesap askıya alındı',
          'Tayfa güvenlik kuralları gereği hesap geçici olarak askıya alındı. İnceleme sürüyor.',
          'high'
        );
      }
    }
  }
);

/* ------------------------------------------------------------------ */
/* 2. İLGİ ALANI ODASI MESAJI                                          */
/* ------------------------------------------------------------------ */
export const onRoomMessageCreated = onDocumentCreated(
  { document: 'rooms/{roomId}/messages/{messageId}', region: REGION },
  async (event) => {
    const dbi = db();
    const snap = event.data;
    if (!snap) return;

    const data = snap.data();
    if (data.type !== 'text' || typeof data.text !== 'string') {
      await snap.ref.delete();
      return;
    }

    const result = checkText(data.text);
    if (!result.blocked) return;

    await snap.ref.update({
      text: '⚠️ [Bu mesaj Tayfa güvenlik filtresi tarafından engellendi]',
      isBlocked: true,
      blockReason: result.reason,
    });

    await dbi.collection('reports').add({
      reporterId: 'SYSTEM_AUTO_FILTER',
      reporterType: 'system',
      reportedUserId: data.senderId,
      roomId: event.params.roomId,
      messageId: event.params.messageId,
      reason: result.reason,
      categories: result.categories,
      originalText: data.text,
      status: 'pending',
      createdAt: FieldValue.serverTimestamp(),
    });

    const parentUid = await resolveParent(dbi, data.senderId);
    if (parentUid) {
      await notifyParent(
        dbi, parentUid, data.senderId, 'filter_alert',
        'Güvenlik filtresi uyarısı',
        `Çocuğunuzun bir oda mesajı filtrelendi: ${result.reason}`,
        result.severity
      );
    }
  }
);

/* ------------------------------------------------------------------ */
/* 3. ŞİKAYET → EBEVEYNE ANINDA BİLDİRİM                                */
/* ------------------------------------------------------------------ */
export const onReportCreated = onDocumentCreated(
  { document: 'reports/{reportId}', region: REGION },
  async (event) => {
    const dbi = db();
    const snap = event.data;
    if (!snap) return;
    const r = snap.data();
    if (r.reason === 'SYSTEM_AUTO_FILTER') return;

    // Şikayet edilen çocuğun ebeveyni
    const reportedParent = await resolveParent(dbi, r.reportedUserId);
    if (reportedParent) {
      await notifyParent(
        dbi, reportedParent, r.reportedUserId, 'report_against_child',
        'Çocuğunuz hakkında bir şikayet var',
        'Bir kullanıcı çocuğunuzun davranışını bildirdi. Moderatör ekibi inceliyor. Ayrıntılar panelinizde.',
        'high'
      );
    }

    // Şikayet eden çocuğun ebeveyni
    if (r.reporterType === 'teen') {
      const reporterParent = await resolveParent(dbi, r.reporterId);
      if (reporterParent) {
        await notifyParent(
          dbi, reporterParent, r.reporterId, 'report_sent',
          'Şikayetiniz alındı',
          'Çocuğunuz bir kullanıcıyı bildirdi. Tayfa moderasyon ekibi inceliyor.',
          'low'
        );
      }
    }
  }
);

/* ------------------------------------------------------------------ */
/* 4. ARKADAŞLIK İSTEĞİ → EBEVEYN ONAYI                                */
/* ------------------------------------------------------------------ */
export const onFriendRequestCreated = onDocumentCreated(
  { document: 'friendRequests/{requestId}', region: REGION },
  async (event) => {
    const dbi = db();
    const snap = event.data;
    if (!snap) return;
    const req = snap.data();

    const [controlsSnap, fromSnap, toSnap] = await Promise.all([
      dbi.collection('parentControls').doc(req.toUid).get(),
      dbi.collection('users').doc(req.fromUid).get(),
      dbi.collection('users').doc(req.toUid).get(),
    ]);

    // Ebeveyn "yeni arkadaş isteklerini ben onaylayacağım" dediyse istek kilitlenir
    const requireApproval = controlsSnap.data()?.requireFriendApproval === true;
    await snap.ref.update({
      requiresParentApproval: requireApproval,
      parentDecision: requireApproval ? 'pending' : 'auto',
    });

    if (!requireApproval) return;

    const parentUid = await resolveParent(dbi, req.toUid);
    if (!parentUid) return;

    await notifyParent(
      dbi,
      parentUid,
      req.toUid,
      'friend_request_pending',
      'Yeni arkadaş isteği onayınızı bekliyor',
      `${fromSnap.data()?.nickname ?? 'Bir kullanıcı'}, çocuğunuza arkadaşlık isteği gönderdi. Panelden onaylayabilirsiniz.`,
      'medium'
    );
  }
);

/* ------------------------------------------------------------------ */
/* 5. BİREBİR SOHBET ONAYI — çift taraflı ebeveyn izni                 */
/* ------------------------------------------------------------------ */
export const onFriendRequestAnswered = onDocumentWritten(
  { document: 'friendRequests/{requestId}', region: REGION },
  async (event) => {
    const dbi = db();
    const before = event.data?.before.data();
    const after = event.data?.after.data();
    if (!before || !after) return;
    if (before.status === after.status) return;
    if (after.status !== 'accepted') return;

    const { fromUid, toUid } = after;

    // Arkadaşlık iki taraflı yazılır (rules client'a kapalı, admin yazar)
    const batch = dbi.batch();
    batch.set(dbi.collection('users').doc(fromUid).collection('friends').doc(toUid), {
      uid: toUid,
      since: FieldValue.serverTimestamp(),
      approvedByParent: true,
    });
    batch.set(dbi.collection('users').doc(toUid).collection('friends').doc(fromUid), {
      uid: fromUid,
      since: FieldValue.serverTimestamp(),
      approvedByParent: true,
    });
    batch.set(
      dbi.collection('users').doc(fromUid),
      { friendCount: FieldValue.increment(1) },
      { merge: true }
    );
    batch.set(
      dbi.collection('users').doc(toUid),
      { friendCount: FieldValue.increment(1) },
      { merge: true }
    );
    await batch.commit();

    // Çift taraflı ebeveyn izni varsa DM aç
    const [c1, c2] = await Promise.all([
      dbi.collection('parentControls').doc(fromUid).get(),
      dbi.collection('parentControls').doc(toUid).get(),
    ]);
    const dmAllowed =
      c1.data()?.allowDirectMessages === true && c2.data()?.allowDirectMessages === true;

    if (!dmAllowed) return;

    const chatId = [fromUid, toUid].sort().join('_');
    await dbi.collection('chats').doc(chatId).set(
      {
        chatId,
        type: 'dm',
        participants: [fromUid, toUid],
        dmApproved: true,
        dmApprovedAt: FieldValue.serverTimestamp(),
        createdAt: Timestamp.now(),
      },
      { merge: true }
    );
  }
);
