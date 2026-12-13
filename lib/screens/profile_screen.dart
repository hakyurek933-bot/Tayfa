import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../constants.dart';
import '../models/user_model.dart';
import '../services/auth_service.dart';
import '../services/safety_filter.dart';
import '../services/usage_service.dart';
import '../widgets/tayfa_ui.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser!.uid;

    return StreamBuilder<TayfaUser?>(
      stream: AuthService.instance.watchProfile(uid),
      builder: (context, snap) {
        final user = snap.data;
        if (user == null) return const Center(child: CircularProgressIndicator());

        return StreamBuilder<DocumentSnapshot>(
          stream: FirebaseFirestore.instance.collection('parentControls').doc(uid).snapshots(),
          builder: (context, ctrlSnap) {
            final controls = ctrlSnap.hasData && ctrlSnap.data!.exists
                ? ParentControls.fromDoc(ctrlSnap.data!)
                : null;

            return Column(
              children: [
                const GradientHeader(title: 'Profil', subtitle: 'Takma adın ve ilgi alanların'),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 20, 16, 32),
                    children: [
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(20),
                          child: Column(
                            children: [
                              AvatarCircle(avatarId: user.avatarId, size: 92, showRing: true),
                              const SizedBox(height: 14),
                              Text(
                                user.nickname,
                                style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w900),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '${user.age} yaş • ${user.friendCount} arkadaş',
                                style: const TextStyle(fontSize: 13, color: Colors.black54),
                              ),
                              if (user.bio.isNotEmpty) ...[
                                const SizedBox(height: 12),
                                Text(
                                  user.bio,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(fontSize: 13.5, height: 1.5),
                                ),
                              ],
                              const SizedBox(height: 16),
                              OutlinedButton.icon(
                                onPressed: () => Navigator.of(context).push(
                                  MaterialPageRoute(builder: (_) => const ProfileEditScreen()),
                                ),
                                icon: const Icon(Icons.edit_outlined, size: 18),
                                label: const Text('Profili düzenle'),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SectionTitle('İlgi alanların'),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: user.interests
                            .map((i) => InterestChip(interest: i, highlight: true))
                            .toList(),
                      ),
                      if (controls != null) ...[
                        const SectionTitle('Ebeveyn ayarların'),
                        Card(
                          child: Column(
                            children: [
                              _row(
                                Icons.timer_outlined,
                                'Günlük süre',
                                controls.dailyLimitMinutes == 0
                                    ? 'Sınırsız'
                                    : '${controls.todayMinutes} / ${controls.dailyLimitMinutes} dk',
                              ),
                              _row(Icons.bedtime_outlined, 'Sessiz saatler', controls.quietLabel),
                              _row(
                                Icons.chat_bubble_outline,
                                'Birebir mesaj',
                                controls.allowDirectMessages ? 'Açık' : 'Ebeveyn izni gerekli',
                              ),
                              _row(
                                Icons.person_add_outlined,
                                'Yeni arkadaş istekleri',
                                controls.requireFriendApproval
                                    ? 'Ebeveyn onayı gerekli'
                                    : 'Otomatik',
                              ),
                            ],
                          ),
                        ),
                      ],
                      const SectionTitle('Güvenlik'),
                      Card(
                        child: Column(
                          children: [
                            ListTile(
                              leading: const Icon(Icons.shield_outlined, size: 20),
                              title: const Text('Güvenlik kuralları', style: TextStyle(fontSize: 14)),
                              trailing: const Icon(Icons.chevron_right, size: 18),
                              onTap: () => _showRules(context),
                            ),
                            ListTile(
                              leading: const Icon(Icons.privacy_tip_outlined, size: 20),
                              title: const Text('Gizlilik ve KVKK', style: TextStyle(fontSize: 14)),
                              subtitle: const Text(
                                'Verilerinin işlenmesi ebeveyn onayına bağlıdır.',
                                style: TextStyle(fontSize: 11.5),
                              ),
                              trailing: const Icon(Icons.chevron_right, size: 18),
                              onTap: () => _showPrivacy(context),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),
                      TextButton.icon(
                        onPressed: () async {
                          UsageService.instance.stop();
                          await AuthService.instance.signOut();
                        },
                        icon: const Icon(Icons.logout, size: 18),
                        label: const Text('Çıkış yap'),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Widget _row(IconData icon, String label, String value) {
    return ListTile(
      dense: true,
      leading: Icon(icon, size: 20, color: Colors.black54),
      title: Text(label, style: const TextStyle(fontSize: 13.5)),
      trailing: Text(
        value,
        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: TayfaColors.primary),
      ),
    );
  }

  void _showRules(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => const _RulesSheet(),
    );
  }

  void _showPrivacy(BuildContext context) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Gizlilik ve KVKK'),
        content: const SingleChildScrollView(
          child: Text(
            'Tayfa 14-16 yaş arası kullanıcılar için tasarlanmıştır.\n\n'
            '• Hesabın ebeveynin onayı olmadan aktif olmaz.\n'
            '• Fotoğraf, konum, dosya ve link paylaşımı yoktur.\n'
            '• Mesajlar otomatik filtreden geçer; ebeveynin uyarıları görür.\n'
            '• Ebeveynin her zaman tüm verilerin silinmesini talep edebilir (KVKK m.7).\n'
            '• 17 yaşına girdiğinde hesabın otomatik arşivlenir.\n\n'
            'Veriler AB bölgesinde (europe-west1) saklanır.',
            style: TextStyle(fontSize: 13, height: 1.55),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Kapat')),
        ],
      ),
    );
  }
}

class _RulesSheet extends StatelessWidget {
  const _RulesSheet();

  static const _rules = [
    ('🙋', 'Tayfa arkadaşlık içindir', 'Flört, sevgili bulma, romantik eşleşme yoktur.'),
    ('🔒', 'Kişisel bilgi yasak', 'Telefon, adres, okul, sosyal medya adı paylaşmak yasaktır.'),
    ('📵', 'Medya ve link yok', 'Fotoğraf, video, dosya ve bağlantı gönderilemez.'),
    ('📍', 'Konum ve buluşma yok', 'Konum paylaşımı ve gerçek hayatta buluşma yasaktır.'),
    ('⚠️', 'Şikayet et, engelle', 'Rahatsız olduğunda tek dokunuşla bildir.'),
    ('👨‍👩‍👧', 'Ebeveynin görür', 'Ebeveynin arkadaş listeni ve uyarıları görebilir.'),
  ];

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.75,
      builder: (_, controller) => ListView(
        controller: controller,
        padding: const EdgeInsets.all(20),
        children: [
          const Text('Tayfa kuralları', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900)),
          const SizedBox(height: 16),
          ..._rules.map((r) => Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(r.$1, style: const TextStyle(fontSize: 22)),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(r.$2, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                          const SizedBox(height: 2),
                          Text(r.$3, style: const TextStyle(fontSize: 12.5, color: Colors.black54)),
                        ],
                      ),
                    ),
                  ],
                ),
              )),
        ],
      ),
    );
  }
}

class ProfileEditScreen extends StatefulWidget {
  const ProfileEditScreen({super.key});

  @override
  State<ProfileEditScreen> createState() => _ProfileEditScreenState();
}

class _ProfileEditScreenState extends State<ProfileEditScreen> {
  final _nickname = TextEditingController();
  final _bio = TextEditingController();
  String _avatarId = 'avatar_1';
  final Set<String> _interests = {};
  bool _loaded = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final user = await AuthService.instance.loadProfile();
    if (user == null || !mounted) return;
    setState(() {
      _nickname.text = user.nickname;
      _bio.text = user.bio;
      _avatarId = user.avatarId;
      _interests.addAll(user.interests);
      _loaded = true;
    });
  }

  Future<void> _save() async {
    final nickErr = SafetyFilter.checkNickname(_nickname.text);
    if (nickErr != null) {
      showTayfaSnack(context, nickErr, error: true);
      return;
    }
    final bioText = _bio.text.trim();
    if (bioText.isNotEmpty) {
      final bioErr = SafetyFilter.checkBio(bioText);
      if (bioErr != null) {
        showTayfaSnack(context, bioErr, error: true);
        return;
      }
    }

    setState(() => _saving = true);
    try {
      final uid = FirebaseAuth.instance.currentUser!.uid;
      await FirebaseFirestore.instance.collection('users').doc(uid).update({
        'nickname': _nickname.text.trim(),
        'bio': bioText,
        'avatarId': _avatarId,
        'interests': _interests.toList(),
      });
      if (mounted) {
        showTayfaSnack(context, 'Profil güncellendi.');
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) showTayfaSnack(context, 'Kaydedilemedi: $e', error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  void dispose() {
    _nickname.dispose();
    _bio.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_loaded) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Profili düzenle'),
        actions: [
          TextButton(
            onPressed: _saving ? null : _save,
            child: Text(_saving ? '…' : 'Kaydet'),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Text('Avatar', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 10),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: TayfaAvatars.ids.map((id) {
              final on = id == _avatarId;
              return GestureDetector(
                onTap: () => setState(() => _avatarId = id),
                child: Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: on ? TayfaColors.primary : Colors.white,
                    shape: BoxShape.circle,
                    border: Border.all(color: on ? TayfaColors.primary : Colors.black12, width: 2),
                  ),
                  alignment: Alignment.center,
                  child: Text(TayfaAvatars.emoji(id), style: const TextStyle(fontSize: 24)),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 22),
          TextField(
            controller: _nickname,
            maxLength: 20,
            decoration: const InputDecoration(
              labelText: 'Takma ad',
              helperText: 'Gerçek ismini yazma. 3-20 karakter.',
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _bio,
            maxLength: 160,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'Kısa bio',
              helperText: 'Kişisel bilgi, okul adı, sosyal medya yazma.',
            ),
          ),
          const SizedBox(height: 14),
          const Text('İlgi alanları', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          const Text(
            'En fazla 8 seç. Eşleştirme buna göre yapılır.',
            style: TextStyle(fontSize: 12, color: Colors.black45),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: TayfaInterests.keys.map((k) {
              final on = _interests.contains(k);
              return InterestChip(
                interest: k,
                selected: on,
                onTap: () => setState(() {
                  if (on) {
                    _interests.remove(k);
                  } else if (_interests.length < 8) {
                    _interests.add(k);
                  }
                }),
              );
            }).toList(),
          ),
          const SizedBox(height: 24),
          const SafetyCard(
            icon: Icons.link_off,
            color: TayfaColors.sun,
            text: 'Bio ve takma ad otomatik filtreden geçer. Link, telefon, okul adı '
                've küfür reddedilir. Uygunsuz profil moderatöre bildirilir.',
          ),
        ],
      ),
    );
  }
}
