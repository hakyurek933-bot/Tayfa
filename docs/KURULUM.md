# Tayfa — Adım Adım Kurulum ve Yayına Alma Kılavuzu

Bu kılavuz sıfırdan yayına kadar her adımı içerir. Komutlar proje kökünde
(`takım/`) çalıştırılır. Windows PowerShell varsayılır; macOS/Linux farkları not düşülür.

---

## 0. Ön koşullar

| Araç | Sürüm | Kontrol |
|---|---|---|
| Flutter SDK | ≥ 3.22 | `flutter doctor` |
| Node.js | 20 LTS | `node -v` |
| Firebase CLI | ≥ 13 | `firebase --version` |
| Git | ≥ 2.40 | `git --version` |
| Xcode (iOS) | ≥ 15 | macOS gerekir |
| Android Studio | Güncel | SDK 34 + |

```bash
npm i -g firebase-tools firebase-functions-cli
dart pub global activate flutterfire_cli
flutter doctor -v
```

> `git` kurulu değilse: <https://git-scm.com/download/win> → kur → terminali yeniden aç.

---

## 1. Firebase projesi oluştur

1. <https://console.firebase.google.com> → **Add project**
2. Ad: `tayfa-prod` (test için `tayfa-dev`)
3. Google Analytics: **kapalı** (çocuk uygulaması — analitik toplamayın)
4. Proje oluşturulduktan sonra:
   - **Authentication → Sign-in method → Email/Password** aç
   - **Email link (passwordless)**: kapalı (şifre akışı kullanıyoruz)
   - **Firestore Database** → *Create database* → **Production mode** → konum: **europe-west1**
   - **Functions** → Blaze planına geç (Cloud Functions için zorunlu; ücretsiz kota yeterli)

### 1.1 Bölge neden Avrupa?

KVKK için veri yerelleşmesi ve gecikme. Firestore + Functions `europe-west1`
(Belçika) seçilir. `firestore.rules` ve kod bu bölgeyi varsayar.

---

## 2. FlutterFire yapılandırması

> **Önce platform klasörlerini üret.** Depoda yalnızca `lib/` ve `pubspec.yaml`
> var; `android/` ve `ios/` klasörleri `flutter create` ile oluşur.
> Bu komut mevcut `lib/` dosyalarının üzerine yazmaz.

```bash
cd takım
flutter create . --org com.tayfa --project-name tayfa
flutter pub get
firebase login
flutterfire configure --project=tayfa-prod
```

Bu komut:
- `lib/firebase_options.dart` üretir (`.gitignore`'da — commit etme),
- Android `google-services.json` ve iOS `GoogleService-Info.plist` ekler.

`main.dart` içindeki `Firebase.initializeApp()` bu dosyayı otomatik kullanır.

### 2.1 Android ayarları

`android/app/build.gradle`:

```gradle
android {
    compileSdk 34
    defaultConfig {
        minSdk 23
        targetSdk 34
        multiDexEnabled true
    }
}
dependencies {
    implementation platform('com.google.firebase:firebase-bom:33.5.1')
    implementation 'com.google.firebase:firebase-auth'
    implementation 'com.google.firebase:firebase-firestore'
    implementation 'com.google.firebase:firebase-functions'
}
```

`android/app/src/main/AndroidManifest.xml` — **izin eklemeyin**. Konum, kamera,
mikrofon, depolama izni istemiyoruz. Bu bir özellik, mağaza incelemesinde de artı.

### 2.2 iOS ayarları

`ios/Runner/Info.plist` — **hiçbir hassas izin anahtarı eklemeyin**
(`NSCameraUsageDescription`, `NSLocationWhenInUseUsageDescription` vb. yok).
Yoksa App Store "veri toplamıyor" beyanıyla tutarlı olur.

`ios/Podfile`:

```ruby
platform :ios, '13.0'
```

---

## 3. Cloud Functions kurulumu

```bash
cd functions
npm install
npm run build          # tsc → lib/
```

Hata yoksa devam. Tip hatası varsa `npm run lint` (`tsc --noEmit`) ile bak.

### 3.1 E-posta (SendGrid)

1. <https://sendgrid.com> → ücretsiz plan → **Sender Authentication** → domain doğrula
2. **API Keys** → *Full Access* anahtar oluştur

```bash
firebase functions:secrets:set SENDGRID_API_KEY
# değeri yapıştır
```

`functions/.env` oluştur:

```env
MAIL_FROM=no-reply@tayfa.app
WEB_BASE_URL=https://tayfa-three.vercel.app
```

`.env` `.gitignore`'da. `WEB_BASE_URL` Vercel adresinle değişecek.

### 3.2 Yerel emülatör (önerilir)

```bash
firebase emulators:start
```

- Firestore: `localhost:8080`
- Auth: `localhost:9099`
- Functions: `localhost:5001`
- UI: `localhost:4000`

`lib/services/*.dart` içindeki `FirebaseFunctions.instanceFor(region: 'europe-west1')`
emülatörde otomatik localhost'a düşer (`useFunctionsEmulator` FlutterFire tarafından
`Firebase.initializeApp` sonrası `connectFunctionsEmulator` ile set edilir — test
ortamında `main.dart`'a ekleyin).

---

## 4. Kuralları ve indeksleri yayınla

```bash
firebase deploy --only firestore:rules,firestore:indexes,storage
```

Kontrol: Firebase Console → Firestore → **Rules** sekmesinde yeni kurallar görünmeli.

İndeksler oluşurken ilk sorgular hata verebilir; Console → Indexes'te durumu izle
(genelde 1-3 dakika).

---

## 5. Fonksiyonları yayınla

```bash
firebase deploy --only functions
```

Beklenen fonksiyonlar:

| Tür | Ad | Ne zaman |
|---|---|---|
| Callable | `requestParentApproval` | Genç kayıt sonrası |
| Callable | `approveParentConsent` | Ebeveyn kod girer |
| Callable | `getMatchSuggestions` | Keşfet ekranı |
| Callable | `recordUsage` | 30 sn'de bir nabız |
| Callable | `freezeChildAccount` | Ebeveyn dondurur |
| Callable | `deleteChildAccount` | KVKK silme |
| Callable | `moderatorAction` | Moderatör kararı |
| Trigger | `onChatMessageCreated` | Her DM mesajı |
| Trigger | `onRoomMessageCreated` | Her oda mesajı |
| Trigger | `onReportCreated` | Şikayet |
| Trigger | `onFriendRequestCreated` | Arkadaşlık isteği |
| Trigger | `onFriendRequestAnswered` | İstek kabul/ret |
| Scheduled | `dailyAgeCheck` | Her gün 00:05 |
| Scheduled | `resetDailyUsage` | Her gün 00:01 |
| Scheduled | `weeklyParentReport` | Pazar 20:00 |
| Scheduled | `purgeExpiredConsents` | Her gün 03:30 |

> İlk deploy 5-10 dakika sürebilir. `functions/lib/` oluştuğundan emin ol.

---

## 6. İlk verileri oluştur

### 6.1 Odalar

`scripts/seed-rooms.js` dosyasını çalıştır (Firebase Console → Functions shell veya
yerel `node` + servis hesabı):

```bash
cd scripts
npm init -y && npm i firebase-admin
node seed-rooms.js
```

### 6.2 Moderatör hesabı

1. Uygulamadan normal kayıt ol (ör. `mod@tayfa.app`).
2. Firebase Console → Firestore → `users/{uid}` → `role` alanını `moderator` yap.
3. Uygulamayı yeniden aç → doğrudan moderasyon paneli açılır.

> Moderatör hesabı istemci tarafından **oluşturulamaz** (kural: `role in ['teen','parent']`).

---

## 7. Uygulamayı çalıştır

```bash
flutter run
```

### 7.1 Uçtan uca test senaryosu

1. **Yaş kapısı:** 2012 doğumlu → kabul. 2010 doğumlu (17) → reddedilmeli. 2013 (13) → reddedilmeli.
2. **Kayıt:** e-posta + şifre + doğum tarihi + takma ad + ebeveyn e-postası → 6 haneli kod ekranı.
3. **Onaysız durum:** Uygulamayı kapat-aç → `PendingScreen` gelmeli. Keşfet'e erişim **yok**.
4. **Ebeveyn:** çıkış yap → *Ebeveyn* sekmesinden kayıt → panel → kodu gir → "eşleştirildi".
5. **Genç:** tekrar giriş → güvenlik eğitimi (4 sayfa) → ana ekran.
6. **Filtre:** DM/oda'da `0555 123 45 67` yaz → anında engel. Ebeveyn bildirimi düşmeli.
7. **Birebir sohbet kapalıyken:** arkadaş listesinde kilit ikonu, dokununca uyarı.
8. **DM açma:** ebeveyn panelinden *Birebir mesajlaşmaya izin ver* → **iki** çocuk için de aç → sohbet açılır.
9. **Süre limiti:** 1 dk'ya indir → 1 dk sonra kilit ekranı (`Günlük süren doldu`).
10. **Sessiz saat:** başlangıcı şu andan 1 dk sonraya ayarla → kilit.
11. **Dondur:** ebeveyn switch'i kapat → çocuk tarafında kilit ekranı.
12. **Sil:** *Tüm verileri sil* → `parentLinks`, `users`, mesajlar gitmeli.
13. **17 yaş:** test kullanıcısının doğum tarihini 2009 yap → `dailyAgeCheck` sonrası `archived`.

---

## 8. Vercel — tanıtım sitesi ve yasal sayfalar

Mağaza başvurusu için **herkese açık gizlilik politikası URL'si** ve
**hesap silme URL'si** zorunludur. `web/` bu işi yapar.

```bash
npm i -g vercel
vercel login
vercel --prod
```

Panelden:
- Repo: `hakyurek933-bot/Tayfa`
- Framework Preset: **Other**
- Build Command: *(boş)*
- Output Directory: **web**

Yayın sonrası adresi `functions/.env` içindeki `WEB_BASE_URL`'e yaz ve yeniden deploy et:

```bash
firebase deploy --only functions
```

Böylece onay e-postaları `https://<proje>.vercel.app/onay.html?...` adresine gider.

---

## 9. Google Play yayını

### 9.1 Zorunlu beyanlar

| Bölüm | Cevap |
|---|---|
| **App content → Target audience** | 13-15 ve 16-17 yaş aralığı seçilir |
| **Designed for Families** | **Evet** (çocuk kategorisi) |
| **Ads** | Reklam içermiyor |
| **In-app purchases** | Yok |
| **Data safety** | E-posta, ad (takma), mesajlar toplanıyor; şifreli iletim; silme talebi var |
| **Content rating (IARC)** | Anket doldurulur — UGC var, moderasyon var |
| **UGC policy** | Filtreleme + şikayet/engelle + moderasyon: **üçü de mevcut** |
| **News app** | Hayır |
| **Health** | Hayır |

### 9.2 Families Policy gereklilikleri (kontrol listesi)

- [x] Yaş kapısı var (14-16)
- [x] Ebeveyn onayı var
- [x] Reklam yok, kişiselleştirilmiş reklam yok
- [x] Konum izni istenmiyor, alınmıyor
- [x] Kişiler/telefon rehberi erişimi yok
- [x] Fotoğraf/kamera/mikrofon izni yok
- [x] Üçüncü parti analitik/izleme SDK'sı yok
- [x] Kullanıcıdan gelen içerik filtreleniyor
- [x] Şikayet ve engelleme tek dokunuşla
- [x] Herkese açık gizlilik politikası (Vercel URL)
- [x] Hesap silme yolu (uygulama içi + web)
- [x] Ebeveyn paneli

### 9.3 Yayın adımları

```bash
flutter build appbundle --release \
  --dart-define=ENV=prod
```

Çıktı: `build/app/outputs/bundle/release/app-release.bundle`.

1. Play Console → **Create app** → ad: Tayfa, dil: Türkçe, uygulama: Oyun değil
2. **App content** bölümündeki tüm formları doldur (yukarıdaki tablo)
3. **Store listing**: kısa açıklama, tam açıklama, 2-4 ekran görüntüsü, 512×512 ikon, 1024×500 banner
4. **Internal testing** → APK/AAB yükle → test kullanıcıları ekle
5. **Closed testing** (en az 12 test kullanıcısı, 14 gün — yeni hesaplar için zorunlu)
6. **Production** → inceleme (çocuk kategorisinde genelde 3-7 gün)

### 9.4 Mağaza metni önerisi

> **Kısa açıklama (80 karakter):**
> 14-16 yaş için ebeveyn kontrollü arkadaşlık. Flört yok, fotoğraf yok.
>
> **Tam açıklama:**
> Tayfa, 14-16 yaşındaki gençlerin ortak ilgi alanlarına göre arkadaş edindiği
> güvenli bir uygulamadır. Flört, sevgili bulma ve romantik eşleşme yoktur.
> Fotoğraf, video, dosya ve bağlantı paylaşılamaz; konum alınmaz.
> Her hesap ebeveyn onayıyla aktif olur. Ebeveynler arkadaş listesini görür,
> günlük süre ve gece sessiz saatleri belirler, birebir mesajlaşmayı açar/kapatır
> ve şikayet edilen mesajlarda anında bildirim alır. Tüm mesajlar otomatik
> filtreden geçer; küfür, taciz ve kişisel bilgi paylaşımı engellenir.

---

## 10. App Store yayını

### 10.1 Yaş aralığı

App Store Connect → **Age Rating** anketi:
- "Unrestricted Web Access": **Hayır**
- "User Generated Content": **Evet**
- "Messaging and Chat": **Evet**
- Sonuç: genelde **12+** veya **9+** çıkar; 14-16 yaş hedefi için **12+** uygundur.

### 10.2 Kids Category'ye GİRME

Apple'ın **Kids Category**'si 11 yaş altı içindir ve çok daha ağır kurallar getirir
(ebeveyn kapısı, reklam yasağı, analitik yasağı). Tayfa 14-16 hedefliyor —
Kids Category'ye **başvurma**, normal yaş derecelendirmesiyle yayınla.

### 10.3 App Privacy (veri beyanı)

| Veri türü | Toplanıyor | Kullanıcıya bağlı | İzleme |
|---|---|---|---|
| E-posta | Evet | Evet | Hayır |
| Ad (takma ad) | Evet | Evet | Hayır |
| Kullanıcı içeriği (mesaj) | Evet | Evet | Hayır |
| Kullanım verisi | Evet | Evet | Hayır |
| Tanımlayıcılar (UID) | Evet | Evet | Hayır |
| Konum | **Hayır** | — | — |
| Kişi bilgileri | **Hayır** | — | — |
| Fotoğraf | **Hayır** | — | — |

### 10.4 Guideline 1.2 (UGC) kontrol listesi

- [x] İçerik filtreleme mekanizması
- [x] Şikayet mekanizması (tek dokunuş)
- [x] Engelleme mekanizması
- [x] Şikayeti 24 saat içinde inceleme taahhüdü (yayın açıklamasına ekle)
- [x] Kötüye kullanan kullanıcıyı çıkarma (askıya alma)

> İnceleme notuna şunu yaz: *"UGC moderation: server-side filter (`onChatMessageCreated`),
> one-tap report/block on every message and profile, moderators can suspend accounts.
> Parent approval required before account activation."*

### 10.5 Yayınlama

```bash
flutter build ipa --release
open build/ios/archive/Runner.xcarchive
```

Xcode Organizer → Distribute App → App Store Connect → Upload.
TestFlight → External Testing → submit for review.

---

## 11. KVKK uyum notları

### 11.1 Hukuki dayanak

14-16 yaş kullanıcılar için **veli/vasi açık rızası** (KVKK m.5/1) zorunludur.
Tayfa bu rızayı teknik olarak şöyle alır:

1. Çocuk kayıtta ebeveyn e-postası bildirir.
2. Sunucu `parentConsents` kaydı oluşturur (token + kod + sürüm + zaman).
3. Ebeveyn kendi hesabıyla kodu girer → kayıt `approved` olur, IP/UA saklanır.
4. Rıza kaydı silinmez (ispat yükümlülüğü), çocuk verileri silinse bile
   `deletionLog` anonim kalır.

### 11.2 Aydınlatma metni

`web/gizlilik.html` yayında olmalı ve uygulamada link verilmeli
(`ProfileScreen → Gizlilik ve KVKK`).

### 11.3 Veri sahibi hakları (m.11)

| Hak | Nasıl karşılanıyor |
|---|---|
| Bilgi alma | `web/gizlilik.html` |
| Düzeltme | Profil düzenleme |
| Silme | Ebeveyn paneli → tüm verileri sil (`deleteChildAccount`) |
| İtiraz | `kvkk@tayfa.app` |
| Şikayet | KVKK Kurumu |

### 11.4 Veri işleyen sözleşmesi

Firebase (Google) ve SendGrid (Twilio) ile **veri işleyen sözleşmesi** imzala:
- Google Cloud DPA: otomatik olarak kabul edilir (Cloud Console → Privacy)
- SendGrid DPA: hesap ayarlarından

### 11.5 Veri ihlali bildirimi

72 saat içinde KVKK Kurulu'na bildirim. `docs/OLAY_MUDAHALE.md` (bu pakette yok —
kendi süreç dokümanını oluştur) bir olay müdahale planı bulundur.

---

## 12. Üretim kontrol listesi

- [ ] Firestore kuralları yayınlandı ve Console'da doğrulandı
- [ ] `storage.rules` medyayı reddediyor
- [ ] Tüm Cloud Functions deploy edildi, hata yok
- [ ] `SENDGRID_API_KEY` secret olarak set edildi
- [ ] Onay e-postası gerçekten geliyor (spam klasörünü de kontrol et)
- [ ] Vercel sitesi canlı, `/gizlilik.html` ve `/hesap-silme.html` açılıyor
- [ ] Odalar seed edildi
- [ ] En az 2 moderatör hesabı var, panel çalışıyor
- [ ] Süre limiti + sessiz saat + dondurma test edildi
- [ ] `deleteChildAccount` test hesabında çalıştı, Firestore temiz
- [ ] Firebase App Check **açık** (Play Integrity + DeviceCheck)
- [ ] Billing alarmı kuruldu (Functions maliyeti)
- [ ] Yedekleme: Firestore günlük export → Cloud Storage
- [ ] `flutter build appbundle --release` hatasız
- [ ] Mağaza formlarında "çocuk" beyanları tutarlı

---

## 13. Maliyet tahmini (ilk 1.000 kullanıcı)

| Servis | Tahmini |
|---|---|
| Firestore | ~$0-3 / ay |
| Cloud Functions | ~$0-5 / ay |
| Auth | Ücretsiz |
| SendGrid | Ücretsiz (100 mail/gün) |
| Vercel | Ücretsiz |
| **Toplam** | **~$5-10 / ay** |

10.000 kullanıcıda ~$40-70/ay. En büyük kalem Functions invocation + Firestore okuma.
Keşfet sorgusu `limit(120)` ile sınırlı; sohbetler `limitToLast(100)`.

---

## 14. Sık karşılaşılan hatalar

| Hata | Sebep | Çözüm |
|---|---|---|
| `permission-denied` kayıtta | `users` create kuralı rol kontrolü | `role` alanı `teen`/`parent` olmalı |
| `missing index` | Bileşik indeks yok | `firebase deploy --only firestore:indexes`, 2 dk bekle |
| Onay e-postası gelmiyor | SendGrid domain doğrulanmamış | Sender Authentication tamamla, `MAIL_FROM` doğrulanmış domain olmalı |
| `functions/internal` | Runtime hata | `firebase functions:log --only onChatMessageCreated` |
| DM açılmıyor | İki ebeveyn de izin vermedi | İki panelden de *Birebir mesajlaşmaya izin ver* aç |
| Sohbet "kilitli" görünüyor | `dmApproved` yazılmamış | Arkadaşlık `accepted` olmalı, `onFriendRequestAnswered` loglarına bak |
| Emülatörde mail gitmiyor | Secret yok | Beklenen davranış — konsola düşer |
| `flutterfire configure` hata | Proje seçilmemiş | `--project=tayfa-prod` ekle |
