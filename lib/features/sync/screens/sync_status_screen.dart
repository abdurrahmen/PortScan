import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/providers/sync_status_provider.dart';
import '../../../core/services/upload_queue_worker.dart';
import '../../../core/responsive/responsive_layout.dart';

class SyncStatusScreen extends ConsumerWidget {
  const SyncStatusScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final statusAsync = ref.watch(syncStatusProvider);
    final failedItemsAsync = ref.watch(failedUploadItemsProvider);
    final uploadingItemsAsync = ref.watch(uploadingItemsProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Statut de synchronisation')),
      body: ResponsiveContent(
        maxWidth: 800,
        padding: EdgeInsets.zero,
        child: statusAsync.when(
        data: (status) => ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _StatusRow(label: 'En attente', count: status.pending, color: const Color(0xFFF59E0B)),
            _StatusRow(label: 'En cours d\'envoi', count: status.uploading, color: const Color(0xFF2563EB)),
            _StatusRow(label: 'Terminés aujourd\'hui', count: status.doneToday, color: const Color(0xFF16A34A)),
            _StatusRow(label: 'Échecs', count: status.failed, color: const Color(0xFFDC2626)),

            // Show uploading items with detail (stuck items section)
            if (status.uploading > 0) ...[
              const SizedBox(height: 16),
              const Text('En cours d\'envoi', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
              const SizedBox(height: 8),
              uploadingItemsAsync.when(
                data: (items) => Column(
                  children: items.map((item) => ListTile(
                    title: Text('Véhicule ${item.reserveEntryId.substring(0, item.reserveEntryId.length > 8 ? 8 : item.reserveEntryId.length)}'),
                    subtitle: Text(
                      'Photo ${item.photoIndex} — envoi en cours${item.lastAttemptAt != null ? " (depuis ${_timeSince(item.lastAttemptAt!)})" : ""}',
                      style: const TextStyle(fontSize: 12),
                    ),
                    leading: const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  )).toList(),
                ),
                loading: () => const CircularProgressIndicator(),
                error: (err, _) => Text('Erreur: $err'),
              ),
            ],

            // Failed items section with real error messages
            if (status.failed > 0) ...[
              const SizedBox(height: 16),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFDC2626),
                  foregroundColor: Colors.white,
                ),
                onPressed: () => ref.read(uploadQueueWorkerProvider).retryFailed(),
                child: const Text('Tout réessayer'),
              ),
              const SizedBox(height: 12),
              failedItemsAsync.when(
                data: (items) => Column(
                  children: items.map((item) => ListTile(
                    title: Text('Véhicule ${item.reserveEntryId.substring(0, item.reserveEntryId.length > 8 ? 8 : item.reserveEntryId.length)}'),
                    subtitle: Text(
                      'Photo ${item.photoIndex} — ${item.errorMessage ?? "échec (raison inconnue)"}',
                      style: const TextStyle(fontSize: 12),
                    ),
                    trailing: IconButton(
                      icon: const Icon(Icons.refresh, color: Color(0xFF2563EB)),
                      onPressed: () => ref.read(uploadQueueWorkerProvider).retrySingle(item.id),
                    ),
                  )).toList(),
                ),
                loading: () => const CircularProgressIndicator(),
                error: (err, _) => Text('Erreur details : $err'),
              ),
            ],
          ],
        ),
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Center(child: Text('Erreur de chargement du statut: $err')),
      ),
    ),
  );
}

  static String _timeSince(DateTime dt) {
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 1) return '< 1 min';
    if (diff.inMinutes < 60) return '${diff.inMinutes} min';
    return '${diff.inHours}h ${diff.inMinutes % 60}min';
  }
}

class _StatusRow extends StatelessWidget {
  final String label;
  final int count;
  final Color color;
  const _StatusRow({required this.label, required this.count, required this.color});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(fontSize: 15)),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(12)),
            child: Text('$count', style: TextStyle(color: color, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }
}
