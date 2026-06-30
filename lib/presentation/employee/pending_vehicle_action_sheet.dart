import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/vehicle_detail_sheet.dart';
import '../../data/models.dart';
import '../../data/repositories/vehicle_repository.dart';
import 'new_inspection_page.dart';
import 'pre_capture_page.dart';

class PendingVehicleActionSheet extends ConsumerWidget {
  final Vehicle vehicle;

  const PendingVehicleActionSheet({
    super.key,
    required this.vehicle,
  });

  static Future<void> show(BuildContext context, {required Vehicle vehicle}) {
    // Capture the ProviderContainer before opening the sheet so Riverpod
    // providers (vehicleRepositoryProvider) are accessible inside it.
    final container = ProviderScope.containerOf(context);
    return showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) => UncontrolledProviderScope(
        container: container,
        child: PendingVehicleActionSheet(vehicle: vehicle),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isFound = vehicle.status == VehicleStatus.trouve;

    return Container(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(AppSpacing.radiusModal),
          topRight: Radius.circular(AppSpacing.radiusModal),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Drag indicator
          Center(
            child: Container(
              margin: const EdgeInsets.symmetric(vertical: 12),
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.border,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Que voulez-vous faire ?',
                  style: AppTypography.heading18.copyWith(color: AppColors.textPrimary),
                ),
                const SizedBox(height: 4),
                Text(
                  '${vehicle.model} · VIN: ${vehicle.vin}',
                  style: AppTypography.body13.copyWith(color: AppColors.textSecondary),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.lg),

          // ── QUICK ACTIONS ROW ──────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
            child: Row(
              children: [
                // Mark as Trouvé
                Expanded(
                  child: _QuickActionButton(
                    icon: LucideIcons.eye,
                    label: 'Trouvé',
                    color: AppColors.primary,
                    isActive: isFound,
                    onTap: () async {
                      final repo = ref.read(vehicleRepositoryProvider);
                      if (repo == null) return;
                      Navigator.pop(context);
                      try {
                        await repo.updateVehicleStatus(vehicle.vin, VehicleStatus.trouve);
                      } catch (e) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text(e.toString()), backgroundColor: AppColors.error),
                          );
                        }
                      }
                    },
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                // Mark as Fait
                Expanded(
                  child: _QuickActionButton(
                    icon: LucideIcons.checkCheck,
                    label: 'Fait',
                    color: AppColors.success,
                    isActive: vehicle.status == VehicleStatus.fait,
                    onTap: () async {
                      final repo = ref.read(vehicleRepositoryProvider);
                      if (repo == null) return;
                      Navigator.pop(context);
                      try {
                        await repo.updateVehicleStatus(vehicle.vin, VehicleStatus.fait);
                      } catch (e) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text(e.toString()), backgroundColor: AppColors.error),
                          );
                        }
                      }
                    },
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                // Reset to En attente
                Expanded(
                  child: _QuickActionButton(
                    icon: LucideIcons.rotateCcw,
                    label: 'En attente',
                    color: AppColors.warning,
                    isActive: vehicle.status == VehicleStatus.enAttente,
                    onTap: () async {
                      final repo = ref.read(vehicleRepositoryProvider);
                      if (repo == null) return;
                      Navigator.pop(context);
                      try {
                        await repo.updateVehicleStatus(vehicle.vin, VehicleStatus.enAttente);
                      } catch (e) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text(e.toString()), backgroundColor: AppColors.error),
                          );
                        }
                      }
                    },
                  ),
                ),
              ],
            ),
          ),
          // ────────────────────────────────────────────────────────────────

          const SizedBox(height: AppSpacing.lg),
          const Divider(height: 1),

          _buildOption(
            context,
            icon: LucideIcons.camera,
            title: 'Pré-capturer (Photos rapides)',
            subtitle: 'Ajouter des photos hors-ligne sans inspection complète',
            iconColor: AppColors.primary,
            onTap: () {
              Navigator.pop(context);
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => PreCapturePage(prefilledVehicle: vehicle),
                ),
              );
            },
          ),
          const Divider(height: 1),

          _buildOption(
            context,
            icon: LucideIcons.checkSquare,
            title: 'Effectuer l\'inspection',
            subtitle: 'Parcourir le protocole de contrôle complet',
            iconColor: AppColors.success,
            onTap: () {
              Navigator.pop(context);
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => NewInspectionPage(prefilledVehicle: vehicle),
                ),
              );
            },
          ),
          const Divider(height: 1),

          _buildOption(
            context,
            icon: LucideIcons.info,
            title: 'Consulter la fiche technique',
            subtitle: 'Voir l\'origine, la catégorie et les informations',
            iconColor: AppColors.textSecondary,
            onTap: () {
              Navigator.pop(context);
              VehicleDetailSheet.show(context, vehicle: vehicle);
            },
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }

  Widget _buildOption(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String subtitle,
    required Color iconColor,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl, vertical: AppSpacing.base),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                color: iconColor.withOpacity(0.08),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: iconColor, size: 24),
            ),
            const SizedBox(width: AppSpacing.lg),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: AppTypography.label.copyWith(color: AppColors.textPrimary)),
                  const SizedBox(height: 2),
                  Text(subtitle, style: AppTypography.body12.copyWith(color: AppColors.textSecondary)),
                ],
              ),
            ),
            const Icon(LucideIcons.chevronRight, color: AppColors.textMuted, size: 20),
          ],
        ),
      ),
    );
  }
}

// A compact pill-shaped button for the quick-action row
class _QuickActionButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final bool isActive;
  final VoidCallback onTap;

  const _QuickActionButton({
    required this.icon,
    required this.label,
    required this.color,
    required this.isActive,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: isActive ? color : color.withOpacity(0.08),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isActive ? color : color.withOpacity(0.25),
            width: isActive ? 2 : 1,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 20, color: isActive ? Colors.white : color),
            const SizedBox(height: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: isActive ? Colors.white : color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
