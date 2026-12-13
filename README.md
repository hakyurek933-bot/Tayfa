# Tayfa — 14-16 Yaş Güvenli Arkadaşlık Uygulaması

**Tayfa**, 14, 15 ve 16 yaşındaki gençlerin **ebeveyn kontrolü** ve otomatik
moderasyon altında, **ortak ilgi alanlarına göre arkadaş** edinebildiği mobil
uygulamadır.

> Flört, sevgili bulma, romantik eşleşme **YOKTUR**.
> Fotoğraf/video/dosya/link **YOKTUR**. Konum ve buluşma **YOKTUR**. Reklam **YOKTUR**.

Stack: **Flutter** (iOS + Android) · **Firebase** (Auth, Firestore, Cloud Functions)
· Arayüz tamamen **Türkçe**.

**Canlı site:** <https://tayfa-three.vercel.app>
**Depo:** <https://github.com/hakyurek933-bot/Tayfa>

---

## 1. Hızlı bakış

| Alan | Nasıl |
|---|---|
| Yaş kapısı | Sadece 14-16 kabul. 13 ve altı / 17 ve üstü reddedilir (istemci + sunucu). |
| Ebeveyn onayı | Ebeveyn e-postası → onay kodu/e-posta → ebeveyn kendi hesabını açar → eşleşir. Onaysız hesap **pasif**. |
| Profil | Takma ad, hazır avatar, ilgi alanları, 160 karakter bio. Fotoğraf yükleme yok — web demosunda da aynı kural. |
| Eşleştirme | ±1 yaş farkı + ortak ilgi alanı, sunucu tarafında. |
| Sohbet | Odalar açık; birebir mesaj **iki ebeveyn de izin verirse**. Sadece metin. |
| Filtre | Küfür, taciz, cinsel/flört, telefon, adres, okul, sosyal medya, link, dış platform. |
| Ebeveyn paneli | Arkadaş listesi, süre limiti, sessiz saatler, istek onayı, DM izni, uyarılar, haftalık özet, dondur/sil. |
| Moderatör | Şikayet inceleme, uyarı, askıya alma. |
| 17 yaş | Otomatik arşivleme + ebeveyne bildirim. |
| KVKK | Veri AB bölgesinde, veli açık rızası, tek tuşla tam silme. |

---

## 2. Proje klasör yapısı

```text
tayfa/
├── README.md                      # bu dosya
├── firebase.json                  # emülatör + deploy yapılandırması
├── firestore.rules                # rol bazlı güvenlik kuralları (teen / parent / moderator)
├── firestore.indexes.json         # bileşik indeksler
├── storage.rules                  # medya tamamen kapalı
├── vercel.json                    # tanıtım sitesi (web/) yapılandırması
├── .gitignore
│
├── functions/                     # Cloud Functions (TypeScript, Node 20, europe-west1)
│   ├── package.json
│   ├── tsconfig.json
│   ├── .env.example
│   └── src/
│       ├── index.ts               # giriş noktası
│       ├── callables.ts           # onay, eşleştirme, süre, dondur, sil, moderasyon
│       ├── triggers.ts            # mesaj filtresi, şikayet, arkadaşlık, DM açma
│       ├── scheduled.ts           # yaş arşivi, günlük sıfırlama, haftalık rapor
│       ├── mail.ts                # SendGrid e-posta
│       └── moderation/
│           ├── textFilter.ts      # Türkçe metin filtresi
│           └── behavior.ts        # şüpheli davranış skoru
│
├── lib/                           # Flutter uygulaması
│   ├── main.dart                  # tema + rol/durum yönlendirme
│   ├── constants.dart             # ilgi alanları, avatarlar, kurallar
│   ├── models/user_model.dart     # TayfaUser, ParentControls, ChatMessage, Room
│   ├── services/
│   │   ├── auth_service.dart      # yaş kapısı, kayıt, onay
│   │   ├── safety_filter.dart     # istemci ön filtresi
│   │   ├── social_service.dart    # eşleştirme, arkadaşlık, sohbet, şikayet
│   │   ├── parent_service.dart    # ebeveyn paneli verisi
│   │   └── usage_service.dart     # süre limiti + gece kilidi
│   ├── widgets/tayfa_ui.dart      # ortak arayüz parçaları
│   └── screens/
│       ├── auth_screen.dart       # giriş / kayıt (genç + ebeveyn)
│       ├── pending_screen.dart    # ebeveyn onayı bekleniyor
│       ├── locked_screen.dart     # arşiv / askıya alma
│       ├── onboarding_safety_screen.dart  # ilk açılış güvenlik eğitimi
│       ├── home_screen.dart       # alt menü + kilit ekranı
│       ├── discover_screen.dart   # keşfet
│       ├── chat_screen.dart       # sohbet listesi + birebir sohbet
│       ├── rooms_screen.dart      # ilgi alanı odaları
│       ├── profile_screen.dart    # profil + düzenleme
│       ├── parent_panel_screen.dart
│       └── moderator_screen.dart
│
├── web/                           # Vercel tanıtım sitesi + canlı demolar + yasal sayfalar
│   ├── index.html
│   ├── kaydir.html                # kaydırarak tanışma demosu (hazır avatar pp)
│   ├── hesap.html                 # kayıt/giriş + yaş kapısı + avatar seçimi + bio filtresi
│   ├── dm.html                    # metin DM demosu: filtre + iki ebeveyn anahtarı, medya yok
│   ├── tanisma.html · oyunlar.html · sesli.html · roller.html
│   ├── gizlilik.html              # KVKK / gizlilik politikası
│   ├── kurallar.html
│   ├── hesap-silme.html           # mağaza zorunluluğu
│   ├── onay.html                  # ebeveyn onay linki iniş sayfası
│   ├── avatars.js                 # deterministik SVG hazır avatar üreteci (pp)
│   └── style.css
│
└── docs/
    ├── KURULUM.md                 # adım adım kurulum + yayına alma
    └── FIRESTORE_SEMASI.md        # koleksiyon/alan şeması
```

---

## 3. GitHub'a gönderme

Bu klasörde `.git` var ve `origin` ayarlı. İlk gönderim için:

```bash
echo "# Tayfa" >> README.md
git init
git add README.md
git commit -m "first commit"
git branch -M main
git remote add origin https://github.com/hakyurek933-bot/Tayfa.git
git push -u origin main
```

Tamamını (Flutter + functions + web) göndermek için:

```bash
git add .
git commit -m "Tayfa: Flutter app, Cloud Functions, kurallar, web sitesi"
git push -u origin main
```

> `git` komutu bulunamıyorsa: <https://git-scm.com/download/win> üzerinden kur,
> terminali kapat-aç. Hazır script: `scripts/push-github.ps1`.

Uzak depo zaten ekliyse `git remote set-url origin <url>` ile güncelle.

---

## 4. Vercel — canlı site

Site **yayında**: <https://tayfa-three.vercel.app>

Sayfalar: `/` · `/kaydir.html` · `/hesap.html` · `/dm.html` · `/tanisma.html` ·
`/oyunlar.html` · `/sesli.html` · `/roller.html` · `/gizlilik.html` ·
`/kurallar.html` · `/hesap-silme.html` · `/onay.html`

> Web demoları uygulamadaki güvenlik kurallarıyla birebir aynıdır: fotoğraf/video/dosya
> yükleme yoktur, pp yalnızca hazır avatar, DM yalnızca metin. Yeni sayfa eklerken bu
> kuralı bozma — `storage.rules` medyayı tamamen kapatır.

`tayfa.vercel.app` başka bir hesap tarafından alınmış olduğu için proje
`tayfa-three` adıyla yayınlandı. Kendi alan adını bağlamak istersen:
Vercel → Project → Settings → **Domains** → `tayfa.app` gibi bir alan adı ekle.

**A) Panelden yeniden deploy**
1. <https://vercel.com/new> → GitHub deposunu seç (`hakyurek933-bot/Tayfa`).
2. Framework Preset: **Other**. Build Command: **boş**. Output Directory: **web**.
3. Deploy.

**B) CLI ile**

```bash
npm i -g vercel
vercel login
cd web && vercel deploy --prod
```

Yayın adresi değişirse `functions/.env` içindeki `WEB_BASE_URL`'i güncelle ve
fonksiyonları yeniden deploy et (onay e-postasındaki link buradan üretilir):

```bash
firebase deploy --only functions
```

---

## 5. Kurulum (kısa)

Detaylı adım adım: [`docs/KURULUM.md`](docs/KURULUM.md)

```bash
# 0) Platform klasörlerini üret (android/ ios/ ilk kez)
flutter create . --org com.tayfa --project-name tayfa

# 1) Flutter bağımlılıkları
flutter pub get

# 2) Firebase bağla (google-services.json / GoogleService-Info.plist üretir)
dart pub global activate flutterfire_cli
flutterfire configure

# 3) Cloud Functions
cd functions && npm install && npm run build && cd ..

# 4) Kuralları ve fonksiyonları yayınla
firebase deploy --only firestore:rules,firestore:indexes,storage
firebase deploy --only functions

# 5) Çalıştır
flutter run
```

---

## 6. Ortam değişkenleri

| Anahtar | Nerede | Ne işe yarar |
|---|---|---|
| `SENDGRID_API_KEY` | Functions secret | Ebeveyn onay e-postası |
| `MAIL_FROM` | `functions/.env` | Gönderen adresi (SendGrid'de doğrulanmış) |
| `WEB_BASE_URL` | `functions/.env` | `web/onay.html` adresi |

```bash
firebase functions:secrets:set SENDGRID_API_KEY
```

---

## 7. Lisans / sorumluluk

Bu proje 14-16 yaş kullanıcılar için tasarlanmıştır. Yayına almadan önce
`docs/KURULUM.md` içindeki **mağaza politikaları** ve **KVKK** bölümlerini
okuyun. Üretimde moderasyon ekibi ve 7/24 şikayet inceleme süreci zorunludur.
