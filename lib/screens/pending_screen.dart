import 'package:flutter/material.dart';

import '../constants.dart';
import '../services/auth_service.dart';
import '../widgets/tayfa_ui.dart';

/// Ebeveyn onayı gelmeden gösterilir. Bu ekranda hesap hiçbir veriye erişemez.
class PendingScreen extends StatefulWidget {
  const PendingScreen({super.key});

  @override
  State<PendingScreen> createState() => _PendingScreenState();
}

class _PendingScreenState extends State<PendingScreen> {
  bool _sending = false;

  Future<void> _resend() async {
    setState(() => _sending = true);
    try {
      final r = await AuthService.instance.resendParentApproval();
      if (!mounted) return;
      showTayfaSnack(
        context,
        r.emailSent ? 'Onay e-postası tekrar gönderildi.' : 'E-posta gönderilemedi, kodu ilet: ${r.code}',
      );
    } catch (e) {
      if (mounted) showTayfaSnack(context, 'Gönderilemedi: $e', error: true);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 110,
                height: 110,
                decoration: BoxDecoration(
                  color: TayfaColors.primary.withValues(alpha: .1),
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: const Text('⏳', style: TextStyle(fontSize: 48)),
              ),
              const SizedBox(height: 24),
              const Text(
                'Ebeveyn onayı bekleniyor',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              const Text(
                'Güvenliğin için hesabın ebeveynin onaylayana kadar pasif. '
                'Ebeveynin e-postasındaki bağlantıya dokunmalı veya uygulamada '
                'ebeveyn hesabı açıp onay kodunu girmeli.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13.5, height: 1.5, color: Colors.black54),
              ),
              const SizedBox(height: 22),
              const SafetyCard(
                icon: Icons.lock_outline,
                text: 'Onay gelene kadar profil oluşturulmaz, kimse seni göremez, mesaj gönderemezsin.',
              ),
              const SizedBox(height: 26),
              FilledButton.icon(
                onPressed: _sending ? null : _resend,
                icon: const Icon(Icons.mail_outline, size: 20),
                label: Text(_sending ? 'Gönderiliyor…' : 'Onay e-postasını tekrar gönder'),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: () => AuthService.instance.signOut(),
                child: const Text('Çıkış yap'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
