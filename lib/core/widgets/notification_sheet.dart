import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../theme/app_typography.dart';
import '../responsive/responsive_layout.dart';
import '../../data/models.dart';
import '../../data/repositories/notification_repository.dart';
import '../../core/services/session_service.dart';
import '../../core/providers/navigation_providers.dart';


/// Full notification feed sheet — shows up to 50 recent notifications
/// grouped into "Aujourd'hui" and "Plus tôt" sections.
/// Opens via [NotificationSheet.show(context)].
class NotificationSheet extends ConsumerStatefulWidget {
  const NotificationSheet._();

  static Future<void> show(BuildContext context) {
    // We need access to Riverpod inside the bottom sheet, so we grab
    // the container from the calling context and pass it in.
    final container = ProviderScope.containerOf(context);
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      constraints: const BoxConstraints(maxWidth: AppBreakpoints.sheetMaxWidth),
      backgroundColor: Colors.transparent,
      builder: (_) => UncontrolledProviderScope(
        container: container,
        child: const NotificationSheet._(),
      ),
    );
  }

  @override
  ConsumerState<NotificationSheet> createState() => _NotificationSheetState();
}

class _NotificationSheetState extends ConsumerState<NotificationSheet> {
  @override
  void dispose() {
    // Mark all read when the sheet is closed/dismissed
    ref.read(notificationRepositoryProvider)?.markAllRead();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final notificationsAsync = ref.watch(notificationsStreamProvider);

    return DraggableScrollableSheet(
      initialChildSize: 0.65,
      minChildSize: 0.4,
      maxChildSize: 0.92,
      expand: false,
      builder: (ctx, scrollController) => Container(
        decoration: const BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.only(
            topLeft: Radius.circular(20),
            topRight: Radius.circular(20),
          ),
        ),
        child: Column(
          children: [
            // Drag handle
            Container(
              margin: const EdgeInsets.only(top: 10, bottom: 4),
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.border,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            // Header
            Padding(
              padding: const EdgeInsets.fromLTRB(
                  AppSpacing.xl, AppSpacing.sm, AppSpacing.xl, AppSpacing.sm),
              child: Row(
                children: [
                  const Icon(LucideIcons.bell,
                      size: 20, color: AppColors.primary),
                  const SizedBox(width: 8),
                  Text(
                    'Notifications',
                    style: AppTypography.heading18
                        .copyWith(color: AppColors.textPrimary),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            // List
            Expanded(
              child: notificationsAsync.when(
                loading: () =>
                    const Center(child: CircularProgressIndicator()),
                error: (err, _) => Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      'Erreur : $err',
                      style: AppTypography.body13
                          .copyWith(color: AppColors.textSecondary),
                    ),
                  ),
                ),
                data: (notifications) {
                  if (notifications.isEmpty) {
                    return Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(LucideIcons.bellOff,
                              size: 40, color: AppColors.textMuted),
                          const SizedBox(height: 12),
                          Text(
                            'Aucune notification',
                            style: AppTypography.body14
                                .copyWith(color: AppColors.textMuted),
                          ),
                        ],
                      ),
                    );
                  }

                  final now = DateTime.now();
                  final today = notifications
                      .where((n) =>
                          n.createdAt.year == now.year &&
                          n.createdAt.month == now.month &&
                          n.createdAt.day == now.day)
                      .toList();
                  final earlier = notifications
                      .where((n) => !(n.createdAt.year == now.year &&
                          n.createdAt.month == now.month &&
                          n.createdAt.day == now.day))
                      .toList();

                  return ListView(
                    controller: scrollController,
                    padding: const EdgeInsets.only(bottom: 24),
                    children: [
                      if (today.isNotEmpty) ...[
                        const _SectionHeader(label: "Aujourd'hui"),
                        ...today.map((n) => AppNotificationTile(n: n)),
                      ],
                      if (earlier.isNotEmpty) ...[
                        const _SectionHeader(label: 'Plus tôt'),
                        ...earlier.map((n) => AppNotificationTile(n: n)),
                      ],
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Section header ────────────────────────────────────────────────────────────

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
          AppSpacing.xl, AppSpacing.lg, AppSpacing.xl, AppSpacing.xs),
      child: Text(
        label,
        style: AppTypography.labelSmall.copyWith(
          color: AppColors.textSecondary,
          letterSpacing: 0.5,
        ),
      ),
    );
  }
}

// ── Single notification tile ──────────────────────────────────────────────────

class AppNotificationTile extends ConsumerWidget {
  const AppNotificationTile({super.key, required this.n});
  final AppNotification n;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Container(
      color: n.read ? null : AppColors.primarySubtle,
      child: Column(
        children: [
          ListTile(
            onTap: () {
              if (!n.read) {
                ref.read(notificationRepositoryProvider)?.markRead(n.id);
              }
              Navigator.of(context).pop();

              final session = ref.read(sessionProvider);
              final isBoss = session?.role == 'boss';

              if (isBoss) {
                final bossNav = ref.read(bossNavProvider.notifier);
                switch (n.type) {
                  case 'new_vehicles':
                    bossNav.selectTab(1); // Navires
                    break;
                  case 'urgent_flag':
                    bossNav.selectTab(0); // Dashboard
                    break;
                  case 'reserve_matched':
                    bossNav.selectTab(0); // Dashboard
                    break;
                  case 'vehicle_done':
                    bossNav.selectTab(0); // Dashboard
                    break;
                  case 'inspection_submitted':
                    bossNav.selectTab(5); // Rapports
                    break;
                  case 'member_joined':
                    bossNav.selectTab(4); // Équipe
                    break;
                  default:
                    bossNav.selectTab(0);
                }
              } else {
                final employeeNav = ref.read(employeeNavProvider.notifier);
                final vin = n.data['vin'] as String?;
                final vesselId = n.data['vessel_id'] as String?;
                switch (n.type) {
                  case 'new_vehicles':
                    employeeNav.selectTab(1, vesselFilterId: vesselId); // Search tab, filtering by vessel
                    break;
                  case 'urgent_flag':
                    employeeNav.selectTab(1, searchQuery: vin); // Search tab, filtering by VIN
                    break;
                  case 'reserve_matched':
                    employeeNav.selectTab(4); // Ma Réserve tab
                    break;
                  case 'vehicle_done':
                    employeeNav.selectTab(1, searchQuery: vin); // Search tab, filtering by VIN
                    break;
                  case 'inspection_submitted':
                    employeeNav.selectTab(5); // Historique tab
                    break;
                  case 'member_joined':
                    employeeNav.selectTab(0); // Accueil
                    break;
                  default:
                    employeeNav.selectTab(0);
                }
              }
            },
            contentPadding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.xl, vertical: 4),
            leading: _typeIcon(n.type),
            title: Text(
              n.title,
              style: AppTypography.body14.copyWith(
                color: AppColors.textPrimary,
                fontWeight: n.read ? FontWeight.normal : FontWeight.w600,
              ),
            ),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  n.body,
                  style: AppTypography.body12
                      .copyWith(color: AppColors.textSecondary),
                ),
                const SizedBox(height: 2),
                Text(
                  _timeAgo(n.createdAt),
                  style: AppTypography.caption
                      .copyWith(color: AppColors.textMuted),
                ),
              ],
            ),
          ),
          const Divider(height: 1, indent: AppSpacing.xl),
        ],
      ),
    );
  }

  Widget _typeIcon(String type) {
    IconData icon;
    Color color;
    switch (type) {
      case 'new_vehicles':
        icon = LucideIcons.ship;
        color = AppColors.primary;
        break;
      case 'urgent_flag':
        icon = LucideIcons.flame;
        color = AppColors.error;
        break;
      case 'reserve_matched':
        icon = LucideIcons.checkCheck;
        color = AppColors.success;
        break;
      case 'vehicle_done':
        icon = LucideIcons.checkCircle;
        color = AppColors.success;
        break;
      case 'inspection_submitted':
        icon = LucideIcons.clipboardCheck;
        color = AppColors.primary;
        break;
      case 'member_joined':
        icon = LucideIcons.userPlus;
        color = AppColors.primary;
        break;
      default:
        icon = LucideIcons.bell;
        color = AppColors.textSecondary;
    }

    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        shape: BoxShape.circle,
      ),
      child: Icon(icon, size: 18, color: color),
    );
  }

  String _timeAgo(DateTime dt) {
    final diff = DateTime.now().difference(dt);
    if (diff.inSeconds < 60) return "À l'instant";
    if (diff.inMinutes < 60) return 'Il y a ${diff.inMinutes} min';
    if (diff.inHours < 24) return 'Il y a ${diff.inHours} h';
    if (diff.inDays == 1) return 'Hier';
    if (diff.inDays < 7) return 'Il y a ${diff.inDays} jours';
    return '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}/${dt.year}';
  }
}
