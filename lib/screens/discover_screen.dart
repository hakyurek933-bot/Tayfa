import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import '../constants.dart';
import '../models/user_model.dart';
import '../services/social_service.dart';
import '../widgets/tayfa_ui.dart';

class DiscoverScreen extends StatefulWidget {
  const DiscoverScreen({super.key});

  @override
  State<DiscoverScreen> createState() => _DiscoverScreenState();
}

class _DiscoverScreenState extends State<DiscoverScreen> {
  final _social = SocialService.instance;
  List<MatchSuggestion>? _suggestions;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await _social.suggestions(limit: 30);
      if (mounted) setState(() => _suggestions = list);
    } catch (e) {
      if (mounted) setState(() => _error = 'Öneriler yüklenemedi. Tekrar dene.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _sendRequest(MatchSuggestion s) async {
    try {
      await _social.sendFriendRequest(s.uid);
      if (!mounted) return;
      showTayfaSnack(context, '${s.nickname} kişisine arkadaşlık isteği gönderildi.');
      setState(() => _suggestions?.removeWhere((e) => e.uid == s.uid));
    } catch (e) {
      if (mounted) showTayfaSnack(context, 'İstek gönderilemedi: $e', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        GradientHeader(
          title: 'Keşfet',
          subtitle: 'Sana yakın yaşta, ortak ilgi alanı olan kişiler',
          trailing: const AvatarCircle(avatarId: 'avatar_5', size: 44, showRing: true),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _load,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
              children: [
                _IncomingRequests(),
                if (_loading)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 60),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (_error != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 40),
                    child: Column(
                      children: [
                        Text(_error!),
                        const SizedBox(height: 12),
                        OutlinedButton(onPressed: _load, child: const Text('Tekrar dene')),
                      ],
                    ),
                  )
                else if (_suggestions == null || _suggestions!.isEmpty)
                  const EmptyState(
                    emoji: '🔍',
                    title: 'Şu an yeni öneri yok',
                    subtitle:
                        'Profilinde ilgi alanlarını artırırsan daha çok kişiyle eşleşirsin. '
                        'Yeni üyeler geldikçe burada görünür.',
                  )
                else ...[
                  const SectionTitle('Önerilen arkadaşlar'),
                  ..._suggestions!.map((s) => Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: _SuggestionCard(
                          suggestion: s,
                          onAdd: () => _sendRequest(s),
                          onBlock: () async {
                            await _social.blockUser(s.uid);
                            if (mounted) setState(() => _suggestions?.removeWhere((e) => e.uid == s.uid));
                          },
                          onReport: () => _reportSheet(context, s),
                        ),
                      )),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  void _reportSheet(BuildContext context, MatchSuggestion s) {
    final reasons = [
      'Rahatsız edici davranış',
      'Yaşını yanlış söylüyor',
      'Kişisel bilgi istiyor',
      'Başka uygulamaya yönlendiriyor',
      'Uygunsuz dil',
      'Flört/romantik yaklaşım',
    ];

    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Şikayet et', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
            ),
            ...reasons.map((r) => ListTile(
                  title: Text(r),
                  onTap: () async {
                    Navigator.pop(context);
                    await _social.report(reportedUserId: s.uid, reason: r);
                    if (context.mounted) {
                      showTayfaSnack(context, 'Şikayetin alındı. Moderatör ekibi inceleyecek.');
                    }
                  },
                )),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}

class _SuggestionCard extends StatelessWidget {
  const _SuggestionCard({
    required this.suggestion,
    required this.onAdd,
    required this.onBlock,
    required this.onReport,
  });

  final MatchSuggestion suggestion;
  final VoidCallback onAdd;
  final VoidCallback onBlock;
  final VoidCallback onReport;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                AvatarCircle(avatarId: suggestion.avatarId, size: 54),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              suggestion.nickname,
                              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              color: TayfaColors.mint.withValues(alpha: .15),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              '${suggestion.age} yaş',
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF12876A),
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (suggestion.bio.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          suggestion.bio,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12.5, color: Colors.black54),
                        ),
                      ],
                    ],
                  ),
                ),
                PopupMenuButton<String>(
                  icon: const Icon(Icons.more_vert, size: 20),
                  onSelected: (v) => v == 'block' ? onBlock() : onReport(),
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'report', child: Text('Şikayet et')),
                    PopupMenuItem(value: 'block', child: Text('Engelle')),
                  ],
                ),
              ],
            ),
            if (suggestion.sharedInterests.isNotEmpty) ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: suggestion.sharedInterests
                    .map((i) => InterestChip(interest: i, highlight: true))
                    .toList(),
              ),
            ],
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: FilledButton.tonalIcon(
                onPressed: onAdd,
                icon: const Icon(Icons.person_add_alt_1, size: 18),
                label: const Text('Arkadaşlık isteği gönder'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _IncomingRequests extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<QueryDocumentSnapshot>>(
      stream: SocialService.instance.incomingRequests(),
      builder: (context, snap) {
        final docs = snap.data ?? const [];
        if (docs.isEmpty) return const SizedBox.shrink();

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SectionTitle('Gelen istekler (${docs.length})'),
            ...docs.map((d) {
              final data = d.data() as Map<String, dynamic>;
              return Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                  leading: const AvatarCircle(avatarId: 'avatar_4', size: 44),
                  title: Text(
                    data['fromNickname'] ?? 'Tayfa üyesi',
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5),
                  ),
                  subtitle: const Text('Arkadaş olmak istiyor', style: TextStyle(fontSize: 12)),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.close, color: Colors.black38),
                        onPressed: () => SocialService.instance.respondToRequest(d.id, false),
                      ),
                      IconButton(
                        icon: const Icon(Icons.check_circle, color: TayfaColors.mint),
                        onPressed: () => SocialService.instance.respondToRequest(d.id, true),
                      ),
                    ],
                  ),
                ),
              );
            }),
          ],
        );
      },
    );
  }
}
