import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../models/user_model.dart';

/// Günlük süre sınırı ve gece sessiz saatleri.
///
/// Sunucu (`recordUsage`) sayacı yazar; istemci 30 saniyede bir nabız atar.
/// Kilit kararı **sunucudan** gelir — cihaz saati kurcalansa bile sınır korunur.
class UsageService {
  UsageService._();
  static final UsageService instance = UsageService._();

  final FirebaseFunctions _fn =
      FirebaseFunctions.instanceFor(region: 'europe-west1');
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  Timer? _timer;
  final _lockController = StreamController<UsageLock>.broadcast();
  Stream<UsageLock> get lockStream => _lockController.stream;
  UsageLock _last = const UsageLock.unlocked();

  UsageLock get last => _last;

  Future<ParentControls?> _controls() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return null;
    final snap = await _db.collection('parentControls').doc(uid).get();
    return snap.exists ? ParentControls.fromDoc(snap) : null;
  }

  void start() {
    _timer?.cancel();
    _tick();
    _timer = Timer.periodic(const Duration(seconds: 30), (_) => _tick());
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
  }

  Future<void> _tick() async {
    final ctrl = await _controls();
    if (ctrl == null) return;

    // 1) Dondurulmuş
    if (ctrl.frozen) {
      _emit(const UsageLock.locked(
        reason: UsageLockReason.frozen,
        message: 'Hesabın ebeveynin tarafından donduruldu.',
      ));
      return;
    }

    // 2) Gece sessiz saatleri
    if (ctrl.isQuietNow) {
      _emit(UsageLock.locked(
        reason: UsageLockReason.quietHours,
        message:
            'Gece sessiz saatleri (${ctrl.quietLabel}). Sabah görüşürüz.',
      ));
      return;
    }

    // 3) Sunucu sayacı
    try {
      final res = await _fn.httpsCallable('recordUsage').call({'seconds': 30});
      final data = Map<String, dynamic>.from(res.data as Map);
      final allowed = data['allowed'] == true;
      final used = (data['minutesUsed'] as num?)?.toInt() ?? 0;
      final limit = (data['limitMinutes'] as num?)?.toInt() ?? 0;

      if (!allowed) {
        _emit(UsageLock.locked(
          reason: UsageLockReason.dailyLimit,
          message: 'Günlük kullanım süren doldu ($used/$limit dk). Yarın devam.',
        ));
        return;
      }
      _emit(UsageLock.unlocked(usedMinutes: used, limitMinutes: limit));
    } catch (_) {
      // Ağ hatasında kilitleme yapma — fail-open sadece görüntüleme için.
    }
  }

  void _emit(UsageLock lock) {
    _last = lock;
    if (!_lockController.isClosed) _lockController.add(lock);
  }

  void dispose() {
    stop();
    _lockController.close();
  }
}

enum UsageLockReason { none, frozen, quietHours, dailyLimit }

class UsageLock {
  final bool isLocked;
  final UsageLockReason reason;
  final String message;
  final int usedMinutes;
  final int limitMinutes;

  const UsageLock({
    required this.isLocked,
    this.reason = UsageLockReason.none,
    this.message = '',
    this.usedMinutes = 0,
    this.limitMinutes = 0,
  });

  const UsageLock.unlocked({this.usedMinutes = 0, this.limitMinutes = 0})
      : isLocked = false,
        reason = UsageLockReason.none,
        message = '';

  const UsageLock.locked({
    required this.reason,
    required this.message,
  })  : isLocked = true,
        usedMinutes = 0,
        limitMinutes = 0;
}
