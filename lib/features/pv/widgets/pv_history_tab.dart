import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/utils/file_download_helper.dart';
import '../../../core/widgets/highlighted_text.dart';
import '../../../core/widgets/ps_button.dart';
import '../../../core/widgets/ps_card.dart';
import '../../../core/widgets/ps_chip.dart';
import '../../../core/widgets/ps_empty_state.dart';
import '../../../core/widgets/ps_input.dart';
import '../../../core/widgets/ps_progress.dart';
import '../../../core/widgets/ps_vin_chip.dart';
import '../../../data/models.dart';
import '../../../data/repositories/vehicle_repository.dart';
import '../data/pv_report_repository.dart';
import '../models/pv_fields.dart';
import '../models/pv_report.dart';
import '../screens/generate_pv_screen.dart';

/// PV History Tab displayed in the Boss Reports Page.
class PvHistoryTab extends ConsumerStatefulWidget {
  const PvHistoryTab({super.key});

  @override
  ConsumerState<PvHistoryTab> createState() => _PvHistoryTabState();
}

class _PvHistoryTabState extends ConsumerState<PvHistoryTab> {
  final _searchCtrl = TextEditingController();
  bool _isLoadingAction = false;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _downloadPdf(PvReport pv) async {
    if (pv.pdfPath == null || pv.pdfPath!.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Chemin du PDF introuvable pour ce PV.')),
      );
      return;
    }

    final repo = ref.read(pvReportRepositoryProvider);
    if (repo == null) return;

    setState(() => _isLoadingAction = true);
    try {
      final signedUrl = await repo.getSignedPdfUrl(pv.pdfPath!);
      final res = await http.get(Uri.parse(signedUrl));
      if (res.statusCode != 200) {
        throw Exception('Impossible de récupérer le fichier (HTTP ${res.statusCode})');
      }

      final cleanName = 'PV_${pv.pvNumber.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_')}.pdf';
      await FileDownloadHelper.downloadPdf(
        bytes: res.bodyBytes,
        filename: cleanName,
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Téléchargement lancé avec succès !'),
            backgroundColor: AppColors.success,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Erreur lors du téléchargement : $e'),
            backgroundColor: AppColors.error,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoadingAction = false);
    }
  }

  Future<void> _sharePdf(PvReport pv) async {
    if (pv.pdfPath == null || pv.pdfPath!.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Chemin du PDF introuvable pour ce PV.')),
      );
      return;
    }

    final repo = ref.read(pvReportRepositoryProvider);
    if (repo == null) return;

    setState(() => _isLoadingAction = true);
    try {
      final signedUrl = await repo.getSignedPdfUrl(pv.pdfPath!);
      final res = await http.get(Uri.parse(signedUrl));
      if (res.statusCode != 200) {
        throw Exception('Impossible de récupérer le fichier (HTTP ${res.statusCode})');
      }

      final cleanName = 'PV_${pv.pvNumber.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_')}.pdf';
      await FileDownloadHelper.sharePdf(
        bytes: res.bodyBytes,
        filename: cleanName,
        subject: 'Procès-Verbal d\'Expertise N° ${pv.pvNumber}',
        text: 'Procès-Verbal d\'Expertise N° ${pv.pvNumber} (VIN: ${pv.vin ?? 'N/A'})',
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Erreur lors du partage : $e'),
            backgroundColor: AppColors.error,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoadingAction = false);
    }
  }

  Future<void> _regeneratePv(PvReport pv) async {
    Vehicle? vehicle;
    if (pv.vin != null && pv.vin!.isNotEmpty) {
      vehicle = await ref.read(vehicleRepositoryProvider)?.getVehicleByVin(pv.vin!);
    }

    vehicle ??= Vehicle(
      id: pv.sourceId,
      vin: pv.vin ?? '',
      model: pv.modelName.isNotEmpty ? pv.modelName : (pv.fields['type_commercial'] as String? ?? 'Véhicule'),
      type: VehicleType.recente,
      status: VehicleStatus.fait,
      vesselId: '',
      ownerName: pv.ownerName,
    );

    if (!mounted) return;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => GeneratePvScreen(
          vehicle: vehicle!,
          sourceType: pv.sourceType,
          sourceId: pv.sourceId,
          existingPv: pv,
        ),
      ),
    );
  }

  void _showDetailModal(PvReport pv) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _PvDetailSheet(
        pv: pv,
        onDownload: () => _downloadPdf(pv),
        onShare: () => _sharePdf(pv),
        onRegenerate: () {
          Navigator.of(ctx).pop();
          _regeneratePv(pv);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pvStream = ref.watch(pvReportsStreamProvider);
    final query = _searchCtrl.text.trim().toLowerCase();

    return pvStream.when(
      loading: () => const Center(
        child: PSLoadingState(message: 'Chargement de l\'historique des PV...'),
      ),
      error: (err, _) {
        final errStr = err.toString();
        final isTableMissing = errStr.contains('PGRST205') ||
            errStr.contains('pv_reports') ||
            errStr.contains('relation');
        if (isTableMissing) {
          return const Center(
            child: PSEmptyState(
              icon: LucideIcons.fileText,
              title: 'Aucun PV généré pour le moment',
              subtitle: 'Les procès-verbaux d\'expertise archivés apparaîtront ici dès leur création.',
            ),
          );
        }
        return Center(
          child: PSErrorState(
            message: err.toString(),
            onRetry: () => ref.refresh(pvReportsStreamProvider),
          ),
        );
      },
      data: (reports) {
        List<PvReport> filtered = reports;
        if (query.isNotEmpty) {
          filtered = filtered.where((pv) {
            final pvNum = pv.pvNumber.toLowerCase();
            final vin = (pv.vin ?? '').toLowerCase();
            final owner = pv.ownerName.toLowerCase();
            final model = pv.modelName.toLowerCase();
            return pvNum.contains(query) || vin.contains(query) || owner.contains(query) || model.contains(query);
          }).toList();
        }

        return Stack(
          children: [
            Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(AppSpacing.base),
                  child: PSSearchBar(
                    controller: _searchCtrl,
                    hint: 'Rechercher par N° PV, VIN, propriétaire, modèle...',
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                const Divider(height: 1),
                if (filtered.isEmpty)
                  Expanded(
                    child: Center(
                      child: PSEmptyState(
                        icon: query.isNotEmpty ? LucideIcons.searchX : LucideIcons.fileText,
                        title: query.isNotEmpty ? 'Aucun PV trouvé' : 'Aucun PV d\'expertise',
                        subtitle: query.isNotEmpty
                            ? 'Aucun PV ne correspond à "$query"'
                            : 'Les PV générés par le boss apparaîtront ici.',
                      ),
                    ),
                  )
                else
                  Expanded(
                    child: ListView.separated(
                      padding: const EdgeInsets.all(AppSpacing.base),
                      itemCount: filtered.length,
                      separatorBuilder: (_, __) => const SizedBox(height: AppSpacing.md),
                      itemBuilder: (context, index) {
                        final pv = filtered[index];
                        return _buildPvCard(pv);
                      },
                    ),
                  ),
              ],
            ),
            if (_isLoadingAction)
              Container(
                color: Colors.black26,
                child: const Center(
                  child: PSLoadingState(message: 'Préparation du document PDF...'),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _buildPvCard(PvReport pv) {
    final isConforme = pv.fields['conforme'] != false;

    return PSCard(
      padding: const EdgeInsets.all(AppSpacing.base),
      child: InkWell(
        onTap: () => _showDetailModal(pv),
        borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Top Row: PV Number + Date + Status
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppColors.primarySubtle,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    pv.pvNumber,
                    style: GoogleFonts.jetBrainsMono(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: AppColors.primary,
                    ),
                  ),
                ),
                const Spacer(),
                if (pv.dateExpertise.isNotEmpty) ...[
                  Text(
                    pv.dateExpertise,
                    style: AppTypography.bodySmall.copyWith(color: AppColors.textSecondary),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                ],
                PSChip(
                  label: isConforme ? 'Conforme' : 'Non conforme',
                  variant: isConforme ? PSChipVariant.success : PSChipVariant.error,
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),

            // Middle Row: VIN + Owner + Model
            Row(
              children: [
                if (pv.vin != null && pv.vin!.isNotEmpty) ...[
                  PsVinChip(
                    vin: pv.vin!,
                    query: _searchCtrl.text,
                  ),
                  const SizedBox(width: AppSpacing.base),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(LucideIcons.user, size: 14, color: AppColors.textSecondary),
                          const SizedBox(width: 4),
                          Expanded(
                            child: HighlightedText(
                              text: pv.ownerName.isNotEmpty ? pv.ownerName : 'Propriétaire non renseigné',
                              query: _searchCtrl.text,
                              style: AppTypography.bodyMedium.copyWith(
                                fontWeight: FontWeight.w600,
                                color: AppColors.textPrimary,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          const Icon(LucideIcons.car, size: 14, color: AppColors.textMuted),
                          const SizedBox(width: 4),
                          Expanded(
                            child: HighlightedText(
                              text: pv.modelName.isNotEmpty ? pv.modelName : 'Modèle non renseigné',
                              query: _searchCtrl.text,
                              style: AppTypography.bodySmall.copyWith(
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            const Divider(height: 1),
            const SizedBox(height: AppSpacing.sm),

            // Actions Row
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                PSButton(
                  label: 'Télécharger',
                  variant: PSButtonVariant.primary,
                  icon: LucideIcons.download,
                  isSmall: true,
                  onPressed: () => _downloadPdf(pv),
                ),
                const SizedBox(width: AppSpacing.sm),
                PSButton(
                  label: 'Partager',
                  variant: PSButtonVariant.secondary,
                  icon: LucideIcons.share2,
                  isSmall: true,
                  onPressed: () => _sharePdf(pv),
                ),
                const SizedBox(width: AppSpacing.sm),
                PSButton(
                  label: 'Régénérer',
                  variant: PSButtonVariant.ghost,
                  icon: LucideIcons.refreshCw,
                  isSmall: true,
                  onPressed: () => _regeneratePv(pv),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Read-only inspection details modal sheet for a generated PV.
class _PvDetailSheet extends StatelessWidget {
  final PvReport pv;
  final VoidCallback onDownload;
  final VoidCallback onShare;
  final VoidCallback onRegenerate;

  const _PvDetailSheet({
    required this.pv,
    required this.onDownload,
    required this.onShare,
    required this.onRegenerate,
  });

  @override
  Widget build(BuildContext context) {
    final fields = pv.fields;
    final photos = pv.photos;

    return DraggableScrollableSheet(
      initialChildSize: 0.9,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      builder: (context, scrollCtrl) {
        return Container(
          decoration: const BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.vertical(top: Radius.circular(AppSpacing.radiusModal)),
          ),
          child: Column(
            children: [
              // Sheet drag handle
              Center(
                child: Container(
                  margin: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),

              // Sheet Header
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.base),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: AppColors.primarySubtle,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        pv.pvNumber,
                        style: GoogleFonts.jetBrainsMono(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: AppColors.primary,
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Procès-Verbal d\'Expertise', style: AppTypography.heading18),
                          Text(
                            'Établi le ${pv.dateExpertise.isNotEmpty ? pv.dateExpertise : '-'} à ${fields['lieu_expertise'] ?? '-'}',
                            style: AppTypography.bodySmall.copyWith(color: AppColors.textSecondary),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(LucideIcons.x),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
              ),
              const Divider(),

              // Sheet Content
              Expanded(
                child: ListView(
                  controller: scrollCtrl,
                  padding: const EdgeInsets.all(AppSpacing.base),
                  children: [
                    // Section: Photos snapshot (4 slots)
                    _buildPhotosSnapshot(context, photos),
                    const SizedBox(height: AppSpacing.lg),

                    // Section: Dossier & Identification
                    _buildDossierCard(fields),
                    const SizedBox(height: AppSpacing.base),

                    // Section: Conclusions & Mentions
                    _buildConclusionsCard(fields),
                    const SizedBox(height: AppSpacing.base),

                    // Section: Technical Specifications (25 fields)
                    _buildTechnicalSpecsCard(fields),
                    const SizedBox(height: AppSpacing.xl),
                  ],
                ),
              ),

              // Bottom Actions Bar
              SafeArea(
                child: Container(
                  padding: const EdgeInsets.all(AppSpacing.base),
                  decoration: const BoxDecoration(
                    color: AppColors.surface,
                    border: Border(top: BorderSide(color: AppColors.border)),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: PSButton(
                          label: 'Télécharger',
                          icon: LucideIcons.download,
                          variant: PSButtonVariant.primary,
                          onPressed: () {
                            Navigator.of(context).pop();
                            onDownload();
                          },
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: PSButton(
                          label: 'Partager',
                          icon: LucideIcons.share2,
                          variant: PSButtonVariant.secondary,
                          onPressed: () {
                            Navigator.of(context).pop();
                            onShare();
                          },
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: PSButton(
                          label: 'Régénérer',
                          icon: LucideIcons.refreshCw,
                          variant: PSButtonVariant.ghost,
                          onPressed: onRegenerate,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildPhotosSnapshot(BuildContext context, Map<String, dynamic> photos) {
    const photoTypes = [
      {'key': 'km', 'label': '1. Compteur KM'},
      {'key': 'chassis', 'label': '2. Numéro de châssis'},
      {'key': 'plaque', 'label': '3. Plaque constructeur'},
      {'key': 'exterior', 'label': '4. Véhicule extérieur'},
    ];

    return PSCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(LucideIcons.camera, size: 18, color: AppColors.primary),
              const SizedBox(width: AppSpacing.sm),
              Text('PHOTOS JOINTES AU PV', style: AppTypography.sectionHeader),
            ],
          ),
          const SizedBox(height: AppSpacing.base),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              crossAxisSpacing: AppSpacing.md,
              mainAxisSpacing: AppSpacing.md,
              childAspectRatio: 1.2,
            ),
            itemCount: photoTypes.length,
            itemBuilder: (ctx, i) {
              final slotKey = photoTypes[i]['key']!;
              final slotLabel = photoTypes[i]['label']!;
              final slotData = photos[slotKey];
              String? url;
              int rotation = 0;

              if (slotData is Map) {
                url = slotData['path'] as String? ?? slotData['url'] as String?;
                rotation = (slotData['rotation'] as num?)?.toInt() ?? 0;
              } else if (slotData is String) {
                url = slotData;
              }

              return Container(
                decoration: BoxDecoration(
                  color: AppColors.background,
                  borderRadius: BorderRadius.circular(AppSpacing.radiusInput),
                  border: Border.all(color: AppColors.border),
                ),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      color: AppColors.surface,
                      child: Text(
                        slotLabel,
                        style: AppTypography.bodySmall.copyWith(
                          fontWeight: FontWeight.bold,
                          color: AppColors.textPrimary,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Expanded(
                      child: url != null && url.isNotEmpty
                          ? RotatedBox(
                              quarterTurns: (rotation ~/ 90) % 4,
                              child: Image.network(
                                url,
                                fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) => const Center(
                                  child: Icon(LucideIcons.imageOff, color: AppColors.textMuted),
                                ),
                              ),
                            )
                          : const Center(
                              child: Text(
                                'Aucune photo',
                                style: TextStyle(color: AppColors.textMuted, fontSize: 12),
                              ),
                            ),
                    ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildDossierCard(Map<String, dynamic> fields) {
    return PSCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(LucideIcons.folder, size: 18, color: AppColors.primary),
              const SizedBox(width: AppSpacing.sm),
              Text('INFORMATIONS DU DOSSIER', style: AppTypography.sectionHeader),
            ],
          ),
          const SizedBox(height: AppSpacing.base),
          _kvRow('Propriétaire', fields['owner_name']),
          _kvRow('N° de châssis (VIN)', fields['vin']),
          _kvRow('Date d\'expertise', fields['pv_date']),
          _kvRow('Lieu d\'expertise', fields['lieu_expertise']),
          _kvRow('Ville de signature', fields['ville_signature']),
          _kvRow('Immatriculation', fields['immatriculation']),
          _kvRow('Date mise en circulation', fields['date_mise_en_circulation']),
          _kvRow('Kilométrage', fields['kilometrage']),
          _kvRow('Couleur', fields['couleur']),
          _kvRow('État du véhicule', fields['etat_vehicule']),
        ],
      ),
    );
  }

  Widget _buildConclusionsCard(Map<String, dynamic> fields) {
    final aSubi = fields['a_subi_transformation'] == true;
    final conforme = fields['conforme'] != false;

    return PSCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(LucideIcons.checkSquare, size: 18, color: AppColors.primary),
              const SizedBox(width: AppSpacing.sm),
              Text('CONCLUSIONS & MENTIONS', style: AppTypography.sectionHeader),
            ],
          ),
          const SizedBox(height: AppSpacing.base),
          _kvRow('Documents présentés', fields['documents_presentes']),
          _kvRow('Sigle du constructeur', fields['sigle_constructeur']),
          _kvRow(
            'Transformations notables',
            aSubi ? 'A subi des transformations notables' : 'N\'a pas subi de transformations notables',
          ),
          _kvRow(
            'Conformité',
            conforme ? 'Conforme aux dispositions réglementaires' : 'Non conforme',
          ),
          if (fields['commentaires'] != null && (fields['commentaires'] as String).isNotEmpty)
            _kvRow('Commentaires', fields['commentaires']),
        ],
      ),
    );
  }

  Widget _buildTechnicalSpecsCard(Map<String, dynamic> fields) {
    return PSCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(LucideIcons.settings2, size: 18, color: AppColors.primary),
              const SizedBox(width: AppSpacing.sm),
              Text('CARACTÉRISTIQUES TECHNIQUES (25)', style: AppTypography.sectionHeader),
            ],
          ),
          const SizedBox(height: AppSpacing.base),
          for (final section in PvSection.values) ...[
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.sm, bottom: AppSpacing.xs),
              child: Text(
                section.label.toUpperCase(),
                style: AppTypography.bodySmall.copyWith(
                  fontWeight: FontWeight.bold,
                  color: AppColors.primary,
                ),
              ),
            ),
            ...kPvSpecFields.where((f) => f.section == section).map((f) {
              return _kvRow(f.label, fields[f.key]);
            }),
            const SizedBox(height: AppSpacing.xs),
          ],
        ],
      ),
    );
  }

  Widget _kvRow(String label, dynamic value) {
    final str = (value?.toString() ?? '').trim();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 170,
            child: Text(
              label,
              style: AppTypography.bodySmall.copyWith(color: AppColors.textSecondary),
            ),
          ),
          Expanded(
            child: Text(
              str.isNotEmpty ? str : '—',
              style: AppTypography.bodySmall.copyWith(
                fontWeight: FontWeight.w600,
                color: str.isNotEmpty ? AppColors.textPrimary : AppColors.textMuted,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
