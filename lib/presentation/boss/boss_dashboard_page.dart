import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/kpi_card.dart';
import '../../core/widgets/ps_app_bar.dart';
import '../../core/widgets/ps_button.dart';
import '../../core/widgets/ps_card.dart';
import '../../core/widgets/ps_chip.dart';
import '../../core/widgets/ps_vin_chip.dart';
import '../../core/widgets/vehicle_detail_sheet.dart';
import '../../core/widgets/add_vessel_sheet.dart';
import '../../data/models.dart';
import '../../data/repositories/vessel_repository.dart';
import '../../data/repositories/vehicle_repository.dart';
import '../../data/repositories/inspection_repository.dart';
import '../../data/repositories/member_repository.dart';
import '../../data/repositories/category_repository.dart';
import 'la_reserve_page.dart';
import '../../features/import/screens/import_screen.dart';

class BossDashboardPage extends ConsumerWidget {
  const BossDashboardPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final width = MediaQuery.of(context).size.width;
    final isDesktop = width > AppSpacing.breakpointTablet;
    final isMobile = width < AppSpacing.breakpointMobile;

    final vehiclesAsync = ref.watch(vehiclesStreamProvider);
    final vesselsAsync = ref.watch(vesselsStreamProvider);
    final inspectionsAsync = ref.watch(inspectionsStreamProvider);
    final membersAsync = ref.watch(membersProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: PSAppBar(
        title: 'Tableau de bord',
        actions: [
          IconButton(
            icon: const Icon(LucideIcons.bell),
            onPressed: () {},
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Row 1: KPIs
            vehiclesAsync.when(
              data: (vehicles) {
                final totalVehicles = vehicles.length;
                final foundVehicles = vehicles.where((v) => v.status == VehicleStatus.fait).length;
                final pendingVehicles = vehicles.where((v) => v.status == VehicleStatus.enAttente).length;
                final completionRate = totalVehicles == 0 ? 0.0 : (foundVehicles / totalVehicles);
                final completionPct = (completionRate * 100).round();

                final totalAnciennes = vehicles.where((v) => v.type == VehicleType.ancienne).length;
                final foundAnciennes = vehicles.where((v) => v.type == VehicleType.ancienne && v.status == VehicleStatus.fait).length;
                final pctAnciennes = totalAnciennes == 0 ? 0.0 : (foundAnciennes / totalAnciennes);

                return LayoutBuilder(builder: (context, constraints) {
                  final cols = isDesktop ? 4 : (isMobile ? 1 : 2);
                  final ratio = isMobile ? 2.5 : 1.3;
                  return GridView.count(
                    crossAxisCount: cols,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    mainAxisSpacing: AppSpacing.base,
                    crossAxisSpacing: AppSpacing.base,
                    childAspectRatio: ratio,
                    children: [
                      KPICard(
                        value: foundVehicles,
                        label: 'Véhicules trouvés',
                        ringValue: completionRate,
                        suffix: '/$totalVehicles',
                      ),
                      KPICard(
                        value: pendingVehicles,
                        label: 'En attente',
                        trend: 'À scanner',
                      ),
                      KPICard(
                        value: foundAnciennes,
                        label: 'Véhicules anciens',
                        showLinearProgress: true,
                        linearValue: pctAnciennes,
                        suffix: '/$totalAnciennes',
                        icon: LucideIcons.target,
                      ),
                      KPICard(
                        value: completionPct,
                        label: 'Taux de complétion',
                        ringValue: completionRate,
                        ringColor: AppColors.success,
                        suffix: '%',
                      ),
                    ],
                  );
                });
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (err, _) => Center(child: Text('Erreur: $err', style: const TextStyle(color: AppColors.error))),
            ),
            const SizedBox(height: AppSpacing.xl),

            // Row 2: Charts
            isDesktop
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: _buildBarChart(ref)),
                      const SizedBox(width: AppSpacing.xl),
                      Expanded(child: _buildDonutChart(ref)),
                    ],
                  )
                : Column(
                    children: [
                      _buildBarChart(ref),
                      const SizedBox(height: AppSpacing.xl),
                      _buildDonutChart(ref),
                    ],
                  ),

            const SizedBox(height: AppSpacing.xl),

            // Row 2b: Trend + Leaderboard
            isDesktop
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(flex: 2, child: _buildTrendChart(ref)),
                      const SizedBox(width: AppSpacing.xl),
                      Expanded(child: _buildLeaderboard(ref)),
                    ],
                  )
                : Column(
                    children: [
                      _buildTrendChart(ref),
                      const SizedBox(height: AppSpacing.xl),
                      _buildLeaderboard(ref),
                    ],
                  ),

            const SizedBox(height: AppSpacing.xl),

            // Row 3: Activity & Team
            isDesktop
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(flex: 3, child: _buildActivityFeed(context, ref)),
                      const SizedBox(width: AppSpacing.xl),
                      Expanded(flex: 2, child: _buildTeam(ref)),
                    ],
                  )
                : Column(
                    children: [
                      _buildActivityFeed(context, ref),
                      const SizedBox(height: AppSpacing.xl),
                      _buildTeam(ref),
                    ],
                  ),

            const SizedBox(height: AppSpacing.xl),

            // Row 4: Quick Actions
            Wrap(
              spacing: AppSpacing.base,
              runSpacing: AppSpacing.base,
              children: [
                PSButton(
                  label: 'La Réserve',
                  icon: LucideIcons.archive,
                  variant: PSButtonVariant.secondary,
                  onPressed: () {
                    Navigator.of(context).push(MaterialPageRoute(builder: (ctx) => const LaReservePage()));
                  },
                ),
                PSButton(
                  label: 'Importer',
                  icon: LucideIcons.sparkles,
                  variant: PSButtonVariant.secondary,
                  onPressed: () {
                    Navigator.of(context).push(MaterialPageRoute(builder: (ctx) => const ImportScreen()));
                  },
                ),
                PSButton(
                  label: 'Nouveau navire',
                  icon: LucideIcons.ship,
                  variant: PSButtonVariant.secondary,
                  onPressed: () {
                    AddVesselSheet.show(context, onAdd: (name) async {
                      try {
                        final repo = ref.read(vesselRepositoryProvider);
                        if (repo == null) return;
                        await repo.addVessel(name);
                      } catch (e) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text(e.toString()), backgroundColor: const Color(0xFFEF4444)),
                          );
                        }
                      }
                    });
                  },
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBarChart(WidgetRef ref) {
    final vesselsAsync = ref.watch(vesselsStreamProvider);

    return PSCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Progression par navire', style: AppTypography.heading18.copyWith(color: AppColors.textPrimary)),
          const SizedBox(height: AppSpacing.lg),
          SizedBox(
            height: 200,
            child: vesselsAsync.when(
              data: (vessels) {
                if (vessels.isEmpty) {
                  return Center(
                    child: Text('Aucun navire actif', style: AppTypography.body14.copyWith(color: AppColors.textSecondary)),
                  );
                }

                final List<BarChartGroupData> barGroups = [];
                for (int i = 0; i < vessels.length && i < 4; i++) {
                  final v = vessels[i];
                  final total = v.totalRecente + v.expectedAncienne;
                  final found = v.foundRecente + v.foundAncienne;
                  final pct = total == 0 ? 0.0 : (found / total * 100);
                  barGroups.add(_makeBarGroup(i, pct));
                }

                return BarChart(
                  BarChartData(
                    alignment: BarChartAlignment.spaceAround,
                    maxY: 100,
                    barTouchData: BarTouchData(enabled: false),
                    titlesData: FlTitlesData(
                      show: true,
                      bottomTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          getTitlesWidget: (value, meta) {
                            final style = AppTypography.body12.copyWith(color: AppColors.textSecondary);
                            final idx = value.toInt();
                            String text = '';
                            if (idx >= 0 && idx < vessels.length) {
                              text = vessels[idx].name;
                              if (text.length > 10) {
                                text = '${text.substring(0, 8)}..';
                              }
                            }
                            return SideTitleWidget(meta: meta, child: Text(text, style: style));
                          },
                          reservedSize: 30,
                        ),
                      ),
                      leftTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                      topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                      rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                    ),
                    gridData: const FlGridData(show: false),
                    borderData: FlBorderData(show: false),
                    barGroups: barGroups,
                  ),
                );
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (err, _) => Center(child: Text('Erreur: $err', style: const TextStyle(color: AppColors.error))),
            ),
          ),
        ],
      ),
    );
  }

  BarChartGroupData _makeBarGroup(int x, double y) {
    return BarChartGroupData(
      x: x,
      barRods: [
        BarChartRodData(
          toY: y,
          color: AppColors.primary,
          width: 24,
          borderRadius: BorderRadius.circular(4),
          backDrawRodData: BackgroundBarChartRodData(
            show: true,
            toY: 100,
            color: AppColors.border,
          ),
        ),
      ],
    );
  }

  Widget _buildDonutChart(WidgetRef ref) {
    final categoriesAsync = ref.watch(categoriesProvider);
    final vehiclesAsync = ref.watch(vehiclesStreamProvider);

    return PSCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Répartition par catégorie', style: AppTypography.heading18.copyWith(color: AppColors.textPrimary)),
          const SizedBox(height: AppSpacing.lg),
          SizedBox(
            height: 200,
            child: categoriesAsync.when(
              data: (categories) {
                return vehiclesAsync.when(
                  data: (vehicles) {
                    final Map<String, int> counts = {};
                    for (var v in vehicles) {
                      if (v.categoryId != null) {
                        counts[v.categoryId!] = (counts[v.categoryId!] ?? 0) + 1;
                      }
                    }

                    final List<PieChartSectionData> sections = [];
                    for (var cat in categories) {
                      final count = counts[cat.id] ?? 0;
                      if (count > 0) {
                        sections.add(
                          PieChartSectionData(
                            value: count.toDouble(),
                            color: AppColors.getCategoryBg(cat.colorIndex),
                            title: '',
                            radius: 24,
                          ),
                        );
                      }
                    }

                    if (sections.isEmpty) {
                      // Fallback for pie chart
                      sections.add(
                        PieChartSectionData(
                          value: 1,
                          color: AppColors.border,
                          title: '',
                          radius: 24,
                        ),
                      );
                    }

                    final totalDoneStr = vehicles.where((v) => v.status == VehicleStatus.fait).length.toString();

                    return Stack(
                      children: [
                        PieChart(
                          PieChartData(
                            sectionsSpace: 2,
                            centerSpaceRadius: 60,
                            sections: sections,
                          ),
                        ),
                        Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(totalDoneStr, style: AppTypography.heading24.copyWith(color: AppColors.textPrimary)),
                              Text('scan(s)', style: AppTypography.body12.copyWith(color: AppColors.textSecondary)),
                            ],
                          ),
                        ),
                      ],
                    );
                  },
                  loading: () => const Center(child: CircularProgressIndicator()),
                  error: (err, _) => Center(child: Text('Erreur: $err')),
                );
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (err, _) => Center(child: Text('Erreur: $err')),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActivityFeed(BuildContext context, WidgetRef ref) {
    final inspectionsAsync = ref.watch(inspectionsStreamProvider);

    return PSCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Activité récente', style: AppTypography.heading18.copyWith(color: AppColors.textPrimary)),
          const SizedBox(height: AppSpacing.md),
          inspectionsAsync.when(
            data: (inspections) {
              if (inspections.isEmpty) {
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
                  child: Center(
                    child: Text('Aucune activité récente', style: AppTypography.body14.copyWith(color: AppColors.textSecondary)),
                  ),
                );
              }

              final limitList = inspections.take(5).toList();

              return ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: limitList.length,
                separatorBuilder: (context, index) => const Divider(),
                itemBuilder: (context, index) {
                  final act = limitList[index];
                  final stableIdx = (act.memberName.hashCode % 4).abs();
                  final avatarBg = AppColors.getCategoryBg(stableIdx);
                  final avatarText = AppColors.getCategoryText(stableIdx);

                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 16,
                          backgroundColor: avatarBg,
                          child: Text(
                            act.memberName.isNotEmpty ? act.memberName.substring(0, 1).toUpperCase() : '?',
                            style: AppTypography.labelSmall.copyWith(color: avatarText),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.md),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              RichText(
                                text: TextSpan(
                                  style: AppTypography.body14.copyWith(color: AppColors.textPrimary),
                                  children: [
                                    TextSpan(text: '${act.memberName} a inspecté '),
                                    if (act.model != null && act.model!.isNotEmpty)
                                      TextSpan(text: '${act.model} '),
                                    TextSpan(
                                      text: 'sur ${act.vesselName}',
                                      style: AppTypography.body14.copyWith(color: AppColors.textSecondary),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 4),
                              Row(
                                children: [
                                  if (act.vin != null)
                                    PsVinChip(
                                      vin: act.vin!,
                                      onInfoTap: () async {
                                        final veh = await ref.read(vehicleRepositoryProvider)?.getVehicleByVin(act.vin!);
                                        if (context.mounted && veh != null) {
                                          VehicleDetailSheet.show(context, vehicle: veh);
                                        }
                                      },
                                    ),
                                  if (act.categoryName != null) ...[
                                    const SizedBox(width: 8),
                                    PSChip(
                                      label: act.categoryName!,
                                      variant: PSChipVariant.category,
                                      categoryIndex: act.categoryIndex ?? 0,
                                    ),
                                  ],
                                ],
                              ),
                            ],
                          ),
                        ),
                        Text(act.timestamp, style: AppTypography.body12.copyWith(color: AppColors.textMuted)),
                      ],
                    ),
                  );
                },
              );
            },
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (err, _) => Center(child: Text('Erreur: $err', style: const TextStyle(color: AppColors.error))),
          ),
        ],
      ),
    );
  }

  Widget _buildTeam(WidgetRef ref) {
    final membersAsync = ref.watch(membersProvider);

    return PSCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Équipe aujourd\'hui', style: AppTypography.heading18.copyWith(color: AppColors.textPrimary)),
          const SizedBox(height: AppSpacing.md),
          membersAsync.when(
            data: (members) {
              if (members.isEmpty) {
                return Center(
                  child: Text('Aucun membre dans l\'équipe', style: AppTypography.body14.copyWith(color: AppColors.textSecondary)),
                );
              }

              return ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: members.length,
                separatorBuilder: (context, index) => const SizedBox(height: AppSpacing.md),
                itemBuilder: (context, index) {
                  final member = members[index];
                  return Row(
                    children: [
                      CircleAvatar(
                        radius: 16,
                        backgroundColor: AppColors.getCategoryBg(member.avatarColorIndex),
                        child: Text(
                          member.initials,
                          style: AppTypography.labelSmall.copyWith(color: AppColors.getCategoryText(member.avatarColorIndex)),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(child: Text(member.name, style: AppTypography.body14.copyWith(color: AppColors.textPrimary))),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: AppColors.successBg,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text('${member.todayCount}', style: AppTypography.labelSmall.copyWith(color: AppColors.success)),
                      ),
                    ],
                  );
                },
              );
            },
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (err, _) => Center(child: Text('Erreur: $err')),
          ),
        ],
      ),
    );
  }

  /// ── Inspections trend (last 7 days) ──────────────────────────────────────
  Widget _buildTrendChart(WidgetRef ref) {
    final inspectionsAsync = ref.watch(inspectionsStreamProvider);

    return PSCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text('Inspections — 7 derniers jours',
                    style: AppTypography.heading18.copyWith(color: AppColors.textPrimary)),
              ),
              IconButton(
                icon: const Icon(LucideIcons.share2, size: 18, color: AppColors.textSecondary),
                tooltip: 'Exporter le rapport',
                onPressed: () => _shareReport(ref),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          SizedBox(
            height: 180,
            child: inspectionsAsync.when(
              data: (inspections) {
                final now = DateTime.now();
                // Build count per day for last 7 days
                final Map<int, int> dayCounts = {for (int i = 0; i < 7; i++) i: 0};
                for (final insp in inspections) {
                  final createdAt = insp.createdAt;
                  if (createdAt == null) continue;
                  final daysAgo = now.difference(createdAt).inDays;
                  if (daysAgo >= 0 && daysAgo < 7) {
                    dayCounts[6 - daysAgo] = (dayCounts[6 - daysAgo] ?? 0) + 1;
                  }
                }

                final maxY = (dayCounts.values.reduce((a, b) => a > b ? a : b) + 1).toDouble();
                final spots = dayCounts.entries
                    .map((e) => FlSpot(e.key.toDouble(), e.value.toDouble()))
                    .toList()
                  ..sort((a, b) => a.x.compareTo(b.x));

                final dayLabels = List.generate(7, (i) {
                  final d = now.subtract(Duration(days: 6 - i));
                  const fr = ['L', 'M', 'M', 'J', 'V', 'S', 'D'];
                  return fr[d.weekday % 7];
                });

                return LineChart(
                  LineChartData(
                    minX: 0,
                    maxX: 6,
                    minY: 0,
                    maxY: maxY < 1 ? 5 : maxY,
                    gridData: FlGridData(
                      show: true,
                      drawVerticalLine: false,
                      getDrawingHorizontalLine: (_) => FlLine(color: AppColors.border, strokeWidth: 1),
                    ),
                    borderData: FlBorderData(show: false),
                    titlesData: FlTitlesData(
                      bottomTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          reservedSize: 28,
                          getTitlesWidget: (v, meta) {
                            final idx = v.toInt();
                            if (idx < 0 || idx >= dayLabels.length) return const SizedBox.shrink();
                            return SideTitleWidget(
                              meta: meta,
                              child: Text(dayLabels[idx],
                                  style: AppTypography.body12.copyWith(color: AppColors.textSecondary)),
                            );
                          },
                        ),
                      ),
                      leftTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          reservedSize: 28,
                          interval: maxY <= 5 ? 1 : null,
                          getTitlesWidget: (v, meta) {
                            if (v == meta.max || v == meta.min) return const SizedBox.shrink();
                            return SideTitleWidget(
                              meta: meta,
                              child: Text('${v.toInt()}',
                                  style: AppTypography.body12.copyWith(color: AppColors.textSecondary)),
                            );
                          },
                        ),
                      ),
                      rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                      topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                    ),
                    lineTouchData: LineTouchData(
                      touchTooltipData: LineTouchTooltipData(
                        getTooltipItems: (spots) => spots
                            .map((s) => LineTooltipItem(
                                  '${s.y.toInt()} insp.',
                                  AppTypography.labelSmall.copyWith(color: Colors.white),
                                ))
                            .toList(),
                      ),
                    ),
                    lineBarsData: [
                      LineChartBarData(
                        spots: spots,
                        isCurved: true,
                        color: AppColors.primary,
                        barWidth: 3,
                        belowBarData: BarAreaData(
                          show: true,
                          color: AppColors.primary.withValues(alpha: 0.12),
                        ),
                        dotData: FlDotData(
                          show: true,
                          getDotPainter: (spot, _, __, ___) => FlDotCirclePainter(
                            radius: 4,
                            color: AppColors.primary,
                            strokeWidth: 2,
                            strokeColor: Colors.white,
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (err, _) => Center(child: Text('Erreur: $err', style: const TextStyle(color: AppColors.error))),
            ),
          ),
        ],
      ),
    );
  }

  /// ── Employee Leaderboard ─────────────────────────────────────────────────
  Widget _buildLeaderboard(WidgetRef ref) {
    final inspectionsAsync = ref.watch(inspectionsStreamProvider);

    return PSCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Classement — ce mois', style: AppTypography.heading18.copyWith(color: AppColors.textPrimary)),
          const SizedBox(height: AppSpacing.md),
          inspectionsAsync.when(
            data: (inspections) {
              final now = DateTime.now();
              // Count per employee for this month
              final Map<String, int> counts = {};
              for (final insp in inspections) {
                final createdAt = insp.createdAt;
                if (createdAt != null &&
                    createdAt.year == now.year &&
                    createdAt.month == now.month) {
                  counts[insp.memberName] = (counts[insp.memberName] ?? 0) + 1;
                } else if (createdAt == null) {
                  // fallback: count all with no date
                  counts[insp.memberName] = (counts[insp.memberName] ?? 0) + 1;
                }
              }

              if (counts.isEmpty) {
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
                  child: Center(
                    child: Text('Aucune donnée ce mois',
                        style: AppTypography.body14.copyWith(color: AppColors.textSecondary)),
                  ),
                );
              }

              final sorted = counts.entries.toList()
                ..sort((a, b) => b.value.compareTo(a.value));
              final maxCount = sorted.first.value;
              final medals = ['🥇', '🥈', '🥉'];

              return ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: sorted.length > 5 ? 5 : sorted.length,
                separatorBuilder: (_, __) => const SizedBox(height: AppSpacing.sm),
                itemBuilder: (context, i) {
                  final entry = sorted[i];
                  final pct = maxCount == 0 ? 0.0 : entry.value / maxCount;
                  final colorIdx = i % 4;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            i < medals.length ? medals[i] : '${i + 1}.',
                            style: const TextStyle(fontSize: 16),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(entry.key,
                                style: AppTypography.body14.copyWith(
                                  color: AppColors.textPrimary,
                                  fontWeight: FontWeight.w600,
                                )),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              color: AppColors.getCategoryBg(colorIdx),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              '${entry.value}',
                              style: AppTypography.labelSmall.copyWith(
                                color: AppColors.getCategoryText(colorIdx),
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: pct,
                          minHeight: 5,
                          backgroundColor: AppColors.border,
                          color: AppColors.getCategoryBg(colorIdx),
                        ),
                      ),
                    ],
                  );
                },
              );
            },
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (err, _) => Center(child: Text('Erreur: $err')),
          ),
        ],
      ),
    );
  }

  /// ── Shareable text report ─────────────────────────────────────────────────
  void _shareReport(WidgetRef ref) {
    final vehiclesAsync = ref.read(vehiclesStreamProvider);
    final inspectionsAsync = ref.read(inspectionsStreamProvider);

    final vehicles = vehiclesAsync.valueOrNull ?? [];
    final inspections = inspectionsAsync.valueOrNull ?? [];

    final total = vehicles.length;
    final done = vehicles.where((v) => v.status == VehicleStatus.fait).length;
    final pending = vehicles.where((v) => v.status == VehicleStatus.enAttente).length;
    final pct = total == 0 ? 0 : (done / total * 100).round();
    final today = DateTime.now();
    final todayInsp = inspections.where((i) {
      final c = i.createdAt;
      return c != null && c.year == today.year && c.month == today.month && c.day == today.day;
    }).length;

    final report = [
      '📊 RAPPORT PORTSCAN — ${today.day}/${today.month}/${today.year}',
      '',
      '🚗 Véhicules total : $total',
      '✅ Trouvés : $done ($pct%)',
      '⏳ En attente : $pending',
      '📸 Inspections aujourd\'hui : $todayInsp',
      '',
      '— Généré depuis PortScan',
    ].join('\n');

    SharePlus.instance.share(
      ShareParams(
        text: report,
        subject: 'Rapport PortScan',
      ),
    );
  }
}
