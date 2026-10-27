import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/responsive/responsive_layout.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/kpi_card.dart';
import '../../core/widgets/ps_app_bar.dart';
import '../../core/widgets/ps_card.dart';
import 'package:flutter_animate/flutter_animate.dart';
import '../../core/widgets/ps_button.dart';
import '../../core/providers/navigation_providers.dart';
import '../../core/services/session_service.dart';
import '../../data/repositories/vessel_repository.dart';
import '../../data/repositories/inspection_repository.dart';
import '../../features/rapid_capture/screens/rapid_capture_screen.dart';
import '../../features/rapid_capture/widgets/navire_selection_sheet.dart';
import '../../core/camera/camera_page_route.dart';

class EmployeeHomePage extends ConsumerWidget {
  const EmployeeHomePage({super.key});

  static const _frenchMonths = [
    'Janvier', 'Février', 'Mars', 'Avril', 'Mai', 'Juin',
    'Juillet', 'Août', 'Septembre', 'Octobre', 'Novembre', 'Décembre'
  ];

  String _formatTodayDate() {
    final now = DateTime.now();
    return '${now.day} ${_frenchMonths[now.month - 1]} ${now.year}';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider);
    final memberName = session?.memberName ?? 'Employé';
    final memberId = session?.memberId ?? '';
    final vesselsAsync = ref.watch(vesselsStreamProvider);
    final inspectionsAsync = ref.watch(inspectionsStreamProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: const PSAppBar(title: 'PortScan'),
      body: ResponsiveContent(
        maxWidth: 1000,
        child: SingleChildScrollView(
          padding: EdgeInsets.zero,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PSCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Bonjour, ${memberName.split(' ').first}', style: AppTypography.heading20.copyWith(color: AppColors.textPrimary)),
                    const SizedBox(height: 4),
                    Text(_formatTodayDate(), style: AppTypography.body14.copyWith(color: AppColors.textSecondary)),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.xl),
              ResponsiveGrid(
                mobileColumns: 1,
                tabletColumns: 2,
                desktopColumns: 2,
                spacing: AppSpacing.base,
                runSpacing: AppSpacing.base,
                children: [
                  inspectionsAsync.when(
                    data: (inspections) {
                      final now = DateTime.now();
                      final todayInspections = inspections.where((i) {
                        if (i.memberId != memberId) return false;
                        if (i.createdAt != null) {
                          return i.createdAt!.year == now.year &&
                                 i.createdAt!.month == now.month &&
                                 i.createdAt!.day == now.day;
                        }
                        final todayStr = '${now.day.toString().padLeft(2, '0')}/${now.month.toString().padLeft(2, '0')}';
                        return i.timestamp.startsWith(todayStr) ||
                               i.timestamp.toLowerCase().contains("aujourd'hui");
                      }).toList();
                      final total = todayInspections.length;
                      final ringValue = total == 0 ? 0.0 : (total / (total + 10)).clamp(0.0, 1.0);
                      return KPICard(
                        value: total,
                        label: 'Inspections du jour',
                        ringValue: ringValue,
                        ringColor: AppColors.primary,
                      );
                    },
                    loading: () => const KPICard(value: 0, label: 'Progression du jour', ringValue: 0.0, ringColor: AppColors.primary),
                    error: (_, __) => const KPICard(value: 0, label: 'Progression du jour', ringValue: 0.0, ringColor: AppColors.primary),
                  ),
                  GestureDetector(
                    onTap: () {
                      ref.read(employeeNavProvider.notifier).selectTab(1, searchFilterIndex: 2);
                    },
                    child: vesselsAsync.when(
                      data: (vessels) {
                        final active = vessels.where((v) => v.status == 'actif');
                        final expected = active.fold<int>(0, (s, v) => s + v.expectedAncienne);
                        final found = active.fold<int>(0, (s, v) => s + v.foundAncienne);
                        final pct = expected == 0 ? 0.0 : found / expected;
                        return KPICard(
                          value: found,
                          label: 'Véhicules anciens (tous navires)',
                          showLinearProgress: true,
                          linearValue: pct,
                          suffix: '/$expected',
                          icon: LucideIcons.target,
                        );
                      },
                      loading: () => const KPICard(value: 0, label: 'Véhicules anciens', showLinearProgress: true, linearValue: 0, suffix: '/0', icon: LucideIcons.target),
                      error: (_, __) => const KPICard(value: 0, label: 'Véhicules anciens', showLinearProgress: true, linearValue: 0, suffix: '/0', icon: LucideIcons.target),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.xl),
            Text('Navires actifs', style: AppTypography.heading18.copyWith(color: AppColors.textPrimary)),
            const SizedBox(height: AppSpacing.md),
            SizedBox(
              height: 120,
              child: vesselsAsync.when(
                data: (vessels) {
                  final activeVessels = vessels.where((v) => v.status == 'actif').toList();
                  return ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: activeVessels.length,
                    separatorBuilder: (context, index) => const SizedBox(width: AppSpacing.md),
                    itemBuilder: (context, index) {
                      final vessel = activeVessels[index];
                    return SizedBox(
                      width: 250,
                      child: PSCard(
                        onTap: () {
                          ref.read(employeeNavProvider.notifier).selectTab(
                            1,
                            vesselFilterId: vessel.id,
                          );
                        },
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(6),
                                  decoration: BoxDecoration(
                                    color: AppColors.primarySubtle,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: const Icon(LucideIcons.ship, size: 16, color: AppColors.primary),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    vessel.name,
                                    style: AppTypography.heading18.copyWith(color: AppColors.textPrimary, fontSize: 16),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                            const Spacer(),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text('Progression: ${vessel.foundRecente}/${vessel.totalRecente}', style: AppTypography.body13.copyWith(color: AppColors.textSecondary)),
                                Text('${(vessel.recenteProgress * 100).round()}%', style: AppTypography.body13.copyWith(color: AppColors.primary, fontWeight: FontWeight.bold)),
                              ],
                            ),
                            const SizedBox(height: 6),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(4),
                              child: LinearProgressIndicator(
                                value: vessel.recenteProgress,
                                backgroundColor: AppColors.background,
                                valueColor: const AlwaysStoppedAnimation<Color>(AppColors.primary),
                                minHeight: 5,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ).animate().fadeIn(duration: 200.ms, delay: (50 * index).ms).slideX(begin: 0.1, end: 0);
                    },
                  );
                },
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (_, __) => const SizedBox(),
              ),
            ),
            const SizedBox(height: AppSpacing.xxxl),
            PSButton(
              label: 'Capture rapide (balayage complet)',
              icon: LucideIcons.scanLine,
              variant: PSButtonVariant.secondary,
              onPressed: () async {
                final selection = await NavireSelectionSheet.show(context);
                if (selection != null && context.mounted) {
                  Navigator.of(context).push(CameraPageRoute(
                    child: RapidCaptureScreen(
                      vesselId: selection.vesselId,
                      vesselName: selection.vesselName,
                    ),
                  ));
                }
              },
            ),
          ],
        ),
      ),
      ),
    );
  }
}
