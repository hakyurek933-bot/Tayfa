/**
 * Tayfa — Zamanlanmış görevler (Europe/Istanbul)
 * ------------------------------------------------------------------
 *  dailyAgeCheck      00:05 → 17 yaşına girenleri arşivle + ebeveyne bildir
 *  resetDailyUsage    00:01 → günlük süre sayacını sıfırla
 *  weeklyParentReport Paz 20:00 → haftalık özet + panel kaydı
 *  purgeExpiredConsents 03:30 → süresi geçmiş onayları sil
 */

import { onSchedule } from 'firebase-functions/v2/scheduler';
import { FieldValue, Firestore } from 'firebase-admin/firestore';
import { getAuth } from 'firebase-admin/auth';
import { logger } from 'firebase-functions';
import { calculateAge } from './callables';
import { notifyParent } from './triggers';

const REGION = 'europe-west1';
const TZ = 'Europe/Istanbul';

function db(): Firestore {
  return require('firebase-admin/firestore').getFirestore();
}

/* ------------------------------------------------------------------ */
export const dailyAgeCheck = onSchedule(
  { schedule: 'every day 00:05', timeZone: TZ, region: REGION, memory: '512MiB' },
  async () => {
    const dbi = db();
    const now = new Date();

    const snap = await dbi
      .collection('users')
      .where('role', '==', 'teen')
      .where('status', 'in', ['active', 'pending_parent'])
      .get();

    logger.info(`[ageCheck] ${snap.size} hesap taranıyor`);

    for (const doc of snap.docs) {
      const u = doc.data();
      const birth = u.birthDate?.toDate?.();
      if (!birth) continue;

      const age = calculateAge(birth, now);

      if (age >= 17) {
        await doc.ref.update({
          status: 'archived',
          age,
          archivedReason: '17_age_limit_reached',
          archivedAt: FieldValue.serverTimestamp(),
        });
        await getAuth().updateUser(doc.id, { disabled: true }).catch(() => undefined);

        const link = await dbi.collection('parentLinks').doc(doc.id).get();
        if (link.exists) {
          await notifyParent(
            dbi,
            link.data()!.parentUid,
            doc.id,
            'account_archived',
            'Hesap otomatik arşivlendi',
            'Çocuğunuz 17 yaşına girdi. Tayfa 14-16 yaş için tasarlandığından hesap arşivlendi. ' +
              'Verilerin silinmesini panelden talep edebilirsiniz.',
            'medium'
          );
        }
      } else if (age !== u.age) {
        await doc.ref.update({ age });
      }
    }
  }
);

/* ------------------------------------------------------------------ */
export const resetDailyUsage = onSchedule(
  { schedule: 'every day 00:01', timeZone: TZ, region: REGION },
  async () => {
    const dbi = db();
    const snap = await dbi.collection('parentControls').get();
    const today = new Date().toISOString().slice(0, 10);
    let n = 0;
    let batch = dbi.batch();

    for (const doc of snap.docs) {
      batch.set(doc.ref, { todaySeconds: 0, todayMinutes: 0, todayDate: today }, { merge: true });
      n++;
      if (n % 400 === 0) {
        await batch.commit();
        batch = dbi.batch();
      }
    }
    await batch.commit();
    logger.info(`[resetDailyUsage] ${n} kayıt sıfırlandı`);
  }
);

/* ------------------------------------------------------------------ */
export const weeklyParentReport = onSchedule(
  { schedule: 'every sunday 20:00', timeZone: TZ, region: REGION, memory: '512MiB' },
  async () => {
    const dbi = db();
    const since = new Date(Date.now() - 7 * 24 * 3600 * 1000);

    const consentSnap = await dbi
      .collection('parentLinks')
      .where('status', '==', 'active')
      .get();

    for (const link of consentSnap.docs) {
      const childId = link.id;
      const parentUid = link.data().parentUid;

      const [userSnap, controlsSnap, friendsSnap, alertsSnap] = await Promise.all([
        dbi.collection('users').doc(childId).get(),
        dbi.collection('parentControls').doc(childId).get(),
        dbi.collection('users').doc(childId).collection('friends').get(),
        dbi
          .collection('parentNotifications')
          .where('parentUid', '==', parentUid)
          .where('childUid', '==', childId)
          .get(),
      ]);

      const user = userSnap.data();
      if (!user) continue;

      const recentAlerts = alertsSnap.docs.filter(
        (d) => (d.data().createdAt?.toDate?.() ?? new Date(0)) > since
      ).length;

      const usageMinutes = controlsSnap.data()?.todayMinutes ?? 0;
      const report = {
        childId,
        parentUid,
        weekStart: since,
        usageMinutes,
        friendCount: friendsSnap.size,
        alertCount: recentAlerts,
        accountStatus: user.status,
        generatedAt: FieldValue.serverTimestamp(),
      };

      await dbi.collection('weeklyReports').doc(childId).set(report);

      await notifyParent(
        dbi,
        parentUid,
        childId,
        'weekly_report',
        'Haftalık Tayfa özeti',
        `Toplam süre: ${usageMinutes} dk • Onaylı arkadaş: ${friendsSnap.size} • Uyarı: ${recentAlerts}`,
        'low'
      );
    }
  }
);

/* ------------------------------------------------------------------ */
export const purgeExpiredConsents = onSchedule(
  { schedule: 'every day 03:30', timeZone: TZ, region: REGION },
  async () => {
    const dbi = db();
    const snap = await dbi
      .collection('parentConsents')
      .where('status', '==', 'pending')
      .where('expiresAt', '<', new Date())
      .get();

    const batch = dbi.batch();
    snap.docs.forEach((d) => batch.delete(d.ref));
    await batch.commit();
    logger.info(`[purgeConsents] ${snap.size} süresi geçmiş onay silindi`);
  }
);
