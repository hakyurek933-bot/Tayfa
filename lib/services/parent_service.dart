import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../models/user_model.dart';

/// Ebeveyn paneli veri katmanı.
class ParentService {
  ParentService._();
  static final ParentService instance = ParentService._();

  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final FirebaseFunctions _fn =
      FirebaseFunctions.instanceFor(region: 'europe-west1');

  String get parentUid => FirebaseAuth.instance.currentUser!.uid;

  /// Bu ebeveyne bağlı çocuklar.
  Stream<List<TayfaUser>> linkedChildren() {
    return _db
        .collection('parentLinks')
        .where('parentUid', isEqualTo: parentUid)
        .where('status', isEqualTo: 'active')
        .snapshots()
        .asyncMap((snap) async {
      final children = <TayfaUser>[];
      for (final link in snap.docs) {
        final doc = await _db.collection('users').doc(link.data()['childId']).get();
        if (doc.exists) children.add(TayfaUser.fromDoc(doc));
      }
      return children;
    });
  }

  Stream<ParentControls?> controls(String childId) => _db
      .collection('parentControls')
      .doc(childId)
      .snapshots()
      .map((s) => s.exists ? ParentControls.fromDoc(s) : null);

  /// Ayarları günceller. `frozen` burada değiştirilmez — freeze ayrı callable.
  Future<void> updateControls({
    required String childId,
    required int dailyLimitMinutes,
    required int quietStart,
    required int quietEnd,
    required bool requireFriendApproval,
    required bool allowDirectMessages,
  }) async {
    await _db.collection('parentControls').doc(childId).update({
      'dailyLimitMinutes': dailyLimitMinutes,
      'quietStart': quietStart,
      'quietEnd': quietEnd,
      'requireFriendApproval': requireFriendApproval,
      'allowDirectMessages': allowDirectMessages,
    });
  }

  Stream<List<TayfaUser>> childFriends(String childId) {
    return _db
        .collection('users')
        .doc(childId)
        .collection('friends')
        .snapshots()
        .asyncMap((snap) async {
      final out = <TayfaUser>[];
      for (final f in snap.docs.take(100)) {
        final doc = await _db.collection('users').doc(f.id).get();
        if (doc.exists) out.add(TayfaUser.fromDoc(doc));
      }
      return out;
    });
  }

  Stream<List<Map<String, dynamic>>> notifications() => _db
      .collection('parentNotifications')
      .where('parentUid', isEqualTo: parentUid)
      .orderBy('createdAt', descending: true)
      .limit(50)
      .snapshots()
      .map((s) => s.docs.map((d) {
            final data = Map<String, dynamic>.from(d.data());
            data['id'] = d.id;
            return data;
          }).toList());

  Future<void> markRead(String notifId) =>
      _db.collection('parentNotifications').doc(notifId).update({'isRead': true});

  /// Bekleyen arkadaşlık istekleri (çocuk için).
  Stream<List<QueryDocumentSnapshot>> pendingRequests(String childId) => _db
      .collection('friendRequests')
      .where('toUid', isEqualTo: childId)
      .where('status', isEqualTo: 'pending')
      .snapshots()
      .map((s) => s.docs);

  Future<void> decideFriendRequest(String requestId, bool accept) async {
    await _db.collection('friendRequests').doc(requestId).update({
      'status': accept ? 'accepted' : 'rejected',
      'answeredAt': FieldValue.serverTimestamp(),
      'answeredBy': parentUid,
      'decidedByParent': true,
    });
  }

  Future<void> freeze(String childId, bool frozen) async {
    await _fn.httpsCallable('freezeChildAccount').call({
      'childUid': childId,
      'frozen': frozen,
    });
  }

  /// KVKK m.7 — tüm verileri kalıcı sil.
  Future<void> deleteChildAccount(String childId) async {
    await _fn.httpsCallable('deleteChildAccount').call({'childUid': childId});
  }

  /// Haftalık özeti panelde gösterilmek üzere getirir.
  Future<Map<String, dynamic>?> weeklySummary(String childId) async {
    final snap = await _db.collection('weeklyReports').doc(childId).get();
    return snap.exists ? Map<String, dynamic>.from(snap.data()!) : null;
  }

  /// Onay kodu ile çocuk eşleştirme.
  Future<String> linkWithCode(String code) async {
    final res =
        await _fn.httpsCallable('approveParentConsent').call({'consentCode': code.trim()});
    return (res.data as Map)['childId'] as String;
  }
}
