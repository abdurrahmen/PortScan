import 'dart:io';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:http/http.dart' as http;
import '../../core/responsive/responsive_layout.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/ps_app_bar.dart';
import '../../core/widgets/ps_button.dart';
import '../../core/widgets/ps_card.dart';
import '../../core/widgets/ps_chip.dart';
import '../../core/widgets/ps_empty_state.dart';
import '../../core/widgets/ps_input.dart';
import '../../core/widgets/ps_progress.dart';
import '../../core/widgets/vehicle_detail_sheet.dart';
import '../../core/widgets/vehicle_list_row.dart';
import '../../data/models.dart';
import '../../core/services/session_service.dart';
import '../../data/repositories/inspection_repository.dart';
import 'package:share_plus/share_plus.dart';
import '../../core/widgets/highlighted_text.dart';
import '../../core/utils/photo_cache.dart';
import '../../core/widgets/photo_gallery_viewer.dart';

class HistoryPage extends ConsumerStatefulWidget {
  const HistoryPage({super.key});

  @override
  ConsumerState<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends ConsumerState<HistoryPage> {
  int _activeFilter = 0; // 0: Tous, 1: Récente, 2: Ancienne
  final _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionProvider);
    final memberName = session?.memberName ?? '';
    final query = _searchCtrl.text.toLowerCase();
    final inspectionsAsync = ref.watch(inspectionsStreamProvider);

    return inspectionsAsync.when(
      loading: () => const Scaffold(
        backgroundColor: AppColors.background,
        body: Center(child: PSLoadingState(message: 'Chargement de l\'historique...')),
      ),
      error: (err, _) => Scaffold(
        backgroundColor: AppColors.background,
        body: Center(
          child: PSErrorState(
            message: err.toString(),
            onRetry: () => ref.refresh(inspectionsStreamProvider),
          ),
        ),
      ),
      data: (allInspections) {
        List<Inspection> filtered = memberName.isEmpty
            ? allInspections
            : allInspections.where((i) => i.memberName == memberName).toList();

        // Filter by type
        if (_activeFilter == 1) {
          filtered = filtered.where((i) => i.type == VehicleType.recente).toList();
        } else if (_activeFilter == 2) {
          filtered = filtered.where((i) => i.type == VehicleType.ancienne).toList();
        }

        // Filter by search query
        if (query.isNotEmpty) {
          filtered = filtered.where((i) {
            final matchesVin = i.vin?.toLowerCase().contains(query) ?? false;
            final matchesModel = i.model?.toLowerCase().contains(query) ?? false;
            final matchesVessel = i.vesselName.toLowerCase().contains(query);
            final matchesNotes = i.notes?.toLowerCase().contains(query) ?? false;
            return matchesVin || matchesModel || matchesVessel || matchesNotes;
          }).toList();
        }
        return _buildBody(context, filtered);
      },
    );
  }

  Widget _buildBody(BuildContext context, List<Inspection> filtered) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: PSAppBar(
        title: 'Mon historique',
        actions: [
          IconButton(icon: const Icon(LucideIcons.share2), onPressed: () {}),
        ],
      ),
      body: ResponsiveContent(
        maxWidth: 1000,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(AppSpacing.base),
              child: Column(
                children: [
                  PSSearchBar(
                    controller: _searchCtrl,
                    hint: 'Rechercher...',
                    onChanged: (v) => setState(() {}),
                  ),
                  const SizedBox(height: AppSpacing.base),
                  SizedBox(
                    height: 32,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      children: [
                        _buildFilterChip(0, 'Tous'),
                        const SizedBox(width: 8),
                        _buildFilterChip(1, 'Récente'),
                        const SizedBox(width: 8),
                        _buildFilterChip(2, 'Ancienne'),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const Divider(),
            Expanded(
              child: RefreshIndicator(
                onRefresh: () async {
                  ref.invalidate(inspectionsStreamProvider);
                },
                child: filtered.isEmpty
                    ? ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        children: const [
                          Padding(
                            padding: EdgeInsets.symmetric(vertical: AppSpacing.xxl),
                            child: Center(
                              child: PSEmptyState(
                                icon: LucideIcons.history,
                                title: 'Aucune inspection',
                                subtitle: 'Vos inspections terminées apparaîtront ici.',
                              ),
                            ),
                          ),
                        ],
                      )
                    : ListView.separated(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.all(AppSpacing.base),
                        itemCount: filtered.length,
                        separatorBuilder: (context, index) => const SizedBox(height: AppSpacing.base),
                    itemBuilder: (context, index) {
                      final insp = filtered[index];
                          return PSCard(
                            padding: EdgeInsets.zero,
                            child: Padding(
                              padding: const EdgeInsets.all(AppSpacing.base),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  // Vehicle identity row
                                  VehicleListRow(
                                    vin: insp.vin ?? '',
                                    model: insp.model,
                                    status: 'done',
                                    memberName: insp.memberName,
                                    query: _searchCtrl.text,
                                    photoCount: insp.photoUrls.length,
                                    onTap: () => VehicleDetailSheet.show(
                                      context,
                                      vehicle: _getVehicleForInspection(insp),
                                    ),
                                  ),
                                  const SizedBox(height: AppSpacing.sm),
                                  Row(
                                    children: [
                                      if (insp.type == VehicleType.recente)
                                        const PSChip(label: 'Récente', variant: PSChipVariant.vehicleRecente, icon: LucideIcons.car)
                                      else
                                        const PSChip(label: 'Ancienne', variant: PSChipVariant.vehicleAncienne, icon: LucideIcons.wrench),
                                      const SizedBox(width: AppSpacing.sm),
                                      if (insp.categoryName != null)
                                        PSChip(label: insp.categoryName!, variant: PSChipVariant.category, categoryIndex: insp.categoryIndex ?? 0),
                                      const Spacer(),
                                      Text(insp.timestamp, style: AppTypography.body12.copyWith(color: AppColors.textSecondary)),
                                    ],
                                  ),
                                  const SizedBox(height: AppSpacing.base),
                                  // Photo thumbnails
                                  if (insp.photoUrls.isNotEmpty)
                                    SizedBox(
                                      height: 48,
                                      child: ListView.separated(
                                        scrollDirection: Axis.horizontal,
                                        itemCount: insp.photoUrls.length > 6 ? 6 : insp.photoUrls.length,
                                        separatorBuilder: (_, __) => const SizedBox(width: 8),
                                        itemBuilder: (context, i) {
                                          final url = insp.photoUrls[i];
                                          return GestureDetector(
                                            onTap: () => PhotoGalleryViewer.show(
                                              context,
                                              photoUrls: insp.photoUrls,
                                              initialIndex: i,
                                              title: insp.model ?? insp.vin,
                                            ),
                                            child: ClipRRect(
                                              borderRadius: BorderRadius.circular(8),
                                              child: SizedBox(
                                                width: 48,
                                                height: 48,
                                                child: _buildPhotoThumb(url),
                                              ),
                                            ),
                                          );
                                        },
                                      ),
                                    )
                                  else
                                    Row(
                                      children: List.generate(4, (i) {
                                        return Container(
                                          margin: const EdgeInsets.only(right: 8),
                                          width: 48,
                                          height: 48,
                                          decoration: BoxDecoration(
                                            color: AppColors.border,
                                            borderRadius: BorderRadius.circular(8),
                                          ),
                                          child: const Icon(LucideIcons.image, size: 20, color: AppColors.textMuted),
                                        );
                                      }),
                                    ),
                                  if (insp.notes != null) ...[
                                    const SizedBox(height: AppSpacing.md),
                                    HighlightedText(
                                      text: insp.notes!,
                                      query: _searchCtrl.text,
                                      style: AppTypography.body13.copyWith(color: AppColors.textPrimary, fontStyle: FontStyle.italic),
                                    ),
                                  ],
                                  const SizedBox(height: AppSpacing.base),
                                  const Divider(),
                                  const SizedBox(height: AppSpacing.sm),
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      PSButton(
                                        label: 'Partager',
                                        icon: LucideIcons.share2,
                                        variant: PSButtonVariant.ghost,
                                        isSmall: true,
                                        onPressed: () => _shareInspection(insp),
                                      ),
                                      PSIconButton(
                                        icon: LucideIcons.trash2,
                                        color: AppColors.error,
                                        onPressed: () async {
                                          final repo = ref.read(inspectionRepositoryProvider);
                                          if (repo == null) return;
                                          try {
                                            await repo.deleteInspection(insp.id);
                                            ref.invalidate(inspectionsStreamProvider);
                                          } catch (e) {
                                            if (context.mounted) {
                                              ScaffoldMessenger.of(context).showSnackBar(
                                                SnackBar(content: Text(e.toString()), backgroundColor: AppColors.error),
                                              );
                                            }
                                          }
                                        },
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          );
                    },
                  ),
            ),
          ),
        ],
      ),
      ),
    );
  }

  Vehicle _getVehicleForInspection(Inspection insp) {
    return Vehicle(
      id: insp.id,
      vin: insp.vin ?? '',
      model: insp.model ?? 'Inconnu',
      type: insp.type,
      status: VehicleStatus.fait,
      categoryId: null,
      foundByName: insp.memberName,
      foundTime: insp.timestamp,
      vesselId: '',
    );
  }

  Widget _buildFilterChip(int index, String label) {
    final isActive = _activeFilter == index;
    return PSChip(
      label: label,
      variant: PSChipVariant.filter,
      isActive: isActive,
      onTap: () => setState(() => _activeFilter = index),
    );
  }

  Future<void> _shareInspection(Inspection insp) async {
    final shareText = [
      'RAPPORT D\'INSPECTION PORTSCAN',
      if (insp.vin != null) 'VIN : ${insp.vin}',
      'Modèle : ${insp.model ?? '—'}',
      'Navire : ${insp.vesselName}',
      'Inspecteur : ${insp.memberName}',
      'Date : ${insp.timestamp}',
      if (insp.km != null) 'Kilométrage : ${insp.km} km',
      if (insp.notes != null && insp.notes!.isNotEmpty) 'Notes : ${insp.notes}',
    ].join('\n');

    final List<XFile> xFiles = [];
    if (insp.photoUrls.isNotEmpty) {
      try {
        final tempDir = await getTemporaryDirectory();
        for (int i = 0; i < insp.photoUrls.length; i++) {
          final url = insp.photoUrls[i];
          try {
            if (url.startsWith('data:image')) {
              final bytes = PhotoCache.instance.getBytes(url);
              if (bytes != null) {
                final file = File('${tempDir.path}/share_${insp.id}_$i.jpg');
                await file.writeAsBytes(bytes);
                xFiles.add(XFile(file.path));
              }
            } else if (url.startsWith('http')) {
              final response = await http.get(Uri.parse(url)).timeout(const Duration(seconds: 10));
              if (response.statusCode == 200) {
                final file = File('${tempDir.path}/share_${insp.id}_$i.jpg');
                await file.writeAsBytes(response.bodyBytes);
                xFiles.add(XFile(file.path));
              }
            }
          } catch (_) {}
        }
      } catch (_) {}
    }

    if (xFiles.isNotEmpty) {
      await SharePlus.instance.share(
        ShareParams(
          text: shareText,
          files: xFiles,
          subject: 'Rapport d\'inspection - ${insp.vin ?? insp.model ?? ''}',
        ),
      );
    } else {
      await SharePlus.instance.share(
        ShareParams(
          text: shareText,
          subject: 'Rapport d\'inspection - ${insp.vin ?? insp.model ?? ''}',
        ),
      );
    }
  }

  Widget _buildPhotoThumb(String url) {
    return CachedPhotoThumbnail(url: url, width: 48, height: 48);
  }
}

