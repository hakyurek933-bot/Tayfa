import 'package:cloud_firestore/cloud_firestore.dart';

/// Tayfa kullanıcısı.
///
/// roller: `teen` (14-16), `parent`, `moderator`
/// durumlar: `pending_parent`, `active`, `frozen`, `archived`, `suspended`
class TayfaUser {
  final String uid;
  final String role;
  final String status;
  final String nickname;
  final String avatarId;
  final int age;
  final DateTime? birthDate;
  final List<String> interests;
  final String bio;
  final String? parentEmail;
  final String? parentUid;
  final bool parentApproved;
  final int friendCount;
  final bool safetyIntroSeen;

  const TayfaUser({
    required this.uid,
    required this.role,
    required this.status,
    required this.nickname,
    required this.avatarId,
    required this.age,
    this.birthDate,
    this.interests = const [],
    this.bio = '',
    this.parentEmail,
    this.parentUid,
    this.parentApproved = false,
    this.friendCount = 0,
    this.safetyIntroSeen = false,
  });

  bool get isTeen => role == 'teen';
  bool get isParent => role == 'parent';
  bool get isModerator => role == 'moderator';
  bool get isActive => status == 'active' && parentApproved;
  bool get isArchived => status == 'archived';
  bool get isFrozen => status == 'frozen';
  bool get isSuspended => status == 'suspended';

  factory TayfaUser.fromDoc(DocumentSnapshot doc) {
    final d = (doc.data() as Map<String, dynamic>?) ?? {};
    return TayfaUser(
      uid: doc.id,
      role: d['role'] ?? 'teen',
      status: d['status'] ?? 'pending_parent',
      nickname: d['nickname'] ?? 'Tayfa üyesi',
      avatarId: d['avatarId'] ?? 'avatar_1',
      age: (d['age'] as num?)?.toInt() ?? 16,
      birthDate: (d['birthDate'] as Timestamp?)?.toDate(),
      interests: List<String>.from(d['interests'] ?? const []),
      bio: d['bio'] ?? '',
      parentEmail: d['parentEmail'],
      parentUid: d['parentUid'],
      parentApproved: d['parentApproved'] == true,
      friendCount: (d['friendCount'] as num?)?.toInt() ?? 0,
      safetyIntroSeen: d['safetyIntroSeen'] == true,
    );
  }

  Map<String, dynamic> toMap() => {
        'uid': uid,
        'role': role,
        'status': status,
        'nickname': nickname,
        'avatarId': avatarId,
        'age': age,
        'birthDate': birthDate == null ? null : Timestamp.fromDate(birthDate!),
        'interests': interests,
        'bio': bio,
        'parentEmail': parentEmail,
        'parentApproved': parentApproved,
        'friendCount': friendCount,
        'createdAt': FieldValue.serverTimestamp(),
      };
}

/// Ebeveyn tarafından yönetilen ayarlar.
class ParentControls {
  final String childId;
  final int dailyLimitMinutes; // 0 = sınırsız
  final int quietStart; // 2200
  final int quietEnd; // 700
  final bool requireFriendApproval;
  final bool allowDirectMessages;
  final bool allowVoiceCalls;
  final bool frozen;
  final int todayMinutes;

  const ParentControls({
    required this.childId,
    this.dailyLimitMinutes = 60,
    this.quietStart = 2200,
    this.quietEnd = 700,
    this.requireFriendApproval = true,
    this.allowDirectMessages = false,
    this.allowVoiceCalls = false,
    this.frozen = false,
    this.todayMinutes = 0,
  });

  factory ParentControls.fromDoc(DocumentSnapshot doc) {
    final d = (doc.data() as Map<String, dynamic>?) ?? {};
    return ParentControls(
      childId: doc.id,
      dailyLimitMinutes: (d['dailyLimitMinutes'] as num?)?.toInt() ?? 60,
      quietStart: (d['quietStart'] as num?)?.toInt() ?? 2200,
      quietEnd: (d['quietEnd'] as num?)?.toInt() ?? 700,
      requireFriendApproval: d['requireFriendApproval'] != false,
      allowDirectMessages: d['allowDirectMessages'] == true,
      allowVoiceCalls: d['allowVoiceCalls'] == true,
      frozen: d['frozen'] == true,
      todayMinutes: (d['todayMinutes'] as num?)?.toInt() ?? 0,
    );
  }

  String get quietLabel => '${_fmt(quietStart)} - ${_fmt(quietEnd)}';
  static String _fmt(int v) =>
      '${(v ~/ 100).toString().padLeft(2, '0')}:${(v % 100).toString().padLeft(2, '0')}';

  /// Şu an sessiz saat penceresinde miyiz?
  bool get isQuietNow {
    final now = DateTime.now();
    final h = now.hour * 100 + now.minute;
    return quietStart <= quietEnd
        ? (h >= quietStart && h < quietEnd)
        : (h >= quietStart || h < quietEnd);
  }

  Map<String, dynamic> toMap() => {
        'childId': childId,
        'dailyLimitMinutes': dailyLimitMinutes,
        'quietStart': quietStart,
        'quietEnd': quietEnd,
        'requireFriendApproval': requireFriendApproval,
        'allowDirectMessages': allowDirectMessages,
        'frozen': frozen,
      };
}

class ChatMessage {
  final String id;
  final String senderId;
  final String text;
  final bool isBlocked;
  final DateTime? createdAt;

  const ChatMessage({
    required this.id,
    required this.senderId,
    required this.text,
    this.isBlocked = false,
    this.createdAt,
  });

  factory ChatMessage.fromDoc(DocumentSnapshot doc) {
    final d = (doc.data() as Map<String, dynamic>?) ?? {};
    return ChatMessage(
      id: doc.id,
      senderId: d['senderId'] ?? '',
      text: d['text'] ?? '',
      isBlocked: d['isBlocked'] == true,
      createdAt: (d['createdAt'] as Timestamp?)?.toDate(),
    );
  }
}

class MatchSuggestion {
  final String uid;
  final String nickname;
  final String avatarId;
  final int age;
  final String bio;
  final List<String> sharedInterests;
  final int score;

  const MatchSuggestion({
    required this.uid,
    required this.nickname,
    required this.avatarId,
    required this.age,
    required this.bio,
    required this.sharedInterests,
    required this.score,
  });

  factory MatchSuggestion.fromMap(Map<String, dynamic> m) => MatchSuggestion(
        uid: m['uid'] as String,
        nickname: m['nickname'] as String? ?? 'Tayfa üyesi',
        avatarId: m['avatarId'] as String? ?? 'avatar_1',
        age: (m['age'] as num?)?.toInt() ?? 16,
        bio: m['bio'] as String? ?? '',
        sharedInterests: List<String>.from(m['sharedInterests'] ?? const []),
        score: (m['score'] as num?)?.toInt() ?? 0,
      );
}

class TayfaRoom {
  final String id;
  final String name;
  final String emoji;
  final String interest;
  final String description;
  final int memberCount;

  const TayfaRoom({
    required this.id,
    required this.name,
    required this.emoji,
    required this.interest,
    this.description = '',
    this.memberCount = 0,
  });

  factory TayfaRoom.fromDoc(DocumentSnapshot doc) {
    final d = (doc.data() as Map<String, dynamic>?) ?? {};
    return TayfaRoom(
      id: doc.id,
      name: d['name'] ?? 'Oda',
      emoji: d['emoji'] ?? '💬',
      interest: d['interest'] ?? '',
      description: d['description'] ?? '',
      memberCount: (d['memberCount'] as num?)?.toInt() ?? 0,
    );
  }
}
