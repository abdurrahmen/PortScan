import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter_animate/flutter_animate.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/responsive/responsive_layout.dart';
import '../../../core/widgets/add_vessel_sheet.dart';
import '../../../data/models.dart';
import '../../../data/repositories/vessel_repository.dart';

/// Result returned when a vessel is picked or created.
class NavireSelection {
  final String vesselId;
  final String vesselName;
  const NavireSelection({required this.vesselId, required this.vesselName});
}

/// Full-height bottom sheet for selecting or creating a navire before rapid capture.
class NavireSelectionSheet extends ConsumerStatefulWidget {
  const NavireSelectionSheet({super.key});

  /// Show the sheet and return the selected vessel, or null if dismissed.
  static Future<NavireSelection?> show(BuildContext context) {
    return showModalBottomSheet<NavireSelection>(
      context: context,
      isScrollControlled: true,
      constraints: const BoxConstraints(maxWidth: AppBreakpoints.sheetMaxWidth),
      backgroundColor: Colors.transparent,
      builder: (_) => const NavireSelectionSheet(),
    );
  }

  @override
  ConsumerState<NavireSelectionSheet> createState() =>
      _NavireSelectionSheetState();
}

class _NavireSelectionSheetState extends ConsumerState<NavireSelectionSheet> {
  final _searchCtrl = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _onSelect(Vessel vessel) {
    Navigator.of(context).pop(
      NavireSelection(vesselId: vessel.id, vesselName: vessel.name),
    );
  }

  void _onCreateNew() {
    AddVesselSheet.show(
      context,
      onAdd: (name) async {
        final repo = ref.read(vesselRepositoryProvider);
        if (repo == null) return;
        await repo.addVessel(name);
        // After creation, fetch the updated list and auto-select the new one.
        final vessels = await repo.getVessels();
        final created = vessels.where((v) => v.name == name).firstOrNull;
        if (created != null && mounted) {
          Navigator.of(context).pop(
            NavireSelection(vesselId: created.id, vesselName: created.name),
          );
        }
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final vesselsAsync = ref.watch(vesselsStreamProvider);
    final bottomPadding = MediaQuery.of(context).viewPadding.bottom;

    return Container(
      height: MediaQuery.of(context).size.height * 0.85,
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(24),
          topRight: Radius.circular(24),
        ),
      ),
      child: Column(
        children: [
          // ── Drag handle ──
          const SizedBox(height: 12),
          Container(
            width: 36,
            height: 4,
            decoration: BoxDecoration(
              color: AppColors.border,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: 20),

          // ── Header ──
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.primaryLight,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(LucideIcons.ship,
                      size: 22, color: AppColors.primary),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Sélectionner un navire',
                        style: AppTypography.heading20
                            .copyWith(color: AppColors.textPrimary),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Les photos seront associées à ce navire',
                        style: AppTypography.body13
                            .copyWith(color: AppColors.textSecondary),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(LucideIcons.x, size: 20),
                  color: AppColors.textMuted,
                ),
              ],
            ),
          ),

          const SizedBox(height: 20),

          // ── Search bar ──
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: TextField(
              controller: _searchCtrl,
              onChanged: (v) => setState(() => _query = v.toLowerCase()),
              style: AppTypography.body16
                  .copyWith(color: AppColors.textPrimary),
              decoration: InputDecoration(
                hintText: 'Rechercher un navire…',
                hintStyle:
                    AppTypography.body16.copyWith(color: AppColors.textMuted),
                prefixIcon: const Icon(LucideIcons.search,
                    size: 18, color: AppColors.textMuted),
                suffixIcon: _query.isNotEmpty
                    ? IconButton(
                        icon: const Icon(LucideIcons.x,
                            size: 16, color: AppColors.textMuted),
                        onPressed: () {
                          _searchCtrl.clear();
                          setState(() => _query = '');
                        },
                      )
                    : null,
                filled: true,
                fillColor: AppColors.background,
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                border: OutlineInputBorder(
                  borderRadius:
                      BorderRadius.circular(AppSpacing.radiusInput),
                  borderSide: const BorderSide(color: AppColors.border),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius:
                      BorderRadius.circular(AppSpacing.radiusInput),
                  borderSide: const BorderSide(color: AppColors.border),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius:
                      BorderRadius.circular(AppSpacing.radiusInput),
                  borderSide:
                      const BorderSide(color: AppColors.primary, width: 2),
                ),
              ),
            ),
          ),

          const SizedBox(height: 16),

          // ── Create new button ──
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: _onCreateNew,
                borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 16, vertical: 14),
                  decoration: BoxDecoration(
                    color: AppColors.primarySubtle,
                    borderRadius:
                        BorderRadius.circular(AppSpacing.radiusCard),
                    border: Border.all(
                        color: AppColors.primary.withValues(alpha: 0.2)),
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: AppColors.primary,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Icon(LucideIcons.plus,
                            size: 16, color: Colors.white),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        'Créer un nouveau navire',
                        style: AppTypography.button.copyWith(
                            color: AppColors.primary),
                      ),
                      const Spacer(),
                      const Icon(LucideIcons.chevronRight,
                          size: 18, color: AppColors.primary),
                    ],
                  ),
                ),
              ),
            ),
          ).animate().fadeIn(duration: 200.ms).slideY(begin: 0.05, end: 0),

          const SizedBox(height: 12),

          // ── Section label ──
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'NAVIRES ACTIFS',
                style: AppTypography.sectionHeader
                    .copyWith(color: AppColors.textMuted),
              ),
            ),
          ),

          const SizedBox(height: 8),

          // ── Vessel list ──
          Expanded(
            child: vesselsAsync.when(
              data: (vessels) {
                final active = vessels
                    .where((v) => v.status == 'actif')
                    .where((v) => _query.isEmpty ||
                        v.name.toLowerCase().contains(_query))
                    .toList();

                if (active.isEmpty) {
                  return Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(LucideIcons.shipWheel,
                            size: 48, color: AppColors.textMuted.withValues(alpha: 0.4)),
                        const SizedBox(height: 12),
                        Text(
                          _query.isNotEmpty
                              ? 'Aucun navire trouvé'
                              : 'Aucun navire actif',
                          style: AppTypography.body16
                              .copyWith(color: AppColors.textMuted),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Créez un navire avec le bouton ci-dessus',
                          style: AppTypography.body13
                              .copyWith(color: AppColors.textMuted),
                        ),
                      ],
                    ),
                  );
                }

                return ListView.separated(
                  padding: EdgeInsets.fromLTRB(
                      24, 4, 24, bottomPadding + 16),
                  itemCount: active.length,
                  separatorBuilder: (_, __) =>
                      const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final vessel = active[index];
                    final progress = vessel.recenteProgress;
                    final pctText =
                        '${(progress * 100).round()}%';
                    return Material(
                      color: Colors.transparent,
                      child: InkWell(
                        onTap: () => _onSelect(vessel),
                        borderRadius: BorderRadius.circular(
                            AppSpacing.radiusCard),
                        child: Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: AppColors.surface,
                            borderRadius: BorderRadius.circular(
                                AppSpacing.radiusCard),
                            border: Border.all(
                                color: AppColors.border),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 44,
                                height: 44,
                                decoration: BoxDecoration(
                                  color: AppColors.primaryLight,
                                  borderRadius:
                                      BorderRadius.circular(10),
                                ),
                                child: const Center(
                                  child: Icon(LucideIcons.ship,
                                      size: 20,
                                      color: AppColors.primary),
                                ),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      vessel.name,
                                      style: AppTypography.button
                                          .copyWith(
                                              color: AppColors
                                                  .textPrimary),
                                      maxLines: 1,
                                      overflow:
                                          TextOverflow.ellipsis,
                                    ),
                                    const SizedBox(height: 4),
                                    Row(
                                      children: [
                                        Text(
                                          '${vessel.foundRecente}/${vessel.totalRecente} véhicules',
                                          style: AppTypography
                                              .body13
                                              .copyWith(
                                                  color: AppColors
                                                      .textSecondary),
                                        ),
                                        const SizedBox(width: 8),
                                        Container(
                                          padding: const EdgeInsets
                                              .symmetric(
                                              horizontal: 8,
                                              vertical: 2),
                                          decoration: BoxDecoration(
                                            color:
                                                AppColors.successBg,
                                            borderRadius:
                                                BorderRadius
                                                    .circular(6),
                                          ),
                                          child: Text(
                                            pctText,
                                            style: AppTypography
                                                .labelSmall
                                                .copyWith(
                                                    color: AppColors
                                                        .success),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              const Icon(LucideIcons.chevronRight,
                                  size: 18,
                                  color: AppColors.textMuted),
                            ],
                          ),
                        ),
                      ),
                    )
                        .animate()
                        .fadeIn(
                            duration: 200.ms,
                            delay: (40 * index).ms)
                        .slideX(begin: 0.05, end: 0);
                  },
                );
              },
              loading: () => const Center(
                  child: CircularProgressIndicator()),
              error: (e, _) => Center(
                child: Text(
                  'Erreur : $e',
                  style: AppTypography.body14
                      .copyWith(color: AppColors.error),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
