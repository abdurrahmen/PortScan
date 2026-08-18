import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../theme/app_colors.dart';
import '../theme/app_typography.dart';
import 'ps_vin_chip.dart';

/// Standard row for displaying a vehicle in any list across the app
/// (Vessel Detail, Search, Reports, Reserve, History). Tapping anywhere
/// on the row triggers [onTap].
///
/// Exactly ONE status icon is shown in the trailing badge, chosen by priority:
/// urgent+pending > found > done > captured > pending
class VehicleListRow extends StatelessWidget {
  final String vin;
  final String? model;

  /// One of: 'pending', 'found', 'done', 'captured'
  final String status;
  final bool urgent;
  final String? memberName;
  final String? transitaireName;
  final String query;
  final int? photoCount;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  const VehicleListRow({
    super.key,
    required this.vin,
    required this.status,
    required this.onTap,
    this.model,
    this.urgent = false,
    this.memberName,
    this.transitaireName,
    this.query = '',
    this.photoCount,
    this.onLongPress,
  });


  /// Single icon chosen by priority — never two icons side by side.
  ({IconData icon, Color color, Color bg}) get _statusVisual {
    if (urgent && status == 'pending') {
      return (
        icon: LucideIcons.alertTriangle,
        color: AppColors.error,
        bg: AppColors.errorBg,
      );
    }
    switch (status) {
      case 'found':
        return (
          icon: LucideIcons.checkCircle2,
          color: AppColors.success,
          bg: AppColors.successBg,
        );
      case 'done':
        return (
          icon: LucideIcons.checkCheck,
          color: AppColors.primary,
          bg: AppColors.primarySubtle,
        );
      case 'captured':
        return (
          icon: LucideIcons.archive,
          color: const Color(0xFF7C3AED),
          bg: const Color(0xFFF5F3FF),
        );
      case 'matched':
        return (
          icon: LucideIcons.cornerDownRight,
          color: const Color(0xFF00897B),
          bg: const Color(0xFFE6FFFA),
        );
      case 'pending':
      default:
        return (
          icon: LucideIcons.clock,
          color: AppColors.warning,
          bg: AppColors.warningBg,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final visual = _statusVisual;
    final isUrgentActive = urgent && status == 'pending';
    final displayModel =
        model != null && model!.trim().isNotEmpty ? model! : null;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          margin: const EdgeInsets.only(bottom: 8),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isUrgentActive
                  ? const Color(0xFFFCA5A5)
                  : AppColors.border,
              width: isUrgentActive ? 1.2 : 1,
            ),
          ),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Left urgent accent bar — only rendered when active
                if (isUrgentActive)
                  Container(
                    width: 4,
                    decoration: const BoxDecoration(
                      color: AppColors.error,
                      borderRadius: BorderRadius.only(
                        topLeft: Radius.circular(12),
                        bottomLeft: Radius.circular(12),
                      ),
                    ),
                  ),

                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 12),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // ── Main content column ──────────────────────────
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // Row 1 — model name, max 2 lines, clean ellipsis
                              Text(
                                displayModel ?? 'Modèle non renseigné',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: AppTypography.body14.copyWith(
                                  fontWeight: FontWeight.w600,
                                  color: displayModel != null
                                      ? AppColors.textPrimary
                                      : AppColors.textMuted,
                                  height: 1.3,
                                ),
                              ),
                              const SizedBox(height: 7),

                              // Row 2 — VIN chip + member name, visually grouped
                              Wrap(
                                crossAxisAlignment: WrapCrossAlignment.center,
                                spacing: 6,
                                runSpacing: 4,
                                children: [
                                  PsVinChip(vin: vin, query: query),
                                  if (memberName != null &&
                                      memberName!.isNotEmpty) ...[
                                    Container(
                                      width: 3,
                                      height: 3,
                                      decoration: const BoxDecoration(
                                        color: AppColors.textMuted,
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                    Icon(LucideIcons.userCircle,
                                        size: 13, color: AppColors.textMuted),
                                    Text(
                                      memberName!,
                                      style: AppTypography.body12.copyWith(
                                          color: AppColors.textSecondary),
                                    ),
                                  ],
                                  if (transitaireName != null &&
                                      transitaireName!.isNotEmpty) ...[
                                    Container(
                                      width: 3,
                                      height: 3,
                                      decoration: const BoxDecoration(
                                        color: AppColors.textMuted,
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                    Icon(LucideIcons.building2,
                                        size: 13, color: AppColors.textMuted),
                                    Text(
                                      transitaireName!,
                                      style: AppTypography.body12.copyWith(
                                          color: AppColors.textSecondary),
                                    ),
                                  ],
                                ],
                              ),
                            ],
                          ),
                        ),

                        const SizedBox(width: 12),

                        // ── Status badge + photo badge ─────────
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (photoCount != null && photoCount! > 0) ...[
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                decoration: BoxDecoration(
                                  color: AppColors.background,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: AppColors.border),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(LucideIcons.camera, size: 11, color: AppColors.textSecondary),
                                    const SizedBox(width: 3),
                                    Text(
                                      '$photoCount',
                                      style: AppTypography.body12.copyWith(
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.textPrimary,
                                        fontSize: 11,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                            ],
                            Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                color: visual.bg,
                                shape: BoxShape.circle,
                              ),
                              child: Icon(visual.icon,
                                  size: 18, color: visual.color),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
