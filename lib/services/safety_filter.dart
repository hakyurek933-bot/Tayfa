import '../constants.dart';

/// İstemci tarafı hızlı ön filtre.
///
/// Bu filtre kullanıcıyı erken uyarır; **güvenlik kararı sunucudadır**.
/// Cloud Function (`onChatMessageCreated`) her mesajı yeniden denetler,
/// gerekirse sansürler ve ebeveyne haber verir.
class SafetyFilter {
  static final RegExp _phone =
      RegExp(r'(\+?90)?\s*5\d{2}[\s.-]?\d{3}[\s.-]?\d{2}[\s.-]?\d{2}');
  static final RegExp _link = RegExp(
      r'(https?://|www\.|\b[a-z0-9-]+\.(com|net|org|io|ly|me|tv|gg|app|site|xyz|link)\b)',
      caseSensitive: false);
  static final RegExp _social = RegExp(
      r'\b(instagram|insta|snapchat|snap|tiktok|discord|telegram|whatsapp|wp|twitter|twitch|facebook|kik)\b',
      caseSensitive: false);
  static final RegExp _address = RegExp(
      r'\b(mahalle|sokak|cadde|apartman|daire|adres|semt|ilçe|ilce)\b',
      caseSensitive: false);
  static final RegExp _school =
      RegExp(r'\b(okulum|okulun|lisesi|ortaokulu|koleji|sınıf|sinif)\b', caseSensitive: false);
  static final RegExp _email =
      RegExp(r'[a-z0-9._%+-]+@[a-z0-9.-]+\.[a-z]{2,}', caseSensitive: false);

  static const List<String> _blocked = [
    'sevgili olalım', 'sevgilim', 'flört', 'flort', 'aşkım', 'askim', 'bebeğim',
    'öpücük', 'opucuk', 'nude', 'çıplak', 'ciplak', 'seks', 'porno', 'azgın',
    'numaranı ver', 'numarani ver', 'bulusalim', 'buluşalım', 'görüşelim',
    'telegramdan yaz', 'instadan yaz', 'wp\'den yaz', 'özelden yaz', 'ozelden yaz',
    'kimseye söyleme', 'kimseye soyleme', 'aramızda kalsın',
  ];

  /// null → temiz. Dolu string → kullanıcıya gösterilecek Türkçe ret mesajı.
  static String? check(String text) {
    final t = text.toLowerCase();
    if (_phone.hasMatch(t)) return 'Telefon numarası paylaşamazsın.';
    if (_email.hasMatch(t)) return 'E-posta adresi paylaşamazsın.';
    if (_link.hasMatch(t)) return 'Bağlantı (link) paylaşamazsın.';
    if (_social.hasMatch(t)) return 'Sosyal medya adı paylaşamazsın.';
    if (_address.hasMatch(t)) return 'Adres bilgisi paylaşamazsın.';
    if (_school.hasMatch(t)) return 'Okul bilgisi paylaşamazsın.';
    for (final w in _blocked) {
      if (t.contains(w)) {
        return 'Bu ifade Tayfa kurallarına uygun değil. Tayfa arkadaşlık uygulamasıdır.';
      }
    }
    return null;
  }

  static bool get isClean => true;
  /// Bio için aynı kontrol + uzunluk.
  static String? checkBio(String bio) {
    if (bio.length > TayfaRules.maxBioLength) {
      return 'Bio en fazla ${TayfaRules.maxBioLength} karakter olabilir.';
    }
    return check(bio);
  }

  /// Takma ad: harf/rakam/boşluk, 3-20 karakter, küfür yok.
  static String? checkNickname(String nick) {
    if (nick.trim().length < TayfaRules.minNicknameLength ||
        nick.trim().length > TayfaRules.maxNicknameLength) {
      return 'Takma ad ${TayfaRules.minNicknameLength}-${TayfaRules.maxNicknameLength} karakter olmalı.';
    }
    if (!RegExp(r'^[a-zA-Z0-9ÇĞİÖŞÜçğıöşü _.-]+$').hasMatch(nick)) {
      return 'Takma ad yalnızca harf, rakam ve boşluk içerebilir.';
    }
    return check(nick);
  }
}
