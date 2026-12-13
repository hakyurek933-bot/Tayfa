import 'package:flutter/material.dart';

import '../constants.dart';
import '../services/auth_service.dart';
import '../widgets/tayfa_ui.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  bool _isParent = false;
  bool _isRegister = false;
  bool _busy = false;

  final _email = TextEditingController();
  final _password = TextEditingController();
  final _nickname = TextEditingController();
  final _parentEmail = TextEditingController();

  DateTime? _birthDate;
  final Set<String> _interests = {};
  String _avatarId = 'avatar_1';

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _nickname.dispose();
    _parentEmail.dispose();
    super.dispose();
  }

  // ------------------------------------------------------------------
  // yaş seçici
  // ------------------------------------------------------------------
  Future<void> _pickBirthDate() async {
    final now = DateTime.now();
    final initial = DateTime(now.year - 15, now.month, now.day);
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(now.year - 25),
      lastDate: now,
      helpText: 'Doğum tarihini seç',
    );
    if (picked != null) {
      setState(() => _birthDate = picked);
    }
  }

  // ------------------------------------------------------------------
  // genç kayıt
  // ------------------------------------------------------------------
  Future<void> _registerTeen() async {
    if (_birthDate == null) {
      showTayfaSnack(context, 'Doğum tarihini seçmelisin.', error: true);
      return;
    }
    try {
      AuthService.assertAllowedAge(_birthDate!);
    } on AgeGateException catch (e) {
      showAgeGateDialog(context, e.message);
      return;
    }

    if (_interests.isEmpty) {
      showTayfaSnack(context, 'En az bir ilgi alanı seç.', error: true);
      return;
    }
    if (_parentEmail.text.trim().isEmpty || !_parentEmail.text.contains('@')) {
      showTayfaSnack(context, 'Geçerli bir ebeveyn e-postası gir.', error: true);
      return;
    }
    if (_password.text.length < 8) {
      showTayfaSnack(context, 'Şifre en az 8 karakter olmalı.', error: true);
      return;
    }

    setState(() => _busy = true);
    try {
      final result = await AuthService.instance.registerTeen(
        email: _email.text,
        password: _password.text,
        birthDate: _birthDate!,
        nickname: _nickname.text,
        parentEmail: _parentEmail.text,
        interests: _interests.toList(),
        avatarId: _avatarId,
      );
      if (!mounted) return;
      await showConsentCodeDialog(context, result);
    } on AgeGateException catch (e) {
      if (mounted) showAgeGateDialog(context, e.message);
    } catch (e) {
      if (mounted) showTayfaSnack(context, _friendly(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // ------------------------------------------------------------------
  // ebeveyn kayıt
  // ------------------------------------------------------------------
  Future<void> _registerParent() async {
    if (_password.text.length < 8) {
      showTayfaSnack(context, 'Şifre en az 8 karakter olmalı.', error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      await AuthService.instance.registerParent(
        email: _email.text,
        password: _password.text,
      );
    } catch (e) {
      if (mounted) showTayfaSnack(context, _friendly(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _signIn() async {
    setState(() => _busy = true);
    try {
      await AuthService.instance.signIn(_email.text, _password.text);
    } catch (e) {
      if (mounted) showTayfaSnack(context, _friendly(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _friendly(Object e) {
    final s = e.toString();
    if (s.contains('email-already-in-use')) return 'Bu e-posta zaten kayıtlı.';
    if (s.contains('invalid-email')) return 'E-posta geçersiz.';
    if (s.contains('weak-password')) return 'Şifre çok zayıf.';
    if (s.contains('wrong-password') || s.contains('invalid-credential')) {
      return 'E-posta veya şifre hatalı.';
    }
    if (s.contains('user-not-found')) return 'Böyle bir hesap yok.';
    if (s.contains('network')) return 'Bağlantı sorunu. Tekrar dene.';
    if (s.contains('user-disabled')) return 'Bu hesap devre dışı.';
    return s.replaceFirst('Exception: ', '');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(22, 28, 22, 32),
          children: [
            const SizedBox(height: 8),
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                gradient: const LinearGradient(colors: TayfaColors.gradient),
                borderRadius: BorderRadius.circular(22),
              ),
              alignment: Alignment.center,
              child: const Text('👋', style: TextStyle(fontSize: 34)),
            ),
            const SizedBox(height: 18),
            const Text(
              'Tayfa',
              style: TextStyle(fontSize: 34, fontWeight: FontWeight.w900, letterSpacing: -1.2),
            ),
            const SizedBox(height: 6),
            const Text(
              'Ortak ilgi alanlarına göre arkadaşlık.\n14-16 yaş • ebeveyn kontrollü • flört yok.',
              style: TextStyle(fontSize: 13.5, color: Colors.black54, height: 1.4),
            ),
            const SizedBox(height: 22),

            // rol seçimi
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                children: [
                  _roleTab('Genç', !_isParent, () => setState(() => _isParent = false)),
                  _roleTab('Ebeveyn', _isParent, () => setState(() => _isParent = true)),
                ],
              ),
            ),
            const SizedBox(height: 18),

            if (!_isRegister) ...[
              _field(_email, 'E-posta', keyboard: TextInputType.emailAddress),
              const SizedBox(height: 12),
              _field(_password, 'Şifre', obscure: true),
              const SizedBox(height: 18),
              FilledButton(
                onPressed: _busy ? null : _signIn,
                child: _busy ? const _Loader() : const Text('Giriş yap'),
              ),
              TextButton(
                onPressed: () => setState(() => _isRegister = true),
                child: Text(_isParent ? 'Ebeveyn hesabı oluştur' : 'Hesabın yok mu? Kayıt ol'),
              ),
            ] else ...[
              _field(_email, 'E-posta', keyboard: TextInputType.emailAddress),
              const SizedBox(height: 12),
              _field(_password, 'Şifre (en az 8 karakter)', obscure: true),
              if (!_isParent) ...[
                const SizedBox(height: 12),
                _birthDateTile(),
                const SizedBox(height: 12),
                _field(_nickname, 'Takma ad (gerçek isim yazma)'),
                const SizedBox(height: 12),
                _field(
                  _parentEmail,
                  'Ebeveyn e-postası (onay için zorunlu)',
                  keyboard: TextInputType.emailAddress,
                ),
                const SizedBox(height: 18),
                const Text('Avatar seç', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                const SizedBox(height: 10),
                _avatarPicker(),
                const SizedBox(height: 18),
                const Text('İlgi alanların', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                const SizedBox(height: 4),
                const Text(
                  'Eşleştirme ve odalar buna göre çalışır.',
                  style: TextStyle(fontSize: 12, color: Colors.black45),
                ),
                const SizedBox(height: 10),
                _interestPicker(),
                const SizedBox(height: 20),
                const SafetyCard(
                  text: 'Fotoğraf yüklenemez, konum paylaşılamaz, flört yoktur. '
                      'Tüm mesajlar filtreden geçer ve ebeveynin görebilir.',
                ),
              ],
              const SizedBox(height: 18),
              FilledButton(
                onPressed: _busy ? null : (_isParent ? _registerParent : _registerTeen),
                child: _busy
                    ? const _Loader()
                    : Text(_isParent ? 'Ebeveyn hesabı oluştur' : 'Kayıt ol'),
              ),
              TextButton(
                onPressed: () => setState(() => _isRegister = false),
                child: const Text('Zaten hesabım var'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _roleTab(String label, bool active, VoidCallback onTap) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            color: active ? TayfaColors.primary : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              fontWeight: FontWeight.w800,
              color: active ? Colors.white : Colors.black54,
            ),
          ),
        ),
      ),
    );
  }

  Widget _field(TextEditingController c, String label,
      {bool obscure = false, TextInputType? keyboard}) {
    return TextField(
      controller: c,
      obscureText: obscure,
      keyboardType: keyboard,
      decoration: InputDecoration(labelText: label),
    );
  }

  Widget _birthDateTile() {
    return InkWell(
      onTap: _pickBirthDate,
      borderRadius: BorderRadius.circular(16),
      child: InputDecorator(
        decoration: const InputDecoration(labelText: 'Doğum tarihi'),
        child: Row(
          children: [
            const Icon(Icons.cake_outlined, size: 20, color: Colors.black45),
            const SizedBox(width: 10),
            Text(
              _birthDate == null
                  ? 'Seç'
                  : '${_birthDate!.day}.${_birthDate!.month}.${_birthDate!.year}'
                      '  (${AuthService.calculateAge(_birthDate!)} yaş)',
              style: TextStyle(
                color: _birthDate == null ? Colors.black38 : TayfaColors.ink,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _avatarPicker() {
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: TayfaAvatars.ids.map((id) {
        final selected = id == _avatarId;
        return GestureDetector(
          onTap: () => setState(() => _avatarId = id),
          child: Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: selected ? TayfaColors.primary : Colors.white,
              shape: BoxShape.circle,
              border: Border.all(
                color: selected ? TayfaColors.primary : Colors.black12,
                width: 2,
              ),
            ),
            alignment: Alignment.center,
            child: Text(TayfaAvatars.emoji(id), style: const TextStyle(fontSize: 22)),
          ),
        );
      }).toList(),
    );
  }

  Widget _interestPicker() {
    return Wrap(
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
    );
  }
}

class _Loader extends StatelessWidget {
  const _Loader();
  @override
  Widget build(BuildContext context) => const SizedBox(
        width: 22,
        height: 22,
        child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white),
      );
}

// ----------------------------------------------------------------------
// Diyaloglar
// ----------------------------------------------------------------------

void showAgeGateDialog(BuildContext context, String message) {
  showDialog(
    context: context,
    builder: (_) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      icon: const Icon(Icons.event_busy, color: TayfaColors.danger, size: 40),
      title: const Text('Yaş uygun değil'),
      content: Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Anladım')),
      ],
    ),
  );
}

Future<void> showConsentCodeDialog(BuildContext context, ConsentResult result) {
  return showDialog(
    context: context,
    barrierDismissible: false,
    builder: (_) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      icon: const Icon(Icons.family_restroom, color: TayfaColors.primary, size: 40),
      title: const Text('Ebeveyn onayı gerekiyor'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            result.emailSent
                ? '${result.parentEmail} adresine onay bağlantısı gönderdik.'
                : '${result.parentEmail} adresine e-posta gönderilemedi. Kodu ebeveynine ilet.',
            style: const TextStyle(fontSize: 13.5, height: 1.45),
          ),
          if (result.code.isNotEmpty) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
              decoration: BoxDecoration(
                color: TayfaColors.cloud,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text(
                result.code,
                style: const TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 6,
                  color: TayfaColors.primary,
                ),
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'Ebeveynin Tayfa uygulamasında ebeveyn hesabı açıp bu kodu girmeli. '
              'Onay gelene kadar hesabın pasif kalır.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: Colors.black54, height: 1.4),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Tamam'),
        ),
      ],
    ),
  );
}
