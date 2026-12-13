/**
 * Tayfa — HTTPS Callable Fonksiyonlar
 * ------------------------------------------------------------------
 *  requestParentApproval  : genç → onay kodu + ebeveyne e-posta
 *  approveParentConsent   : ebeveyn → çocukla eşleşme (KVKK rıza kaydı)
 *  getMatchSuggestions    : ±1 yaş + ortak ilgi, sunucu tarafı eşleştirme
 *  recordUsage            : günlük kullanım sayacı
 *  freezeChildAccount     : ebeveyn → anında dondur/aç
 *  deleteChildAccount     : ebeveyn → tüm verileri sil (KVKK m.7)
 *  moderatorAction        : moderatör → şikayet kararı
 */

import { onCall, HttpsError } from 'firebase-functions/v2/https';
import { logger } from 'firebase-functions';
import { FieldValue, Firestore } from 'firebase-admin/firestore';
import { getAuth } from 'firebase-admin/auth';
import { randomBytes, randomInt } from 'crypto';
import { SENDGRID_API_KEY, sendMail, parentApprovalEmail } from './mail';
import { notifyParent } from './triggers';

const REGION = 'europe-west1';
const WEB_BASE = process.env.WEB_BASE_URL || 'https://tayfa-three.vercel.app';

function db(): Firestore {
  return require('firebase-admin/firestore').getFirestore();
}

export function calculateAge(birthDate: Date, now = new Date()): number {
  let age = now.getFullYear() - birthDate.getFullYear();
  const m = now.getMonth() - birthDate.getMonth();
  if (m < 0 || (m === 0 && now.getDate() < birthDate.getDate())) age--;
  return age;
}

async function requireTeen(uid: string) {
  const snap = await db().collection('users').doc(uid).get();
  if (!snap.exists) throw new HttpsError('not-found', 'Profil bulunamadı.');
  const u = snap.data()!;
  if (u.role !== 'teen') throw new HttpsError('permission-denied', 'Bu işlem yalnızca genç hesapları içindir.');
  return u;
}

async function requireParentOf(uid: string, childUid: string) {
  const link = await db().collection('parentLinks').doc(childUid).get();
  if (!link.exists || link.data()?.parentUid !== uid || link.data()?.status !== 'active') {
    throw new HttpsError('permission-denied', 'Bu çocuk hesabı size bağlı değil.');
  }
}

/* ------------------------------------------------------------------ */
/* 1. EBEVEYN ONAY TALEBİ                                              */
/* ------------------------------------------------------------------ */
export const requestParentApproval = onCall(
  { region: REGION, secrets: [SENDGRID_API_KEY] },
  async (request) => {
    const uid = request.auth?.uid;
    if (!uid) throw new HttpsError('unauthenticated', 'Giriş yapmalısınız.');

    const user = await requireTeen(uid);
    if (user.parentApproved === true) {
      return { alreadyApproved: true };
    }

    const parentEmail = (user.parentEmail as string | undefined)?.toLowerCase();
    if (!parentEmail || !parentEmail.includes('@')) {
      throw new HttpsError('invalid-argument', 'Geçerli bir ebeveyn e-postası gerekli.');
    }

    // Aynı çocuk için bekleyen onay varsa onu tazele
    const existing = await db()
      .collection('parentConsents')
      .where('childId', '==', uid)
      .where('status', '==', 'pending')
      .limit(1)
      .get();

    const code = String(randomInt(100000, 999999));
    const token = randomBytes(24).toString('hex');

    const payload = {
      childId: uid,
      childNickname: user.nickname ?? 'Bir genç',
      parentEmail,
      consentCode: code,
      token,
      status: 'pending',
      version: 'kvkk-1.0',
      createdAt: FieldValue.serverTimestamp(),
      expiresAt: new Date(Date.now() + 7 * 24 * 3600 * 1000),
    };

    if (existing.empty) {
      await db().collection('parentConsents').add(payload);
    } else {
      await existing.docs[0].ref.set(payload, { merge: false });
    }

    const mail = parentApprovalEmail({
      parentEmail,
      childNickname: user.nickname ?? 'Bir genç',
      approveUrl: `${WEB_BASE}/onay.html?token=${token}&code=${code}&action=approve`,
      rejectUrl: `${WEB_BASE}/onay.html?token=${token}&code=${code}&action=reject`,
      code,
    });

    const sent = await sendMail(mail);
    logger.info(`[consent] ${uid} → ${parentEmail} sent=${sent}`);

    return { code, sent, parentEmail };
  }
);

/* ------------------------------------------------------------------ */
/* 2. EBEVEYN ONAYI                                                    */
/* ------------------------------------------------------------------ */
export const approveParentConsent = onCall({ region: REGION }, async (request) => {
  const parentUid = request.auth?.uid;
  const parentEmail = request.auth?.token.email?.toLowerCase();
  if (!parentUid || !parentEmail) throw new HttpsError('unauthenticated', 'Ebeveyn girişi gerekli.');

  const code = String(request.data?.consentCode ?? '').trim();
  if (!/^\d{6}$/.test(code)) throw new HttpsError('invalid-argument', '6 haneli kod girin.');

  const parentDoc = await db().collection('users').doc(parentUid).get();
  if (!parentDoc.exists || parentDoc.data()?.role !== 'parent') {
    throw new HttpsError('permission-denied', 'Bu hesap ebeveyn hesabı değil.');
  }

  const q = await db()
    .collection('parentConsents')
    .where('consentCode', '==', code)
    .where('status', '==', 'pending')
    .limit(1)
    .get();

  if (q.empty) throw new HttpsError('not-found', 'Geçersiz veya kullanılmış onay kodu.');

  const consentDoc = q.docs[0];
  const consent = consentDoc.data();

  // Kod yalnızca bildirilen ebeveyn e-postasından kullanılabilir.
  if (consent.parentEmail !== parentEmail) {
    throw new HttpsError('permission-denied', 'Bu kod, kayıtta bildirilen ebeveyn e-postasına ait değil.');
  }

  const childId: string = consent.childId;

  // Bir çocuğun yalnızca bir ebeveyn hesabı olabilir
  const existingLink = await db().collection('parentLinks').doc(childId).get();
  if (existingLink.exists && existingLink.data()?.parentUid !== parentUid) {
    throw new HttpsError('already-exists', 'Bu hesap başka bir ebeveynle eşleşmiş.');
  }

  const batch = db().batch();

  batch.update(consentDoc.ref, {
    status: 'approved',
    parentUid,
    approvedAt: FieldValue.serverTimestamp(),
    ipHash: request.rawRequest?.ip ?? null,
    userAgent: String(request.rawRequest?.headers?.['user-agent'] ?? '').slice(0, 200),
  });

  batch.set(db().collection('parentLinks').doc(childId), {
    childId,
    parentUid,
    parentEmail,
    status: 'active',
    createdAt: FieldValue.serverTimestamp(),
  });

  batch.update(db().collection('users').doc(childId), {
    parentApproved: true,
    parentUid,
    status: 'active',
    approvedAt: FieldValue.serverTimestamp(),
  });

  batch.set(db().collection('parentControls').doc(childId), {
    childId,
    parentUid,
    dailyLimitMinutes: 60,
    quietStart: 2200,
    quietEnd: 700,
    requireFriendApproval: true,
    allowDirectMessages: false,
    frozen: false,
    todaySeconds: 0,
    todayDate: new Date().toISOString().slice(0, 10),
    createdAt: FieldValue.serverTimestamp(),
  });

  await batch.commit();

  await notifyParent(
    db(), parentUid, childId, 'child_linked',
    'Çocuğunuz Tayfa hesabına bağlandı',
    'Artık arkadaş listesini, kullanım süresini ve güvenlik uyarılarını panelden görebilirsiniz.',
    'low'
  );

  return { success: true, childId };
});

/* ------------------------------------------------------------------ */
/* 3. EŞLEŞTİRME ÖNERİLERİ (sunucu tarafı)                             */
/* ------------------------------------------------------------------ */
export const getMatchSuggestions = onCall({ region: REGION, cors: true }, async (request) => {
  const uid = request.auth?.uid;
  if (!uid) throw new HttpsError('unauthenticated', 'Giriş yapmalısınız.');

  const me = await requireTeen(uid);
  if (me.status !== 'active' || me.parentApproved !== true) {
    throw new HttpsError('failed-precondition', 'Hesabınız henüz aktif değil.');
  }

  const myAge: number = me.age;
  const myInterests: string[] = me.interests ?? [];
  const limit = Math.min(Number(request.data?.limit ?? 20), 40);

  if (!myInterests.length) return { suggestions: [] };

  // ±1 yaş, aktif, onaylı; ilgi alanı kesişimi
  const snap = await db()
    .collection('users')
    .where('role', '==', 'teen')
    .where('status', '==', 'active')
    .where('age', 'in', [myAge - 1, myAge, myAge + 1].filter((a) => a >= 14 && a <= 16))
    .limit(120)
    .get();

  // Engellenenler, mevcut arkadaşlar ve daha önce kaydırılanlar
  const [blockedSnap, friendsSnap, pendingSnap, swipedSnap] = await Promise.all([
    db().collection('users').doc(uid).collection('blocked').get(),
    db().collection('users').doc(uid).collection('friends').get(),
    db().collection('friendRequests').where('fromUid', '==', uid).where('status', '==', 'pending').get(),
    db().collection('users').doc(uid).collection('swiped').get(),
  ]);
  const blocked = new Set(blockedSnap.docs.map((d) => d.id));
  const known = new Set([
    ...friendsSnap.docs.map((d) => d.id),
    ...pendingSnap.docs.map((d) => d.data().toUid as string),
    ...swipedSnap.docs.map((d) => d.id),
  ]);

  const results = snap.docs
    .filter((d) => d.id !== uid)
    .map((d) => {
      const u = d.data();
      const shared: string[] = (u.interests ?? []).filter((i: string) => myInterests.includes(i));
      return {
        uid: d.id,
        nickname: u.nickname ?? 'Tayfa üyesi',
        avatarId: u.avatarId ?? 'avatar_1',
        age: u.age,
        bio: u.bio ?? '',
        interests: u.interests ?? [],
        sharedInterests: shared,
        score: shared.length * 10 - Math.abs((u.age as number) - myAge) * 5,
      };
    })
    .filter((u) => !blocked.has(u.uid) && !known.has(u.uid) && u.sharedInterests.length > 0)
    .sort((a, b) => b.score - a.score)
    .slice(0, limit);

  return { suggestions: results };
});

/* ------------------------------------------------------------------ */
/* 4. KULLANIM SÜRESİ                                                  */
/* ------------------------------------------------------------------ */
export const recordUsage = onCall({ region: REGION }, async (request) => {
  const uid = request.auth?.uid;
  if (!uid) throw new HttpsError('unauthenticated', 'Giriş yapmalısınız.');

  const seconds = Math.min(Math.max(Number(request.data?.seconds ?? 30), 1), 120);
  const dbi = db();
  const ref = dbi.collection('parentControls').doc(uid);
  const snap = await ref.get();
  const today = new Date().toISOString().slice(0, 10);

  if (!snap.exists) return { allowed: true };

  const data = snap.data()!;
  const sameDay = data.todayDate === today;
  const total = (sameDay ? (data.todaySeconds ?? 0) : 0) + seconds;

  await ref.set(
    {
      todaySeconds: total,
      todayMinutes: Math.floor(total / 60),
      todayDate: today,
      lastSeenAt: FieldValue.serverTimestamp(),
    },
    { merge: true }
  );

  const limit = data.dailyLimitMinutes ?? 0;
  const blockedByLimit = limit > 0 && total >= limit * 60;

  return {
    allowed: !blockedByLimit && data.frozen !== true,
    minutesUsed: Math.floor(total / 60),
    limitMinutes: limit,
  };
});

/* ------------------------------------------------------------------ */
/* 5. DONDUR / AÇ                                                      */
/* ------------------------------------------------------------------ */
export const freezeChildAccount = onCall({ region: REGION }, async (request) => {
  const parentUid = request.auth?.uid;
  if (!parentUid) throw new HttpsError('unauthenticated', 'Giriş yapmalısınız.');

  const childUid = String(request.data?.childUid ?? '');
  const frozen = request.data?.frozen === true;
  await requireParentOf(parentUid, childUid);

  await Promise.all([
    db().collection('parentControls').doc(childUid).set(
      { frozen, frozenAt: FieldValue.serverTimestamp(), frozenBy: parentUid },
      { merge: true }
    ),
    db().collection('users').doc(childUid).set(
      { status: frozen ? 'frozen' : 'active' },
      { merge: true }
    ),
    getAuth().updateUser(childUid, { disabled: frozen }).catch(() => undefined),
  ]);

  return { success: true, frozen };
});

/* ------------------------------------------------------------------ */
/* 6. TÜM VERİLERİ SİL (KVKK m.7)                                      */
/* ------------------------------------------------------------------ */
export const deleteChildAccount = onCall({ region: REGION }, async (request) => {
  const parentUid = request.auth?.uid;
  if (!parentUid) throw new HttpsError('unauthenticated', 'Giriş yapmalısınız.');

  const childUid = String(request.data?.childUid ?? '');
  await requireParentOf(parentUid, childUid);

  const dbi = db();
  const batch = dbi.batch();

  // Mesajlar
  const chats = await dbi.collection('chats').where('participants', 'array-contains', childUid).get();
  for (const c of chats.docs) {
    const msgs = await c.ref.collection('messages').limit(500).get();
    msgs.docs.forEach((m) => batch.delete(m.ref));
    const rest = await c.ref.collection('messages').limit(500).get();
    rest.docs.forEach((m) => batch.delete(m.ref));
    batch.delete(c.ref);
  }

  // Arkadaşlıklar + engeller
  const friends = await dbi.collection('users').doc(childUid).collection('friends').get();
  friends.docs.forEach((f) => batch.delete(f.ref));
  const blocked = await dbi.collection('users').doc(childUid).collection('blocked').get();
  blocked.docs.forEach((b) => batch.delete(b.ref));

  // İstekler, şikayetler, onaylar, kontroller
  const requests = await dbi.collection('friendRequests').where('fromUid', '==', childUid).get();
  requests.docs.forEach((r) => batch.delete(r.ref));
  const requests2 = await dbi.collection('friendRequests').where('toUid', '==', childUid).get();
  requests2.docs.forEach((r) => batch.delete(r.ref));
  const reports = await dbi.collection('reports').where('reportedUserId', '==', childUid).get();
  reports.docs.forEach((r) => batch.delete(r.ref));
  const consents = await dbi.collection('parentConsents').where('childId', '==', childUid).get();
  consents.docs.forEach((c) => batch.delete(c.ref));

  batch.delete(dbi.collection('parentControls').doc(childUid));
  batch.delete(dbi.collection('parentLinks').doc(childUid));
  batch.delete(dbi.collection('moderationStats').doc(childUid));
  batch.delete(dbi.collection('users').doc(childUid));

  await batch.commit();

  await getAuth().deleteUser(childUid).catch((e) => logger.warn('auth delete', e));

  await dbi.collection('deletionLog').add({
    parentUid,
    childUidHash: randomBytes(8).toString('hex'),
    requestedAt: FieldValue.serverTimestamp(),
    reason: 'kvkk_madde_7',
    completed: true,
  });

  return { success: true };
});

/* ------------------------------------------------------------------ */
/* 7. MODERATÖR AKSİYONU                                               */
/* ------------------------------------------------------------------ */
export const moderatorAction = onCall({ region: REGION }, async (request) => {
  const uid = request.auth?.uid;
  if (!uid) throw new HttpsError('unauthenticated', 'Giriş yapmalısınız.');

  const mod = await db().collection('users').doc(uid).get();
  if (mod.data()?.role !== 'moderator') throw new HttpsError('permission-denied', 'Yetkisiz.');

  const { reportId, action, note } = request.data ?? {};
  if (!reportId || !['dismiss', 'warn', 'suspend', 'delete_message'].includes(action)) {
    throw new HttpsError('invalid-argument', 'Geçersiz işlem.');
  }

  const reportRef = db().collection('reports').doc(String(reportId));
  const reportSnap = await reportRef.get();
  if (!reportSnap.exists) throw new HttpsError('not-found', 'Şikayet bulunamadı.');
  const report = reportSnap.data()!;

  await reportRef.update({
    status: action === 'dismiss' ? 'dismissed' : 'resolved',
    resolution: action,
    moderatorNote: String(note ?? '').slice(0, 500),
    resolvedBy: uid,
    resolvedAt: FieldValue.serverTimestamp(),
  });

  if (action === 'suspend') {
    await db().collection('users').doc(report.reportedUserId).set(
      { status: 'suspended', suspendedReason: 'moderator_action' },
      { merge: true }
    );
    await getAuth().updateUser(report.reportedUserId, { disabled: true }).catch(() => undefined);
  }

  await db().collection('moderationActions').add({
    reportId,
    action,
    note: String(note ?? '').slice(0, 500),
    targetUid: report.reportedUserId,
    moderatorUid: uid,
    createdAt: FieldValue.serverTimestamp(),
  });

  return { success: true };
});
