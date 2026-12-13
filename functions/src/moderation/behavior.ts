/**
 * Tayfa — Şüpheli Davranış Tespiti
 * ------------------------------------------------------------------
 * Sinyaller:
 *   mass_dm          : kısa sürede çok sayıda farklı kişiye birebir mesaj
 *   velocity         : dakikada anormal mesaj hızı
 *   pii_repeat       : tekrarlayan kişisel bilgi / dış platform denemesi
 *   night_activity   : gece sessiz saatlerinde ısrarlı kullanım
 *   age_inconsistency: yaş yalanı kalıbı
 *   new_account_rush : yeni hesap + hızlı arkadaş toplama
 *
 * Skor 0-100. >= 60 → otomatik uyarı + moderatör kaydı.
 */

import { Firestore } from 'firebase-admin/firestore';

export interface BehaviorResult {
  score: number;
  flags: string[];
  action: 'none' | 'warn' | 'review' | 'suspend';
}

const WINDOW_MS = 10 * 60 * 1000;
const DAY_MS = 24 * 60 * 60 * 1000;

export async function evaluateBehavior(
  db: Firestore,
  uid: string,
  extra: { reason?: string; categories?: string[] } = {}
): Promise<BehaviorResult> {
  const now = Date.now();
  const flags: string[] = [];
  let score = 0;

  const statsRef = db.collection('moderationStats').doc(uid);
  const [statsSnap, userSnap] = await Promise.all([
    statsRef.get(),
    db.collection('users').doc(uid).get(),
  ]);

  const stats = statsSnap.exists ? statsSnap.data()! : {};
  const user = userSnap.exists ? userSnap.data()! : {};

  // --- 1) Mesaj hızı (10 dk penceresi) ---
  const recent: number[] = (stats.recentTimestamps ?? []).filter((t: number) => now - t < WINDOW_MS);
  recent.push(now);
  if (recent.length > 25) {
    flags.push('velocity');
    score += 30;
  }

  // --- 2) Aynı gün farklı kişilere DM ---
  const recipients: Record<string, number> = { ...(stats.dailyRecipients ?? {}) };
  if (extra.reason) {
    const key = extra.reason;
    recipients[key] = (recipients[key] ?? 0) + 1;
  }
  const recipientCount = Object.keys(recipients).length;
  if (recipientCount > 6) {
    flags.push('mass_dm');
    score += 25;
  }

  // --- 3) Kişisel bilgi / dış platform tekrarı (7 gün) ---
  const piiHits: number[] = (stats.piiHits ?? []).filter((t: number) => now - t < 7 * DAY_MS);
  if (extra.categories) {
    const risky = extra.categories.filter((c) =>
      ['pii_phone', 'pii_social', 'pii_address', 'pii_school', 'off_platform', 'pii_solicit', 'link'].includes(c)
    );
    if (risky.length > 0) piiHits.push(now);
  }
  if (piiHits.length >= 3) {
    flags.push('pii_repeat');
    score += 35;
  } else if (piiHits.length === 2) {
    score += 15;
  }

  // --- 4) Gece aktivitesi (02:00 - 06:00 TR) ---
  const trHour = new Date(now + 3 * 60 * 60 * 1000).getUTCHours();
  if (trHour >= 2 && trHour < 6) {
    flags.push('night_activity');
    score += 10;
  }

  // --- 5) Yaş tutarsızlığı ---
  if (extra.categories?.includes('age_lie')) {
    flags.push('age_inconsistency');
    score += 45;
  }

  // --- 6) Yeni hesap + hızlı arkadaş toplama ---
  const createdAt = user.createdAt?.toMillis?.() ?? now;
  const ageHours = (now - createdAt) / 3_600_000;
  const friendCount = (user.friendCount ?? 0) as number;
  if (ageHours < 24 && friendCount >= 8) {
    flags.push('new_account_rush');
    score += 20;
  }

  score = Math.min(100, score);
  const action: BehaviorResult['action'] =
    score >= 75 ? 'suspend' : score >= 60 ? 'review' : score >= 35 ? 'warn' : 'none';

  await statsRef.set(
    {
      recentTimestamps: recent,
      dailyRecipients: recipients,
      piiHits,
      lastScore: score,
      lastFlags: flags,
      lastEvaluatedAt: now,
      action,
    },
    { merge: true }
  );

  return { score, flags, action };
}
