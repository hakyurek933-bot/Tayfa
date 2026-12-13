import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../constants.dart';
import '../models/user_model.dart';
import '../services/parent_service.dart';
import '../services/social_service.dart';
import '../widgets/tayfa_ui.dart';

class ChatListScreen extends StatelessWidget {
  const ChatListScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final myUid = FirebaseAuth.instance.currentUser!.uid;

    return Column(
      children: [
        GradientHeader(
          title: 'Sohbet',
          subtitle: 'Birebir mesaj için iki ebeveynin de izni gerekir',
        ),
        Expanded(
          child: StreamBuilder<ParentControls?>(
            stream: ParentService.instance.controls(myUid),
            builder: (context, ctrlSnap) {
              final controls = ctrlSnap.data;

              return StreamBuilder<List<TayfaUser>>(
                stream: SocialService.instance.friends(),
                builder: (context, snap) {
                  final friends = snap.data ?? const <TayfaUser>[];

                  if (snap.connectionState == ConnectionState.waiting) {
                    return const Center(child: CircularProgressIndicator());
                  }

                  return ListView(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                    children: [
                      if (controls != null && !controls.allowDirectMessages)
                        const SafetyCard(
                          icon: Icons.family_restroom,
                          color: TayfaColors.sun,
                          text: 'Ebeveynin birebir mesajlaşmayı henüz açmadı. '
                              'Karşı tarafın ebeveyni de izin vermeli. '
                              'Bu arada ilgi alanı odalarında sohbet edebilirsin.',
                        ),
                      const SizedBox(height: 12),
                      SectionTitle('Arkadaşların (${friends.length})'),
                      if (friends.isEmpty)
                        const EmptyState(
                          emoji: '🫂',
                          title: 'Henüz arkadaşın yok',
                          subtitle: 'Keşfet sekmesinden ortak ilgi alanı olan kişilere istek gönder.',
                        )
                      else
                        ...friends.map((f) => _FriendTile(friend: f, dmAllowed: controls?.allowDirectMessages ?? false)),
                    ],
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }
}

class _FriendTile extends StatelessWidget {
  const _FriendTile({required this.friend, required this.dmAllowed});

  final TayfaUser friend;
  final bool dmAllowed;

  Future<void> _openChat(BuildContext context) async {
    if (!dmAllowed) {
      showTayfaSnack(
        context,
        'Birebir sohbet kapalı. İki ebeveynin de izin vermesi gerekiyor.',
        error: true,
      );
      return;
    }
    final chatId = await SocialService.instance.dmChatId(friend.uid);
    if (chatId == null) {
      if (context.mounted) {
        showTayfaSnack(
          context,
          'Sohbet henüz açılmadı. Karşı tarafın ebeveyni de izin vermeli.',
          error: true,
        );
      }
      return;
    }
    if (!context.mounted) return;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ChatConversationScreen(
          chatId: chatId,
          title: friend.nickname,
          avatarId: friend.avatarId,
          otherUid: friend.uid,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Card(
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          leading: AvatarCircle(avatarId: friend.avatarId, size: 46),
          title: Text(friend.nickname, style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text(
            dmAllowed ? 'Sohbete dokun' : 'Ebeveyn izni bekleniyor',
            style: const TextStyle(fontSize: 12),
          ),
          trailing: Icon(
            dmAllowed ? Icons.arrow_forward_ios : Icons.lock_outline,
            size: 16,
            color: Colors.black26,
          ),
          onTap: () => _openChat(context),
        ),
      ),
    );
  }
}

class ChatConversationScreen extends StatefulWidget {
  const ChatConversationScreen({
    super.key,
    required this.chatId,
    required this.title,
    required this.avatarId,
    required this.otherUid,
  });

  final String chatId;
  final String title;
  final String avatarId;
  final String otherUid;

  @override
  State<ChatConversationScreen> createState() => _ChatConversationScreenState();
}

class _ChatConversationScreenState extends State<ChatConversationScreen> {
  final _controller = TextEditingController();
  final _scroll = ScrollController();
  bool _sending = false;

  @override
  void dispose() {
    _controller.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _controller.text.trim();
    if (text.isEmpty || _sending) return;

    setState(() => _sending = true);
    try {
      await SocialService.instance.sendMessage(chatId: widget.chatId, text: text);
      _controller.clear();
    } catch (e) {
      if (mounted) showTayfaSnack(context, '$e', error: true);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _showSafetyMenu() async {
    final action = await showModalBottomSheet<String>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.report_gmailerrorred, color: TayfaColors.danger),
              title: const Text('Şikayet et'),
              onTap: () => Navigator.pop(context, 'report'),
            ),
            ListTile(
              leading: const Icon(Icons.block, color: Colors.black54),
              title: const Text('Engelle'),
              onTap: () => Navigator.pop(context, 'block'),
            ),
          ],
        ),
      ),
    );

    if (action == 'report') {
      await SocialService.instance.report(
        reportedUserId: widget.otherUid,
        reason: 'Sohbet içinde rahatsız edici davranış',
        chatId: widget.chatId,
      );
      if (mounted) showTayfaSnack(context, 'Şikayetin alındı. Moderatör inceleyecek.');
    } else if (action == 'block') {
      await SocialService.instance.blockUser(widget.otherUid);
      if (mounted) Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final myUid = FirebaseAuth.instance.currentUser!.uid;

    return Scaffold(
      appBar: AppBar(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            AvatarCircle(avatarId: widget.avatarId, size: 32),
            const SizedBox(width: 10),
            Text(widget.title),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.flag_outlined),
            onPressed: _showSafetyMenu,
            tooltip: 'Şikayet et / Engelle',
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: StreamBuilder<QuerySnapshot>(
              stream: SocialService.instance.messages(widget.chatId),
              builder: (context, snap) {
                if (!snap.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final docs = snap.data!.docs;
                if (docs.isEmpty) {
                  return const EmptyState(
                    emoji: '💬',
                    title: 'Sohbeti sen başlat',
                    subtitle: 'Kişisel bilgi paylaşma — filtre yakalar ve ebeveynine bildirilir.',
                  );
                }

                return ListView.builder(
                  controller: _scroll,
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                  itemCount: docs.length,
                  itemBuilder: (context, i) {
                    final m = ChatMessage.fromDoc(docs[i]);
                    final mine = m.senderId == myUid;
                    return _MessageBubble(message: m, mine: mine);
                  },
                );
              },
            ),
          ),
          Container(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
            decoration: BoxDecoration(
              color: Colors.white,
              boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .05), blurRadius: 12)],
            ),
            child: SafeArea(
              top: false,
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _controller,
                      maxLength: TayfaRules.maxMessageLength,
                      minLines: 1,
                      maxLines: 4,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _send(),
                      decoration: const InputDecoration(
                        hintText: 'Mesaj yaz…',
                        counterText: '',
                        contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  CircleAvatar(
                    radius: 24,
                    backgroundColor: TayfaColors.primary,
                    child: IconButton(
                      icon: const Icon(Icons.send_rounded, color: Colors.white, size: 20),
                      onPressed: _sending ? null : _send,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({required this.message, required this.mine});
  final ChatMessage message;
  final bool mine;

  @override
  Widget build(BuildContext context) {
    if (message.isBlocked) {
      return Center(
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 6),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: TayfaColors.danger.withValues(alpha: .08),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: TayfaColors.danger.withValues(alpha: .2)),
          ),
          child: const Text(
            '⚠️ Bu mesaj güvenlik filtresi tarafından engellendi',
            style: TextStyle(fontSize: 12, color: TayfaColors.danger, fontWeight: FontWeight.w600),
          ),
        ),
      );
    }

    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.75),
        decoration: BoxDecoration(
          color: mine ? TayfaColors.primary : Colors.white,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(18),
            topRight: const Radius.circular(18),
            bottomLeft: Radius.circular(mine ? 18 : 4),
            bottomRight: Radius.circular(mine ? 4 : 18),
          ),
        ),
        child: Text(
          message.text,
          style: TextStyle(
            color: mine ? Colors.white : TayfaColors.ink,
            fontSize: 14.5,
            height: 1.4,
          ),
        ),
      ),
    );
  }
}
