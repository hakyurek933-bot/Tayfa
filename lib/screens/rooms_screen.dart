import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../constants.dart';
import '../models/user_model.dart';
import '../services/social_service.dart';
import '../widgets/tayfa_ui.dart';

class RoomsScreen extends StatelessWidget {
  const RoomsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        GradientHeader(
          title: 'Odalar',
          subtitle: 'İlgi alanı grupları • moderasyonlu',
        ),
        Expanded(
          child: StreamBuilder<List<TayfaRoom>>(
            stream: SocialService.instance.rooms(),
            builder: (context, snap) {
              if (!snap.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              final rooms = snap.data!;
              if (rooms.isEmpty) {
                return const EmptyState(
                  emoji: '🚪',
                  title: 'Oda bulunamadı',
                  subtitle: 'Moderatör ekibi yeni odalar açtığında burada görünecek.',
                );
              }

              return ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                children: [
                  const SafetyCard(
                    text: 'Odalar herkesin görebildiği açık alanlardır ve moderatörler izler. '
                        'Kişisel bilgi paylaşma.',
                  ),
                  const SectionTitle('Tüm odalar'),
                  ...rooms.map((r) => Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Card(
                          child: ListTile(
                            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                            leading: Container(
                              width: 50,
                              height: 50,
                              decoration: BoxDecoration(
                                color: TayfaColors.primary.withValues(alpha: .1),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              alignment: Alignment.center,
                              child: Text(r.emoji, style: const TextStyle(fontSize: 24)),
                            ),
                            title: Text(r.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                            subtitle: Text(
                              r.description.isEmpty
                                  ? '${r.memberCount} kişi'
                                  : '${r.description}\n${r.memberCount} kişi',
                              style: const TextStyle(fontSize: 12),
                            ),
                            isThreeLine: r.description.isNotEmpty,
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => RoomChatScreen(room: r),
                              ),
                            ),
                          ),
                        ),
                      )),
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}

class RoomChatScreen extends StatefulWidget {
  const RoomChatScreen({super.key, required this.room});
  final TayfaRoom room;

  @override
  State<RoomChatScreen> createState() => _RoomChatScreenState();
}

class _RoomChatScreenState extends State<RoomChatScreen> {
  final _controller = TextEditingController();
  bool _sending = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _controller.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      await SocialService.instance.sendMessage(
        chatId: widget.room.id,
        text: text,
        isRoom: true,
        roomId: widget.room.id,
      );
      _controller.clear();
    } catch (e) {
      if (mounted) showTayfaSnack(context, '$e', error: true);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _reportMessage(String senderId, String messageId) async {
    await SocialService.instance.report(
      reportedUserId: senderId,
      reason: 'Oda mesajında uygunsuz içerik',
      roomId: widget.room.id,
      messageId: messageId,
    );
    if (mounted) showTayfaSnack(context, 'Şikayetin alındı.');
  }

  @override
  Widget build(BuildContext context) {
    final myUid = FirebaseAuth.instance.currentUser!.uid;

    return Scaffold(
      appBar: AppBar(
        title: Text('${widget.room.emoji} ${widget.room.name}'),
      ),
      body: Column(
        children: [
          Expanded(
            child: StreamBuilder<QuerySnapshot>(
              stream: SocialService.instance.roomMessages(widget.room.id),
              builder: (context, snap) {
                if (!snap.hasData) return const Center(child: CircularProgressIndicator());
                final docs = snap.data!.docs;
                if (docs.isEmpty) {
                  return const EmptyState(
                    emoji: '✨',
                    title: 'İlk mesajı sen yaz',
                    subtitle: 'Oda sohbeti herkese açıktır, moderatörler izler.',
                  );
                }

                return ListView.builder(
                  padding: const EdgeInsets.all(14),
                  itemCount: docs.length,
                  itemBuilder: (context, i) {
                    final d = docs[i];
                    final m = ChatMessage.fromDoc(d);
                    final mine = m.senderId == myUid;

                    if (m.isBlocked) {
                      return const Padding(
                        padding: EdgeInsets.symmetric(vertical: 6),
                        child: Center(
                          child: Text(
                            '⚠️ Filtrelenen mesaj',
                            style: TextStyle(fontSize: 11.5, color: TayfaColors.danger),
                          ),
                        ),
                      );
                    }

                    return Align(
                      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
                      child: GestureDetector(
                        onLongPress: mine ? null : () => _reportMessage(m.senderId, m.id),
                        child: Container(
                          margin: const EdgeInsets.symmetric(vertical: 4),
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                          constraints: BoxConstraints(
                            maxWidth: MediaQuery.of(context).size.width * .78,
                          ),
                          decoration: BoxDecoration(
                            color: mine ? TayfaColors.primary : Colors.white,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Text(
                            m.text,
                            style: TextStyle(
                              color: mine ? Colors.white : TayfaColors.ink,
                              fontSize: 14,
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
          Container(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
            color: Colors.white,
            child: SafeArea(
              top: false,
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _controller,
                      maxLength: 500,
                      onSubmitted: (_) => _send(),
                      decoration: const InputDecoration(
                        hintText: 'Odaya yaz…',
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
