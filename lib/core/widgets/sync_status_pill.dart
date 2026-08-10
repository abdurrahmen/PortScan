import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/sync_status_provider.dart';
import '../../features/sync/screens/sync_status_screen.dart';

class SyncStatusPill extends ConsumerWidget {
  const SyncStatusPill({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final statusAsync = ref.watch(syncStatusProvider);

    return statusAsync.when(
      data: (status) {
        if (status.pending == 0 && status.uploading == 0 && status.failed == 0) {
          return const SizedBox.shrink(); // nothing to show when fully synced
        }

        final Color bg;
        final Color fg;
        final Widget icon;
        final String label;

        if (status.failed > 0) {
          bg = const Color(0xFFFEF2F2);
          fg = const Color(0xFFDC2626);
          icon = const Icon(Icons.error_outline, size: 14, color: Color(0xFFDC2626));
          label = '${status.failed} échec(s)';
        } else if (status.uploading > 0) {
          bg = const Color(0xFFEFF6FF);
          fg = const Color(0xFF2563EB);
          icon = const SizedBox(
            width: 12,
            height: 12,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF2563EB)),
            ),
          );
          label = 'Envoi en cours (${status.uploading})';
        } else {
          bg = const Color(0xFFFFFBEB);
          fg = const Color(0xFFF59E0B);
          icon = const Icon(Icons.cloud_upload_outlined, size: 14, color: Color(0xFFF59E0B));
          label = '${status.pending} en attente';
        }

        return GestureDetector(
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const SyncStatusScreen()),
          ),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                icon,
                const SizedBox(width: 6),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    color: fg,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        );
      },
      loading: () => const SizedBox.shrink(),
      error: (_, __) => const SizedBox.shrink(),
    );
  }
}
