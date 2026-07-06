import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../theme/app_typography.dart';
import '../../data/repositories/notification_repository.dart';
import 'notification_sheet.dart';

/// Top app bar – white, bottom border, Plus Jakarta Sans title (spec §8).
/// Automatically shows a notification bell icon with an unread badge.
class PSAppBar extends ConsumerWidget implements PreferredSizeWidget {
  const PSAppBar({
    super.key,
    required this.title,
    this.showBack = false,
    this.actions,
    this.onBack,
    this.onBackOverride,
    this.showBell = true,
  });

  final String title;
  final bool showBack;
  final List<Widget>? actions;
  final VoidCallback? onBack;
  final VoidCallback? onBackOverride;
  /// Whether to show the notification bell. Default true.
  final bool showBell;

  @override
  Size get preferredSize => const Size.fromHeight(AppSpacing.appBarHeight);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unreadCount = ref.watch(unreadNotificationCountProvider).valueOrNull ?? 0;

    // Build bell button with optional badge
    Widget bellButton = IconButton(
      icon: const Icon(LucideIcons.bell, size: 22),
      color: AppColors.textSecondary,
      onPressed: () => NotificationSheet.show(context),
    );

    if (unreadCount > 0) {
      bellButton = Stack(
        clipBehavior: Clip.none,
        children: [
          bellButton,
          Positioned(
            top: 4,
            right: 4,
            child: _BadgeCircle(count: unreadCount),
          ),
        ],
      );
    }

    // Merge bell into actions list
    final effectiveActions = [
      if (showBell) bellButton,
      ...?actions,
    ];

    return AppBar(
      backgroundColor: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      leading: showBack
          ? IconButton(
              icon: const Icon(Icons.arrow_back_ios_new, size: 20),
              onPressed: onBackOverride ?? onBack ?? () => Navigator.of(context).pop(),
            )
          : null,
      automaticallyImplyLeading: false,
      title: Text(
        title,
        style: AppTypography.heading18.copyWith(color: AppColors.textPrimary),
      ),
      actions: effectiveActions,
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(1),
        child: Container(
          height: 1,
          color: AppColors.border,
        ),
      ),
    );
  }
}

// ── Badge circle ──────────────────────────────────────────────────────────────

class _BadgeCircle extends StatelessWidget {
  const _BadgeCircle({required this.count});
  final int count;

  @override
  Widget build(BuildContext context) {
    final label = count > 99 ? '99+' : count.toString();
    return Container(
      constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
      padding: const EdgeInsets.symmetric(horizontal: 3),
      decoration: const BoxDecoration(
        color: AppColors.error,
        shape: BoxShape.circle,
      ),
      child: Center(
        child: Text(
          label,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 9,
            fontWeight: FontWeight.bold,
            height: 1.1,
          ),
        ),
      ),
    );
  }
}
