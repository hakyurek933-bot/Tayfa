// Tayfa — sabitler, ilgi alanları, avatarlar, renkler
import 'package:flutter/material.dart';

class TayfaColors {
  static const Color primary = Color(0xFF6C63FF);
  static const Color secondary = Color(0xFFFF6B9D);
  static const Color mint = Color(0xFF2ED9A5);
  static const Color sun = Color(0xFFFFC542);
  static const Color ink = Color(0xFF1B1B2F);
  static const Color cloud = Color(0xFFF6F6FB);
  static const Color danger = Color(0xFFE5484D);
  static const List<Color> gradient = [Color(0xFF6C63FF), Color(0xFFA855F7), Color(0xFFFF6B9D)];
}

/// Hazır avatarlar — fotoğraf yükleme YOK.
class TayfaAvatars {
  static const Map<String, String> all = {
    'avatar_1': '🦊',
    'avatar_2': '🐼',
    'avatar_3': '🐸',
    'avatar_4': '🦉',
    'avatar_5': '🐙',
    'avatar_6': '🦄',
    'avatar_7': '🐧',
    'avatar_8': '🐨',
    'avatar_9': '🦁',
    'avatar_10': '🐳',
    'avatar_11': '🦖',
    'avatar_12': '🐝',
  };

  static String emoji(String id) => all[id] ?? '🦊';
  static List<String> get ids => all.keys.toList();
}

/// İlgi alanları — oda ve eşleştirme anahtarı.
class TayfaInterests {
  static const Map<String, String> all = {
    'oyun': '🎮 Oyun',
    'muzik': '🎧 Müzik',
    'spor': '⚽ Spor',
    'kitap': '📚 Kitap',
    'cizim': '🎨 Çizim',
    'kodlama': '💻 Kodlama',
    'film': '🎬 Film & Dizi',
    'bilim': '🔬 Bilim',
    'fotograf': '📷 Fotoğraf',
    'doga': '🌿 Doğa',
    'yemek': '🍳 Yemek',
    'hayvan': '🐾 Hayvanlar',
    'dans': '💃 Dans',
    'satranc': '♟️ Satranç',
    'uzay': '🚀 Uzay',
    'anime': '🍥 Anime',
  };

  static String label(String key) => all[key] ?? key;
  static List<String> get keys => all.keys.toList();
}

/// Yaş kuralları
class TayfaRules {
  static const int minAge = 14;
  static const int maxAge = 16;
  static const int archiveAge = 17;
  static const int maxAgeGap = 1;
  static const int maxMessageLength = 500;
  static const int maxBioLength = 160;
  static const int maxNicknameLength = 20;
  static const int minNicknameLength = 3;
}

/// Web sayfaları (mağaza başvurusu için zorunlu)
class WebEndpoints {
  static const String privacy = 'https://tayfa-three.vercel.app/gizlilik.html';
  static const String terms = 'https://tayfa-three.vercel.app/kurallar.html';
  static const String deleteAccount = 'https://tayfa-three.vercel.app/hesap-silme.html';
}
