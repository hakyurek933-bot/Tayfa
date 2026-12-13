# Firestore Şeması

Tüm koleksiyonlar `europe-west1` bölgesinde. Sunucu (Cloud Functions) Admin SDK
kullanır ve güvenlik kurallarını **atlar**; her `allow` kuralı yalnızca istemciyi bağlar.

## Roller

| Rol | Ne yapabilir |
|---|---|
| `teen` | Kendi profilini düzenler, istek gönderir, mesaj yazar. Yaş/rol/onay alanlarına dokunamaz. |
| `parent` | Bağlı çocuğunun kontrollerini yönetir, onay verir, süre koyar, dondurur, siler. |
| `moderator` | Şikayetleri okur, inceleme kararı verir. Sadece Firebase Console'dan atanır. |

---

## `users/{uid}`

```jsonc
{
  "uid": "abc123",
  "role": "teen",                    // teen | parent | moderator
  "status": "active",                // pending_parent | active | frozen | archived | suspended
  "nickname": "Gezgin Tilki",        // 3-20 karakter, benzersiz olmak zorunda değil
  "avatarId": "avatar_4",            // avatar_1..avatar_12
  "age": 15,                         // sunucu hesaplar, istemci değiştiremez
  "birthDate": "2011-04-02T00:00:00Z",
  "interests": ["oyun", "kodlama", "kitap"],
  "bio": "",                         // max 160, filtreli
  "parentEmail": "veli@ornek.com",
  "parentUid": "parentUID",          // onaydan sonra yazılır
  "parentApproved": true,
  "friendCount": 3,
  "safetyIntroSeen": true,
  "createdAt": "serverTimestamp"
}
```

Alt koleksiyonlar:

- `users/{uid}/friends/{friendUid}` → `{ uid, since, approvedByParent }` — **sadece Functions yazar**
- `users/{uid}/blocked/{blockedUid}` → `{ blockedAt }`

---

## `parentLinks/{childUid}`

Tek gerçek kaynak: çocuk ↔ ebeveyn bağı. İstemci yazamaz.

```jsonc
{
  "childId": "abc123",
  "parentUid": "parentUID",
  "parentEmail": "veli@ornek.com",
  "status": "active",
  "createdAt": "serverTimestamp"
}
```

---

## `parentConsents/{consentId}`

KVKK rıza kaydı + e-posta onay tokeni.

```jsonc
{
  "childId": "abc123",
  "childNickname": "Gezgin Tilki",
  "parentEmail": "veli@ornek.com",
  "consentCode": "482913",           // 6 hane
  "token": "a3f9...",                // 48 hex, e-posta linki
  "status": "pending",               // pending | approved | rejected | expired
  "version": "kvkk-1.0",
  "createdAt": "serverTimestamp",
  "expiresAt": "+7 gün",
  "parentUid": "parentUID",          // onaydan sonra
  "approvedAt": "serverTimestamp",
  "ipHash": "…",
  "userAgent": "…"
}
```

---

## `parentControls/{childUid}`

Ebeveynin yönettiği ayarlar. `frozen` yalnızca `freezeChildAccount` callable'ı ile
değişir; `todaySeconds` / `todayMinutes` yalnızca `recordUsage` yazar.

```jsonc
{
  "childId": "abc123",
  "parentUid": "parentUID",
  "dailyLimitMinutes": 60,       // 0 = sınırsız
  "quietStart": 2200,            // 22:00
  "quietEnd": 700,               // 07:00
  "requireFriendApproval": true,
  "allowDirectMessages": false,
  "frozen": false,
  "todaySeconds": 1320,
  "todayMinutes": 22,
  "todayDate": "2026-12-13"
}
```

---

## `friendRequests/{id}`

```jsonc
{
  "fromUid": "abc123",
  "toUid": "def456",
  "status": "pending",              // pending | accepted | rejected
  "fromNickname": "Gezgin Tilki",
  "requiresParentApproval": true,   // Functions yazar
  "parentDecision": "pending",      // pending | auto
  "decidedByParent": false,
  "createdAt": "serverTimestamp"
}
```

`accepted` olduğunda `onFriendRequestAnswered` tetiklenir ve:
1. iki taraflı `friends` dokümanları yazılır,
2. iki ebeveyn de `allowDirectMessages: true` ise `chats/{a_b}` DM açılır.

---

## `chats/{chatId}`

`chatId = [uid1, uid2].sort().join('_')` (birebir) veya `room_<interest>`.

```jsonc
{
  "chatId": "abc123_def456",
  "type": "dm",                  // dm | room
  "participants": ["abc123", "def456"],
  "dmApproved": true,            // YALNIZCA Functions true yapabilir
  "lastMessage": "Selam!",
  "lastMessageAt": "serverTimestamp"
}
```

### `chats/{chatId}/messages/{msgId}`

```jsonc
{
  "senderId": "abc123",
  "type": "text",
  "text": "Selam, sen de mi satranç oynuyorsun?",
  "isBlocked": false,
  "blockReason": null,
  "blockedCategories": [],
  "createdAt": "serverTimestamp"
}
```

Kural: `type == 'text'` zorunlu, `attachment`/`mediaUrl` alanı **yasak**,
`dmApproved == true` değilse DM'e yazılamaz.

---

## `rooms/{roomId}` + `rooms/{roomId}/messages/{msgId}`

```jsonc
{
  "name": "Oyun Odası",
  "emoji": "🎮",
  "interest": "oyun",
  "description": "Oyunlar hakkında konuşalım",
  "memberCount": 128,
  "createdBy": "moderatorUID"
}
```

Odalar yalnızca moderatör tarafından açılır. Seed script: `scripts/seed-rooms.js`.

---

## `reports/{id}`

```jsonc
{
  "reporterId": "abc123",            // veya "SYSTEM_AUTO_FILTER"
  "reporterType": "teen",            // teen | system
  "reportedUserId": "def456",
  "reason": "Kişisel bilgi isteme",
  "categories": ["pii_solicit"],
  "originalText": "…",               // otomatik filtrede
  "chatId": null,
  "messageId": null,
  "roomId": null,
  "status": "pending",               // pending | resolved | dismissed
  "resolution": "suspend",
  "moderatorNote": "",
  "resolvedBy": "modUID",
  "createdAt": "serverTimestamp"
}
```

---

## `parentNotifications/{id}`

```jsonc
{
  "parentUid": "parentUID",
  "childUid": "abc123",
  "type": "filter_alert",     // filter_alert | report_against_child | report_sent |
                              // friend_request_pending | child_linked |
                              // account_archived | account_suspended | weekly_report
  "title": "Güvenlik filtresi uyarısı",
  "message": "Çocuğunuzun bir mesajı filtrelendi: Telefon numarası paylaşımı",
  "severity": "high",
  "isRead": false,
  "createdAt": "serverTimestamp"
}
```

---

## `moderationStats/{uid}`

Davranış skoru için sayaçlar (Functions yazar).

```jsonc
{
  "recentTimestamps": [1765600000000],
  "dailyRecipients": { "chatId1": 3 },
  "piiHits": [1765600000000],
  "lastScore": 65,
  "lastFlags": ["mass_dm"],
  "action": "review"
}
```

---

## `weeklyReports/{childId}`

```jsonc
{
  "childId": "abc123",
  "parentUid": "parentUID",
  "weekStart": "timestamp",
  "usageMinutes": 240,
  "friendCount": 3,
  "alertCount": 1,
  "accountStatus": "active",
  "generatedAt": "serverTimestamp"
}
```

---

## Gerekli indeksler

`firestore.indexes.json` içinde tanımlı:

| Koleksiyon | Alanlar |
|---|---|
| users | role + status + age |
| users | role + status + interests(array) + age |
| friendRequests | toUid + status + createdAt↓ |
| friendRequests | fromUid + toUid + status |
| chats | participants(array) + lastMessageAt↓ |
| parentNotifications | parentUid + createdAt↓ |
| parentConsents | parentEmail + status |
| parentConsents | token |
| reports | status + createdAt↓ |
