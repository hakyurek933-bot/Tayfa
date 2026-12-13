/**
 * Tayfa — ilgi alanı odalarını oluşturur.
 *
 * Kullanım:
 *   1) Firebase Console → Proje Ayarları → Hizmet Hesapları → Yeni özel anahtar
 *      → serviceAccountKey.json indir → bu klasöre koy.
 *   2) npm init -y && npm i firebase-admin
 *   3) node seed-rooms.js
 *
 * Odaları yalnızca moderatör açar; bu script admin SDK kullanır.
 */

const admin = require('firebase-admin');
const serviceAccount = require('./serviceAccountKey.json');

admin.initializeApp({ credential: admin.credential.cert(serviceAccount) });
const db = admin.firestore();

const ROOMS = [
  { id: 'oyun', name: 'Oyun Odası', emoji: '🎮', interest: 'oyun', description: 'Oyunlar, stratejiler, yeni çıkanlar' },
  { id: 'muzik', name: 'Müzik Kutusu', emoji: '🎧', interest: 'muzik', description: 'Dinlediğin şarkılar, gruplar, çalma listeleri' },
  { id: 'spor', name: 'Spor Salonu', emoji: '⚽', interest: 'spor', description: 'Maçlar, antrenmanlar, favori takımlar' },
  { id: 'kitap', name: 'Kitaplık', emoji: '📚', interest: 'kitap', description: 'Okuduğun kitaplar ve öneriler' },
  { id: 'cizim', name: 'Çizim Atölyesi', emoji: '🎨', interest: 'cizim', description: 'Karalama, teknik, ilham' },
  { id: 'kodlama', name: 'Kod Köşesi', emoji: '💻', interest: 'kodlama', description: 'Python, oyun geliştirme, projeler' },
  { id: 'film', name: 'Ekran Başı', emoji: '🎬', interest: 'film', description: 'Dizi ve film sohbeti (spoiler uyarısı!)' },
  { id: 'bilim', name: 'Meraklılar', emoji: '🔬', interest: 'bilim', description: 'Deneyler, sorular, keşifler' },
  { id: 'uzay', name: 'Gökyüzü', emoji: '🚀', interest: 'uzay', description: 'Astronomi, NASA, teleskop' },
  { id: 'anime', name: 'Anime Kulübü', emoji: '🍥', interest: 'anime', description: 'Sezonluk animeler, manga' },
  { id: 'satranc', name: 'Satranç Masası', emoji: '♟️', interest: 'satranc', description: 'Açılışlar, bulmacalar, maçlar' },
  { id: 'hayvan', name: 'Patili Dostlar', emoji: '🐾', interest: 'hayvan', description: 'Evcil hayvanlar ve doğa' },
];

(async () => {
  const batch = db.batch();

  for (const room of ROOMS) {
    batch.set(
      db.collection('rooms').doc(room.id),
      {
        ...room,
        memberCount: 0,
        createdAt: admin.firestore.FieldValue.serverTimestamp(),
        createdBy: 'system',
      },
      { merge: true }
    );
  }

  await batch.commit();
  console.log(`${ROOMS.length} oda oluşturuldu.`);
  process.exit(0);
})().catch((e) => {
  console.error(e);
  process.exit(1);
});
