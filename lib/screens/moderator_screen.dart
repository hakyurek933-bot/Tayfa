import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';

import '../constants.dart';
import '../services/auth_service.dart';
import '../widgets/tayfa_ui.dart';

/// Moderatör paneli — şikayet inceleme, askıya alma.
/// Bu hesap yalnızca elle (Firebase Console) `role: 'moderator'` yapılarak açılır.
class ModeratorScreen extends StatelessWidget {
  const ModeratorScreen({super.key});

  Future<void> _act(BuildContext context, String reportId, String action) async {
    try {
      await FirebaseFunctions.instanceFor(region: 'europe-west1')
          .httpsCallable('moderatorAction')
          .call({'reportId': reportId, 'action': action, 'note': ''});
      if (context.mounted) showTayfaSnack(context, 'İşlem uygulandı: $action');
    } catch (e) {
      if (context.mounted) showTayfaSnack(context, 'Hata: $e', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Moderasyon'),
        actions: [
          IconButton(
            icon: const Icon(Icons.logout),
            onPressed: () => AuthService.instance.signOut(),
          ),
        ],
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: FirebaseFirestore.instance
            .collection('reports')
            .where('status', isEqualTo: 'pending')
            .orderBy('createdAt', descending: true)
            .limit(100)
            .snapshots(),
        builder: (context, snap) {
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final docs = snap.data!.docs;
          if (docs.isEmpty) {
            return const EmptyState(
              emoji: '✅',
              title: 'Bekleyen şikayet yok',
              subtitle: 'Otomatik filtre ve kullanıcı bildirimleri burada birikir.',
            );
          }

          return ListView.builder(
            padding: const EdgeInsets.all(14),
            itemCount: docs.length,
            itemBuilder: (context, i) {
              final d = docs[i];
              final r = d.data() as Map<String, dynamic>;
              final isSystem = r['reporterId'] == 'SYSTEM_AUTO_FILTER';

              return Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            isSystem ? Icons.smart_toy_outlined : Icons.person_outline,
                            size: 18,
                            color: isSystem ? TayfaColors.primary : Colors.black54,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              isSystem ? 'Otomatik filtre' : 'Kullanıcı şikayeti',
                              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: TayfaColors.danger.withValues(alpha: .1),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: const Text(
                              'bekliyor',
                              style: TextStyle(fontSize: 10.5, color: TayfaColors.danger, fontWeight: FontWeight.w700),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(r['reason'] ?? '', style: const TextStyle(fontSize: 13.5, height: 1.4)),
                      if ((r['originalText'] ?? '').toString().isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: TayfaColors.cloud,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            '“${r['originalText']}”',
                            style: const TextStyle(fontSize: 12.5, fontStyle: FontStyle.italic),
                          ),
                        ),
                      ],
                      const SizedBox(height: 8),
                      Text(
                        'Kullanıcı: ${r['reportedUserId']}',
                        style: const TextStyle(fontSize: 11, color: Colors.black45),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          TextButton(
                            onPressed: () => _act(context, d.id, 'dismiss'),
                            child: const Text('Reddet'),
                          ),
                          TextButton(
                            onPressed: () => _act(context, d.id, 'warn'),
                            child: const Text('Uyar'),
                          ),
                          TextButton(
                            onPressed: () => _act(context, d.id, 'suspend'),
                            child: const Text(
                              'Askıya al',
                              style: TextStyle(color: TayfaColors.danger),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
