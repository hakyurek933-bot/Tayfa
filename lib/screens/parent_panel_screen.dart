import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import '../constants.dart';
import '../models/user_model.dart';
import '../services/auth_service.dart';
import '../services/parent_service.dart';
import '../widgets/tayfa_ui.dart';

class ParentPanelScreen extends StatefulWidget {
  const ParentPanelScreen({super.key});

  @override
  State<ParentPanelScreen> createState() => _ParentPanelScreenState();
}

class _ParentPanelScreenState extends State<ParentPanelScreen> {
  final _svc = ParentService.instance;
  final _codeCtrl = TextEditingController();
  bool _linking = false;

  @override
  void dispose() {
    _codeCtrl.dispose();
    super.dispose();
  }

  Future<void> _linkChild() async {
    final code = _codeCtrl.text.trim();
    if (!RegExp(r'^\d{6}$').hasMatch(code)) {
      showTayfaSnack(context, '6 haneli onay kodunu gir.', error: true);
      return;
    }
    setState(() => _linking = true);
    try {
      await _svc.linkWithCode(code);
      _codeCtrl.clear();
      if (mounted) showTayfaSnack(context, 'Çocuğun hesabı onaylandı ve eşleştirildi.');
    } catch (e) {
      if (mounted) {
        showTayfaSnack(
          context,
          'Eşleştirilemedi. Kod yanlış olabilir veya kod, giriş yaptığın '
              'e-postaya ait değil.',
          error: true,
        );
      }
    } finally {
      if (mounted) setState(() => _linking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Ebeveyn Paneli'),
        actions: [
          IconButton(
            icon: const Icon(Icons.logout),
            onPressed: () => AuthService.instance.signOut(),
            tooltip: 'Çıkış',
          ),
        ],
      ),
      body: StreamBuilder<List<TayfaUser>>(
        stream: _svc.linkedChildren(),
        builder: (context, snap) {
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final children = snap.data!;

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
            children: [
              if (children.isEmpty)
                _LinkCard(
                  controller: _codeCtrl,
                  linking: _linking,
                  onLink: _linkChild,
                ),
              if (children.isEmpty) const SizedBox(height: 20),
              ...children.map((child) => _ChildSection(child: child)),
              const SizedBox(height: 24),
              _NotificationsSection(),
              const SizedBox(height: 24),
              _LegalSection(),
            ],
          );
        },
      ),
    );
  }
}

// ----------------------------------------------------------------------
// Çocuk bağlama
// ----------------------------------------------------------------------

class _LinkCard extends StatelessWidget {
  const _LinkCard({
    required this.controller,
    required this.linking,
    required this.onLink,
  });

  final TextEditingController controller;
  final bool linking;
  final VoidCallback onLink;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Row(
              children: [
                Icon(Icons.family_restroom, color: TayfaColors.primary),
                SizedBox(width: 10),
                Text('Çocuk hesabını eşleştir',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
              ],
            ),
            const SizedBox(height: 10),
            const Text(
              'Çocuğun kayıt olurken girdiği ebeveyn e-postasına bir onay kodu gönderilir. '
              'O e-postayla giriş yaptıysan kodu buraya gir.',
              style: TextStyle(fontSize: 12.5, height: 1.5, color: Colors.black54),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: controller,
              keyboardType: TextInputType.number,
              maxLength: 6,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 22, letterSpacing: 8, fontWeight: FontWeight.w800),
              decoration: const InputDecoration(
                labelText: '6 haneli onay kodu',
                counterText: '',
              ),
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: linking ? null : onLink,
              child: Text(linking ? 'Eşleştiriliyor…' : 'Onayla ve eşleştir'),
            ),
          ],
        ),
      ),
    );
  }
}

// ----------------------------------------------------------------------
// Çocuk bölümü
// ----------------------------------------------------------------------

class _ChildSection extends StatelessWidget {
  const _ChildSection({required this.child});
  final TayfaUser child;

  @override
  Widget build(BuildContext context) {
    final svc = ParentService.instance;

    return StreamBuilder<ParentControls?>(
      stream: svc.controls(child.uid),
      builder: (context, ctrlSnap) {
        final c = ctrlSnap.data;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    AvatarCircle(avatarId: child.avatarId, size: 56),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            child.nickname,
                            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            '${child.age} yaş • ${child.status == 'active' ? 'Aktif' : child.status}',
                            style: const TextStyle(fontSize: 12.5, color: Colors.black54),
                          ),
                        ],
                      ),
                    ),
                    if (c != null)
                      Switch(
                        value: !c.frozen,
                        onChanged: (active) async {
                          try {
                            await svc.freeze(child.uid, !active);
                            if (context.mounted) {
                              showTayfaSnack(
                                context,
                                active ? 'Hesap açıldı.' : 'Hesap donduruldu.',
                              );
                            }
                          } catch (e) {
                            if (context.mounted) {
                              showTayfaSnack(context, 'İşlem başarısız: $e', error: true);
                            }
                          }
                        },
                      ),
                  ],
                ),
              ),
            ),
            if (c != null) ...[
              const SectionTitle('Kullanım kontrolü'),
              _ControlsCard(child: child, controls: c),
            ],
            const SectionTitle('Arkadaş listesi'),
            _FriendsList(child: child),
            const SectionTitle('Bekleyen arkadaş istekleri'),
            _PendingRequests(child: child),
            const SizedBox(height: 20),
          ],
        );
      },
    );
  }
}

class _ControlsCard extends StatelessWidget {
  const _ControlsCard({required this.child, required this.controls});
  final TayfaUser child;
  final ParentControls controls;

  Future<void> _save(BuildContext context, ParentControls updated) async {
    try {
      await ParentService.instance.updateControls(
        childId: child.uid,
        dailyLimitMinutes: updated.dailyLimitMinutes,
        quietStart: updated.quietStart,
        quietEnd: updated.quietEnd,
        requireFriendApproval: updated.requireFriendApproval,
        allowDirectMessages: updated.allowDirectMessages,
      );
    } catch (e) {
      if (context.mounted) showTayfaSnack(context, 'Ayar kaydedilemedi: $e', error: true);
    }
  }

  Future<void> _pickTime(BuildContext context, bool start) async {
    final current = start ? controls.quietStart : controls.quietEnd;
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: current ~/ 100, minute: current % 100),
      helpText: start ? 'Sessiz saat başlangıcı' : 'Sessiz saat bitişi',
    );
    if (picked == null || !context.mounted) return;

    final value = picked.hour * 100 + picked.minute;
    await _save(
      context,
      ParentControls(
        childId: controls.childId,
        dailyLimitMinutes: controls.dailyLimitMinutes,
        quietStart: start ? value : controls.quietStart,
        quietEnd: start ? controls.quietEnd : value,
        requireFriendApproval: controls.requireFriendApproval,
        allowDirectMessages: controls.allowDirectMessages,
        frozen: controls.frozen,
        todayMinutes: controls.todayMinutes,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.timer_outlined, size: 18, color: Colors.black54),
                const SizedBox(width: 8),
                const Text('Günlük süre sınırı', style: TextStyle(fontWeight: FontWeight.w700)),
                const Spacer(),
                Text(
                  controls.dailyLimitMinutes == 0
                      ? 'Sınırsız'
                      : '${controls.dailyLimitMinutes} dk',
                  style: const TextStyle(
                    fontWeight: FontWeight.w900,
                    color: TayfaColors.primary,
                  ),
                ),
              ],
            ),
            Slider(
              value: controls.dailyLimitMinutes.toDouble(),
              min: 0,
              max: 240,
              divisions: 24,
              activeColor: TayfaColors.primary,
              label: controls.dailyLimitMinutes == 0
                  ? 'Sınırsız'
                  : '${controls.dailyLimitMinutes} dk',
              onChanged: (_) {},
              onChangeEnd: (v) => _save(
                context,
                ParentControls(
                  childId: controls.childId,
                  dailyLimitMinutes: v.round(),
                  quietStart: controls.quietStart,
                  quietEnd: controls.quietEnd,
                  requireFriendApproval: controls.requireFriendApproval,
                  allowDirectMessages: controls.allowDirectMessages,
                  frozen: controls.frozen,
                  todayMinutes: controls.todayMinutes,
                ),
              ),
            ),
            const Divider(height: 1),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.bedtime_outlined, size: 20),
              title: const Text('Gece sessiz saatleri', style: TextStyle(fontSize: 14)),
              subtitle: Text(controls.quietLabel, style: const TextStyle(fontSize: 12)),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextButton(
                    onPressed: () => _pickTime(context, true),
                    child: const Text('Başlangıç'),
                  ),
                  TextButton(
                    onPressed: () => _pickTime(context, false),
                    child: const Text('Bitiş'),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              secondary: const Icon(Icons.person_add_outlined, size: 20),
              title: const Text('Yeni arkadaş isteklerini ben onaylayayım',
                  style: TextStyle(fontSize: 14)),
              subtitle: const Text(
                'Açıksa her yeni istek onayınızı bekler.',
                style: TextStyle(fontSize: 11.5),
              ),
              value: controls.requireFriendApproval,
              onChanged: (v) => _save(
                context,
                ParentControls(
                  childId: controls.childId,
                  dailyLimitMinutes: controls.dailyLimitMinutes,
                  quietStart: controls.quietStart,
                  quietEnd: controls.quietEnd,
                  requireFriendApproval: v,
                  allowDirectMessages: controls.allowDirectMessages,
                  frozen: controls.frozen,
                  todayMinutes: controls.todayMinutes,
                ),
              ),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              secondary: const Icon(Icons.chat_bubble_outline, size: 20),
              title: const Text('Birebir mesajlaşmaya izin ver', style: TextStyle(fontSize: 14)),
              subtitle: const Text(
                'Karşı tarafın ebeveyni de izin vermeden sohbet açılmaz.',
                style: TextStyle(fontSize: 11.5),
              ),
              value: controls.allowDirectMessages,
              onChanged: (v) => _save(
                context,
                ParentControls(
                  childId: controls.childId,
                  dailyLimitMinutes: controls.dailyLimitMinutes,
                  quietStart: controls.quietStart,
                  quietEnd: controls.quietEnd,
                  requireFriendApproval: controls.requireFriendApproval,
                  allowDirectMessages: v,
                  frozen: controls.frozen,
                  todayMinutes: controls.todayMinutes,
                ),
              ),
            ),
            const Divider(height: 1),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.insights_outlined, size: 20),
              title: const Text('Bugünkü kullanım', style: TextStyle(fontSize: 14)),
              trailing: Text(
                '${controls.todayMinutes} dk',
                style: const TextStyle(fontWeight: FontWeight.w800, color: TayfaColors.primary),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FriendsList extends StatelessWidget {
  const _FriendsList({required this.child});
  final TayfaUser child;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<TayfaUser>>(
      stream: ParentService.instance.childFriends(child.uid),
      builder: (context, snap) {
        if (!snap.hasData) return const LinearProgressIndicator(minHeight: 2);
        final friends = snap.data!;
        if (friends.isEmpty) {
          return const Card(
            child: Padding(
              padding: EdgeInsets.all(18),
              child: Text(
                'Henüz onaylı arkadaş yok.',
                style: TextStyle(fontSize: 13, color: Colors.black54),
              ),
            ),
          );
        }
        return Card(
          child: Column(
            children: friends
                .map((f) => ListTile(
                      dense: true,
                      leading: AvatarCircle(avatarId: f.avatarId, size: 38),
                      title: Text(f.nickname, style: const TextStyle(fontWeight: FontWeight.w600)),
                      subtitle: Text(
                        '${f.age} yaş • ${f.interests.take(3).map(TayfaInterests.label).join(', ')}',
                        style: const TextStyle(fontSize: 11.5),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ))
                .toList(),
          ),
        );
      },
    );
  }
}

class _PendingRequests extends StatelessWidget {
  const _PendingRequests({required this.child});
  final TayfaUser child;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<QueryDocumentSnapshot>>(
      stream: ParentService.instance.pendingRequests(child.uid),
      builder: (context, snap) {
        final docs = snap.data ?? const [];
        if (docs.isEmpty) {
          return const Card(
            child: Padding(
              padding: EdgeInsets.all(18),
              child: Text('Bekleyen istek yok.', style: TextStyle(fontSize: 13, color: Colors.black54)),
            ),
          );
        }
        return Card(
          child: Column(
            children: docs.map((d) {
              final data = d.data() as Map<String, dynamic>;
              return ListTile(
                dense: true,
                title: Text(
                  data['fromNickname'] ?? 'Tayfa üyesi',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: const Text('Arkadaşlık isteği', style: TextStyle(fontSize: 11.5)),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.close, size: 20, color: Colors.black38),
                      onPressed: () async {
                        await ParentService.instance.decideFriendRequest(d.id, false);
                      },
                    ),
                    IconButton(
                      icon: const Icon(Icons.check, size: 20, color: TayfaColors.mint),
                      onPressed: () async {
                        await ParentService.instance.decideFriendRequest(d.id, true);
                      },
                    ),
                  ],
                ),
              );
            }).toList(),
          ),
        );
      },
    );
  }
}

// ----------------------------------------------------------------------
// Bildirimler
// ----------------------------------------------------------------------

class _NotificationsSection extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionTitle('Güvenlik bildirimleri'),
        StreamBuilder<List<Map<String, dynamic>>>(
          stream: ParentService.instance.notifications(),
          builder: (context, snap) {
            final items = snap.data ?? const [];
            if (items.isEmpty) {
              return const Card(
                child: Padding(
                  padding: EdgeInsets.all(18),
                  child: Text(
                    'Henüz bildirim yok. Filtreye takılan mesajlar burada anında görünür.',
                    style: TextStyle(fontSize: 13, color: Colors.black54),
                  ),
                ),
              );
            }

            return Column(
              children: items.take(15).map((n) {
                final severity = n['severity'] ?? 'low';
                final isHigh = severity == 'high';
                return Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    leading: Icon(
                      isHigh ? Icons.warning_amber_rounded : Icons.notifications_none,
                      color: isHigh ? TayfaColors.danger : TayfaColors.primary,
                    ),
                    title: Text(
                      n['title'] ?? '',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: n['isRead'] == true ? FontWeight.w500 : FontWeight.w800,
                      ),
                    ),
                    subtitle: Text(
                      n['message'] ?? '',
                      style: const TextStyle(fontSize: 12, height: 1.4),
                    ),
                    onTap: () => ParentService.instance.markRead(n['id']),
                  ),
                );
              }).toList(),
            );
          },
        ),
      ],
    );
  }
}

// ----------------------------------------------------------------------
// KVKK / hesap silme
// ----------------------------------------------------------------------

class _LegalSection extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final parentUid = AuthService.instance.currentUser!.uid;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionTitle('Hesap ve veriler'),
        Card(
          child: Column(
            children: [
              ListTile(
                leading: const Icon(Icons.description_outlined, size: 20),
                title: const Text('KVKK aydınlatma metni', style: TextStyle(fontSize: 14)),
                onTap: () => showDialog(
                  context: context,
                  builder: (_) => AlertDialog(
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                    title: const Text('KVKK Aydınlatma'),
                    content: const SingleChildScrollView(
                      child: Text(
                        'Veri sorumlusu: Tayfa.\n\n'
                        'İşlenen veriler: e-posta, doğum tarihi (yaş doğrulama), takma ad, '
                        'avatar, ilgi alanları, mesajlar, güvenlik kayıtları.\n\n'
                        'Amaç: 14-16 yaş gençler için güvenli arkadaşlık hizmeti sunmak ve '
                        'ebeveyn kontrolünü sağlamak.\n\n'
                        'Hukuki sebep: veli/vasi açık rızası (KVKK m.5/1) ve sözleşmenin ifası.\n\n'
                        'Saklama: hesap aktif olduğu sürece. Silme talebinde 30 gün içinde '
                        'tüm veriler kalıcı olarak silinir.\n\n'
                        'Haklarınız (KVKK m.11): bilgi alma, düzeltme, silme, itiraz.\n'
                        'İletişim: kvkk@tayfa.app',
                        style: TextStyle(fontSize: 12.5, height: 1.55),
                      ),
                    ),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Kapat')),
                    ],
                  ),
                ),
              ),
              ListTile(
                leading: const Icon(Icons.delete_forever_outlined, size: 20, color: TayfaColors.danger),
                title: const Text(
                  'Bir çocuğun tüm verilerini sil',
                  style: TextStyle(fontSize: 14, color: TayfaColors.danger),
                ),
                onTap: () => _deleteFlow(context),
              ),
            ],
          ),
        ),
      ],
    );
  }

  void _deleteFlow(BuildContext context) {
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        icon: const Icon(Icons.warning_amber_rounded, color: TayfaColors.danger, size: 40),
        title: const Text('Tüm veriler silinsin mi?'),
        content: const Text(
          'Mesajlar, arkadaşlıklar, profil ve güvenlik kayıtları dahil her şey kalıcı olarak silinir. '
          'Bu işlem geri alınamaz.',
          style: TextStyle(fontSize: 13, height: 1.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Vazgeç'),
          ),
          TextButton(
            onPressed: () async {
              Navigator.pop(dialogContext);
              final children = await ParentService.instance.linkedChildren().first;
              if (children.isEmpty) return;
              try {
                await ParentService.instance.deleteChildAccount(children.first.uid);
                if (context.mounted) {
                  showTayfaSnack(context, 'Tüm veriler silindi.');
                }
              } catch (e) {
                if (context.mounted) {
                  showTayfaSnack(context, 'Silinemedi: $e', error: true);
                }
              }
            },
            child: const Text('Kalıcı olarak sil', style: TextStyle(color: TayfaColors.danger)),
          ),
        ],
      ),
    );
  }
}
