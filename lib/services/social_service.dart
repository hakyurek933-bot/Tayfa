import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../models/user_model.dart';
import 'safety_filter.dart';

/// Arkadaşlık, sohbet, engelleme ve şikayet.
class SocialService {
  SocialService._();
  static final SocialService instance = SocialService._();

  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final FirebaseFunctions _fn =
      FirebaseFunctions.instanceFor(region: 'europe-west1');

  String get uid => FirebaseAuth.instance.currentUser!.uid;

  // ------------------------------------------------------------------
  // EŞLEŞTİRME
  // ------------------------------------------------------------------

  /// Sunucu tarafı: ±1 yaş + ortak ilgi alanı, engellenenler ve
  /// mevcut arkadaşlar hariç.
  Future<List<MatchSuggestion>> suggestions({int limit = 20}) async {
    final res = await _fn
        .httpsCallable('getMatchSuggestions')
        .call({'limit': limit});
    final map = Map<String, dynamic>.from(res.data as Map);
    final list = (map['suggestions'] as List? ?? const []);
    return list
        .map((e) => MatchSuggestion.fromMap(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  // ------------------------------------------------------------------
  // ARKADAŞLIK
  // ------------------------------------------------------------------

  Future<void> sendFriendRequest(String toUid) async {
    final mySnap = await _db.collection('users').doc(uid).get();
    final myInterests = List<String>.from(mySnap.data()?['interests'] ?? const []);

    // Aynı kişiye açık istek varsa tekrar atma
    final dup = await _db
        .collection('friendRequests')
        .where('fromUid', isEqualTo: uid)
        .where('toUid', isEqualTo: toUid)
        .where('status', isEqualTo: 'pending')
        .limit(1)
        .get();
    if (dup.docs.isNotEmpty) return;

    await _db.collection('friendRequests').add({
      'fromUid': uid,
      'toUid': toUid,
      'status': 'pending',
      'fromNickname': mySnap.data()?['nickname'] ?? '',
      'sharedInterests': myInterests,
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  /// Karşı taraf isteği kabul eder. Ebeveyn onayı gerekiyorsa durum
  /// `pending_parent` olur; arkadaşlık ve DM sunucuda kurulur.
  Future<void> respondToRequest(String requestId, bool accept) async {
    await _db.collection('friendRequests').doc(requestId).update({
      'status': accept ? 'accepted' : 'rejected',
      'answeredAt': FieldValue.serverTimestamp(),
      'answeredBy': uid,
    });
  }

  Stream<List<QueryDocumentSnapshot>> incomingRequests() => _db
      .collection('friendRequests')
      .where('toUid', isEqualTo: uid)
      .where('status', isEqualTo: 'pending')
      .orderBy('createdAt', descending: true)
      .snapshots()
      .map((s) => s.docs);

  /// Arkadaş listesi: uid -> profil
  Stream<List<TayfaUser>> friends() {
    return _db
        .collection('users')
        .doc(uid)
        .collection('friends')
        .snapshots()
        .asyncMap((snap) async {
      if (snap.docs.isEmpty) return <TayfaUser>[];
      final ids = snap.docs.map((d) => d.id).take(50).toList();
      final users = await Future.wait(
        ids.map((id) => _db.collection('users').doc(id).get()),
      );
      return users.where((u) => u.exists).map(TayfaUser.fromDoc).toList();
    });
  }

  // ------------------------------------------------------------------
  // SOHBET
  // ------------------------------------------------------------------

  /// DM sohbeti yalnızca sunucu `dmApproved: true` yazdıysa açılır.
  /// Bu metot sadece mevcut sohbeti getirir, olmayanı OLUŞTURMAZ.
  Future<String?> dmChatId(String friendUid) async {
    final id = ([uid, friendUid]..sort()).join('_');
    try {
      final snap = await _db.collection('chats').doc(id).get();
      if (!snap.exists) return null;
      if (snap.data()?['dmApproved'] != true) return null;
      return id;
    } catch (_) {
      return null;
    }
  }

  Stream<QuerySnapshot> messages(String chatId) => _db
      .collection('chats')
      .doc(chatId)
      .collection('messages')
      .orderBy('createdAt', descending: false)
      .limitToLast(100)
      .snapshots();

  Stream<QuerySnapshot> roomMessages(String roomId) => _db
      .collection('rooms')
      .doc(roomId)
      .collection('messages')
      .orderBy('createdAt', descending: false)
      .limitToLast(80)
      .snapshots();

  /// Mesaj gönderir. Ön filtre takılırsa `SafetyBlocked` fırlatır.
  Future<void> sendMessage({
    required String chatId,
    required String text,
    bool isRoom = false,
    String? roomId,
  }) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;
    if (trimmed.length > 500) throw Exception('Mesaj en fazla 500 karakter olabilir.');

    final violation = SafetyFilter.check(trimmed);
    if (violation != null) throw SafetyBlocked(violation);

    final target = isRoom
        ? _db.collection('rooms').doc(roomId).collection('messages')
        : _db.collection('chats').doc(chatId).collection('messages');

    await target.add({
      'senderId': uid,
      'type': 'text',
      'text': trimmed,
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  Stream<List<TayfaRoom>> rooms() => _db
      .collection('rooms')
      .orderBy('name')
      .snapshots()
      .map((s) => s.docs.map(TayfaRoom.fromDoc).toList());

  // ------------------------------------------------------------------
  // ENGELLE / ŞİKAYET ET
  // ------------------------------------------------------------------

  Future<void> blockUser(String blockedUid) async {
    await _db
        .collection('users')
        .doc(uid)
        .collection('blocked')
        .doc(blockedUid)
        .set({'blockedAt': FieldValue.serverTimestamp()});

    // Açık arkadaşlık ve istek varsa kaldır
    await _db
        .collection('users')
        .doc(uid)
        .collection('friends')
        .doc(blockedUid)
        .delete()
        .catchError((_) {});
  }

  Future<void> report({
    required String reportedUserId,
    required String reason,
    String? chatId,
    String? messageId,
    String? roomId,
    String? detail,
  }) async {
    final cleanDetail = (detail ?? '');
    await _db.collection('reports').add({
      'reporterId': uid,
      'reporterType': 'teen',
      'reportedUserId': reportedUserId,
      'reason': reason,
      'detail': cleanDetail.length > 300 ? cleanDetail.substring(0, 300) : cleanDetail,
      'chatId': chatId,
      'messageId': messageId,
      'roomId': roomId,
      'status': 'pending',
      'createdAt': FieldValue.serverTimestamp(),
    });
  }
}

class SafetyBlocked implements Exception {
  final String message;
  SafetyBlocked(this.message);
  @override
  String toString() => message;
}
