import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../constants.dart';
import '../models/user_model.dart';

/// Kimlik, yaş kapısı ve ebeveyn onayı akışı.
class AuthService {
  AuthService._();
  static final AuthService instance = AuthService._();

  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final FirebaseFunctions _fn =
      FirebaseFunctions.instanceFor(region: 'europe-west1');

  User? get currentUser => _auth.currentUser;
  Stream<User?> get authState => _auth.authStateChanges();

  // ------------------------------------------------------------------
  // YAŞ
  // ------------------------------------------------------------------

  static int calculateAge(DateTime birth, [DateTime? now]) {
    final today = now ?? DateTime.now();
    var age = today.year - birth.year;
    final beforeBirthday =
        today.month < birth.month || (today.month == birth.month && today.day < birth.day);
    if (beforeBirthday) age--;
    return age;
  }

  /// Sadece 14, 15, 16. 13 ve altı / 17 ve üstü reddedilir.
  static void assertAllowedAge(DateTime birth) {
    final age = calculateAge(birth);
    if (age < TayfaRules.minAge) {
      throw AgeGateException(
        'Tayfa 14 yaş ve üzeri içindir. Şu an yaşın uygun değil.',
        age,
      );
    }
    if (age > TayfaRules.maxAge) {
      throw AgeGateException(
        'Tayfa yalnızca 14-16 yaş aralığı için tasarlandı. 17 yaş ve üzeri kabul edilmiyor.',
        age,
      );
    }
    if (birth.isAfter(DateTime.now())) {
      throw AgeGateException('Doğum tarihi gelecekte olamaz.', age);
    }
  }

  // ------------------------------------------------------------------
  // KAYIT — GENÇ
  // ------------------------------------------------------------------

  /// Hesabı `pending_parent` durumunda oluşturur. Ebeveyn onayı gelmeden
  /// hesap HİÇBİR veriye erişemez (rules + ekran kilidi).
  Future<ConsentResult> registerTeen({
    required String email,
    required String password,
    required DateTime birthDate,
    required String nickname,
    required String parentEmail,
    required List<String> interests,
    String avatarId = 'avatar_1',
  }) async {
    assertAllowedAge(birthDate);

    if (parentEmail.trim().toLowerCase() == email.trim().toLowerCase()) {
      throw Exception('Ebeveyn e-postası senin e-postandan farklı olmalı.');
    }

    final nickError = SafetyFilterCheck.nickname(nickname);
    if (nickError != null) throw Exception(nickError);

    final cred = await _auth.createUserWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
    final uid = cred.user!.uid;
    final age = calculateAge(birthDate);

    await _db.collection('users').doc(uid).set({
      'uid': uid,
      'role': 'teen',
      'status': 'pending_parent',
      'nickname': nickname.trim(),
      'avatarId': avatarId,
      'age': age,
      'birthDate': Timestamp.fromDate(birthDate),
      'interests': interests,
      'bio': '',
      'parentEmail': parentEmail.trim().toLowerCase(),
      'parentApproved': false,
      'friendCount': 0,
      'createdAt': FieldValue.serverTimestamp(),
    });

    // Onay kodu + e-posta sunucuda üretilir
    try {
      final res = await _fn.httpsCallable('requestParentApproval').call();
      final data = Map<String, dynamic>.from(res.data as Map);
      return ConsentResult(
        code: data['code']?.toString() ?? '',
        emailSent: data['sent'] == true,
        parentEmail: data['parentEmail']?.toString() ?? parentEmail,
      );
    } on FirebaseFunctionsException catch (e) {
      return ConsentResult(
        code: '',
        emailSent: false,
        parentEmail: parentEmail,
        error: e.message ?? 'Onay e-postası gönderilemedi.',
      );
    }
  }

  /// Ebeveyn onay e-postasını yeniden gönderir.
  Future<ConsentResult> resendParentApproval() async {
    final res = await _fn.httpsCallable('requestParentApproval').call();
    final data = Map<String, dynamic>.from(res.data as Map);
    return ConsentResult(
      code: data['code']?.toString() ?? '',
      emailSent: data['sent'] == true,
      parentEmail: data['parentEmail']?.toString() ?? '',
    );
  }

  // ------------------------------------------------------------------
  // KAYIT — EBEVEYN
  // ------------------------------------------------------------------

  Future<void> registerParent({
    required String email,
    required String password,
    String displayName = 'Ebeveyn',
  }) async {
    final cred = await _auth.createUserWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
    await _db.collection('users').doc(cred.user!.uid).set({
      'uid': cred.user!.uid,
      'role': 'parent',
      'status': 'active',
      'nickname': displayName,
      'avatarId': 'parent',
      'age': 0,
      'parentApproved': true,
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  /// 6 haneli kod ile çocuğu eşleştirir. Kod, kayıtta bildirilen
  /// ebeveyn e-postasından girilmelidir (sunucu doğrular).
  Future<String> approveChildWithCode(String code) async {
    final res = await _fn.httpsCallable('approveParentConsent').call(
      {'consentCode': code.trim()},
    );
    final data = Map<String, dynamic>.from(res.data as Map);
    return data['childId'] as String;
  }

  // ------------------------------------------------------------------
  // OTURUM
  // ------------------------------------------------------------------

  Future<void> signIn(String email, String password) =>
      _auth.signInWithEmailAndPassword(email: email.trim(), password: password);

  Future<void> sendPasswordReset(String email) =>
      _auth.sendPasswordResetEmail(email: email.trim());

  Future<void> signOut() => _auth.signOut();

  Future<TayfaUser?> loadProfile([String? uid]) async {
    final id = uid ?? _auth.currentUser?.uid;
    if (id == null) return null;
    final snap = await _db.collection('users').doc(id).get();
    if (!snap.exists) return null;
    return TayfaUser.fromDoc(snap);
  }

  Stream<TayfaUser?> watchProfile(String uid) => _db
      .collection('users')
      .doc(uid)
      .snapshots()
      .map((s) => s.exists ? TayfaUser.fromDoc(s) : null);
}

class AgeGateException implements Exception {
  final String message;
  final int age;
  AgeGateException(this.message, this.age);
  @override
  String toString() => message;
}

class ConsentResult {
  final String code;
  final bool emailSent;
  final String parentEmail;
  final String? error;
  const ConsentResult({
    required this.code,
    required this.emailSent,
    required this.parentEmail,
    this.error,
  });
}

/// SafetyFilter'a bağımlılık olmadan takma ad kontrolü için ince köprü.
/// (döngüsel import olmasın diye ayrı tutuldu)
class SafetyFilterCheck {
  static String? nickname(String n) {
    final t = n.trim();
    if (t.length < 3 || t.length > 20) return 'Takma ad 3-20 karakter olmalı.';
    if (!RegExp(r'^[a-zA-Z0-9ÇĞİÖŞÜçğıöşü _.-]+$').hasMatch(t)) {
      return 'Takma ad yalnızca harf, rakam ve boşluk içerebilir.';
    }
    return null;
  }
}
