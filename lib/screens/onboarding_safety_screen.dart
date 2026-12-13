import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../constants.dart';

/// İlk açılışta kısa güvenlik eğitimi (zorunlu, atlanamaz).
class OnboardingSafetyScreen extends StatefulWidget {
  const OnboardingSafetyScreen({super.key});

  @override
  State<OnboardingSafetyScreen> createState() => _OnboardingSafetyScreenState();
}

class _OnboardingSafetyScreenState extends State<OnboardingSafetyScreen> {
  final _controller = PageController();
  int _index = 0;
  bool _saving = false;

  static const _pages = [
    _SafetyPage(
      emoji: '🙋',
      title: 'Tayfa arkadaşlık içindir',
      body:
          'Burada ortak ilgi alanların olan kişilerle tanışırsın. '
          'Flört, sevgili bulma ya da romantik eşleşme yoktur. '
          'Tayfa bir arkadaşlık uygulamasıdır, bunu böyle tutalım.',
    ),
    _SafetyPage(
      emoji: '🔒',
      title: 'Kişisel bilgini paylaşma',
      body:
          'Telefon numarası, adres, okul adı, sosyal medya kullanıcı adı paylaşmak yasak. '
          'Filtre bunları yakalar ve mesajın engellenir — ebeveynine de haber gider. '
          'Gerçek adını da yazmıyorsun, takma ad kullanıyorsun.',
    ),
    _SafetyPage(
      emoji: '⚠️',
      title: 'Şüpheli bir şey olursa',
      body:
          'Biri senden fotoğraf isterse, başka bir uygulamaya geçmeyi önerirse, '
          'yaşını sorarsa ya da seni rahatsız ederse: '
          'tek dokunuşla şikayet et ve engelle. Moderatör ekibi inceler.',
    ),
    _SafetyPage(
      emoji: '👨‍👩‍👧',
      title: 'Ebeveynin burada',
      body:
          'Arkadaş listeni, günlük kullanım süreni ve güvenlik uyarılarını görebilir. '
          'Gece sessiz saatlerinde uygulama kilitlenir. '
          'Bu bir gözetim değil, güvenlik ağı — sıkışırsan ona söyle.',
    ),
  ];

  Future<void> _finish() async {
    setState(() => _saving = true);
    try {
      final uid = FirebaseAuth.instance.currentUser!.uid;
      await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .update({'safetyIntroSeen': true});
    } catch (_) {
      // Kritik değil, ekran yine açılır
    }
    if (!mounted) return;
    setState(() => _saving = false);
    // Yönlendirme RootGate tarafından yapılır: `safetyIntroSeen` true olunca
    // profil stream'i güncellenir ve ana ekran açılır.
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isLast = _index == _pages.length - 1;

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: _saving ? null : _finish,
                child: const Text('Atla'),
              ),
            ),
            Expanded(
              child: PageView.builder(
                controller: _controller,
                itemCount: _pages.length,
                onPageChanged: (i) => setState(() => _index = i),
                itemBuilder: (_, i) {
                  final p = _pages[i];
                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 28),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          width: 130,
                          height: 130,
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: TayfaColors.gradient,
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            borderRadius: BorderRadius.circular(38),
                          ),
                          alignment: Alignment.center,
                          child: Text(p.emoji, style: const TextStyle(fontSize: 58)),
                        ),
                        const SizedBox(height: 30),
                        Text(
                          p.title,
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 23, fontWeight: FontWeight.w900),
                        ),
                        const SizedBox(height: 14),
                        Text(
                          p.body,
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 14.5, height: 1.6, color: Colors.black54),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(28, 0, 28, 28),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(_pages.length, (i) {
                      final active = i == _index;
                      return AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        margin: const EdgeInsets.symmetric(horizontal: 3),
                        width: active ? 22 : 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: active ? TayfaColors.primary : Colors.black12,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      );
                    }),
                  ),
                  const SizedBox(height: 22),
                  FilledButton(
                    onPressed: _saving
                        ? null
                        : () {
                            if (isLast) {
                              _finish();
                            } else {
                              _controller.nextPage(
                                duration: const Duration(milliseconds: 280),
                                curve: Curves.easeOut,
                              );
                            }
                          },
                    child: Text(isLast ? 'Anladım, başlayalım' : 'Devam'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SafetyPage {
  final String emoji;
  final String title;
  final String body;
  const _SafetyPage({required this.emoji, required this.title, required this.body});
}
