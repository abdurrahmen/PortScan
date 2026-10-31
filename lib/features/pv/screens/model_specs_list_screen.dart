import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/responsive/responsive_layout.dart';
import '../../../core/services/gemini_service.dart';
import '../../../core/services/session_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/widgets/highlighted_text.dart';
import '../../../core/widgets/ps_app_bar.dart';
import '../../../core/widgets/ps_button.dart';
import '../../../core/widgets/ps_card.dart';
import '../../../core/widgets/ps_empty_state.dart';
import '../../../core/widgets/ps_input.dart';
import '../../../core/widgets/ps_progress.dart';
import '../data/vehicle_model_spec_repository.dart';
import '../models/vehicle_model_spec.dart';
import 'model_spec_form_screen.dart';

class ModelSpecsListScreen extends ConsumerStatefulWidget {
  const ModelSpecsListScreen({super.key});

  @override
  ConsumerState<ModelSpecsListScreen> createState() => _ModelSpecsListScreenState();
}

class _ModelSpecsListScreenState extends ConsumerState<ModelSpecsListScreen> {
  final TextEditingController _searchCtrl = TextEditingController();
  bool _isImportingPv = false;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _duplicateFiche(VehicleModelSpec fiche) async {
    final repo = ref.read(vehicleModelSpecRepositoryProvider);
    if (repo == null) return;
    try {
      final copy = await repo.duplicate(fiche.id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Fiche "${copy.name}" créée.'),
            backgroundColor: AppColors.success,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Erreur : $e'),
            backgroundColor: AppColors.error,
          ),
        );
      }
    }
  }

  Future<void> _deleteFiche(VehicleModelSpec fiche) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Supprimer cette fiche ?'),
        content: Text(
          'La fiche "${fiche.name}" sera supprimée. Les PVs déjà générés conserveront leurs caractéristiques intactes.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Annuler'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.error,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    final repo = ref.read(vehicleModelSpecRepositoryProvider);
    if (repo == null) return;
    try {
      await repo.delete(fiche.id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Fiche supprimée.'),
            backgroundColor: AppColors.success,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Erreur : $e'),
            backgroundColor: AppColors.error,
          ),
        );
      }
    }
  }

  Future<void> _createFromPvAi() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf', 'jpg', 'jpeg', 'png', 'webp'],
        withData: true,
      );

      if (result == null || result.files.isEmpty) return;
      final file = result.files.first;
      final bytes = file.bytes;
      if (bytes == null || bytes.isEmpty) return;

      setState(() => _isImportingPv = true);

      String mime = 'application/pdf';
      final ext = file.extension?.toLowerCase();
      if (ext == 'jpg' || ext == 'jpeg') mime = 'image/jpeg';
      if (ext == 'png') mime = 'image/png';
      if (ext == 'webp') mime = 'image/webp';

      final gemini = GeminiService();
      final data = await gemini.extractModelSpecsFromPv(
        fileBytes: bytes,
        mimeType: mime,
      );

      final suggestedName = data['suggested_name'] as String? ?? '';
      final specs = <String, String>{};
      for (final entry in data.entries) {
        if (entry.key != 'suggested_name' && entry.value != null) {
          specs[entry.key] = entry.value.toString();
        }
      }

      if (mounted) {
        setState(() => _isImportingPv = false);
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => ModelSpecFormScreen(
              initialName: suggestedName,
              initialSpecs: specs,
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isImportingPv = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Échec de la lecture IA du PV : $e'),
            backgroundColor: AppColors.error,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionProvider);
    final isBoss = session?.role == 'boss';

    if (!isBoss) {
      return const Scaffold(
        appBar: PSAppBar(title: 'Fiches modèles'),
        body: Center(
          child: PSEmptyState(
            icon: LucideIcons.shieldAlert,
            title: 'Accès réservé',
            subtitle: 'Seul le patron a accès aux fiches modèles.',
          ),
        ),
      );
    }

    final fichesAsync = ref.watch(vehicleModelSpecsStreamProvider);
    final query = _searchCtrl.text.trim().toLowerCase();

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: const PSAppBar(title: 'Fiches modèles'),
      body: ResponsiveContent(
        maxWidth: 900,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(AppSpacing.base),
              child: Column(
                children: [
                  PSSearchBar(
                    controller: _searchCtrl,
                    hint: 'Rechercher un modèle ou marque...',
                    onChanged: (v) => setState(() {}),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Row(
                    children: [
                      Expanded(
                        child: PSButton(
                          label: 'Nouvelle fiche',
                          icon: LucideIcons.plus,
                          onPressed: () {
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => const ModelSpecFormScreen(),
                              ),
                            );
                          },
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: PSButton(
                          label: 'Depuis un PV (IA)',
                          icon: LucideIcons.sparkles,
                          variant: PSButtonVariant.secondary,
                          isLoading: _isImportingPv,
                          onPressed: _createFromPvAi,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const Divider(),
            Expanded(
              child: fichesAsync.when(
                loading: () => const Center(
                  child: PSLoadingState(message: 'Chargement des fiches...'),
                ),
                error: (err, _) {
                  final errStr = err.toString();
                  final isTableMissing = errStr.contains('PGRST205') ||
                      errStr.contains('vehicle_model_specs') ||
                      errStr.contains('relation');
                  if (isTableMissing) {
                    return const Center(
                      child: PSEmptyState(
                        icon: LucideIcons.layers,
                        title: 'Aucune fiche modèle pour le moment',
                        subtitle: 'Créez votre première fiche pour auto-remplir les caractéristiques des PVs.',
                      ),
                    );
                  }
                  return Center(
                    child: PSErrorState(
                      message: err.toString(),
                      onRetry: () => ref.refresh(vehicleModelSpecsStreamProvider),
                    ),
                  );
                },
                data: (allFiches) {
                  List<VehicleModelSpec> filtered = allFiches;
                  if (query.isNotEmpty) {
                    filtered = filtered.where((f) {
                      final nameMatch = f.name.toLowerCase().contains(query);
                      final marqueMatch = (f.specs['marque'] ?? '').toLowerCase().contains(query);
                      final aliasMatch = f.aliases.any((a) => a.toLowerCase().contains(query));
                      return nameMatch || marqueMatch || aliasMatch;
                    }).toList();
                  }

                  if (filtered.isEmpty) {
                    return Center(
                      child: PSEmptyState(
                        icon: query.isNotEmpty ? LucideIcons.searchX : LucideIcons.fileSpreadsheet,
                        title: query.isNotEmpty ? 'Aucun modèle trouvé' : 'Aucune fiche modèle',
                        subtitle: query.isNotEmpty
                            ? 'Aucun résultat pour "$query"'
                            : 'Les caractéristiques techniques enregistrées une fois par modèle apparaîtront ici pour pré-remplir les PVs en 1 clic.',
                      ),
                    );
                  }

                  return ListView.separated(
                    padding: const EdgeInsets.all(AppSpacing.base),
                    itemCount: filtered.length,
                    separatorBuilder: (_, __) => const SizedBox(height: AppSpacing.sm),
                    itemBuilder: (context, index) {
                      final fiche = filtered[index];
                      final marque = fiche.specs['marque'] ?? 'Non spécifiée';
                      final type = fiche.specs['type_commercial'] ?? '';
                      final subtitleText = type.isNotEmpty ? '$marque · $type' : marque;

                      return PSCard(
                        padding: const EdgeInsets.all(AppSpacing.base),
                        child: Row(
                          children: [
                            Container(
                              width: 44,
                              height: 44,
                              decoration: BoxDecoration(
                                color: AppColors.primaryLight.withValues(alpha: 0.5),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: const Icon(LucideIcons.fileText, color: AppColors.primary, size: 22),
                            ),
                            const SizedBox(width: AppSpacing.md),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  HighlightedText(
                                    text: fiche.name,
                                    query: query,
                                    style: AppTypography.bodyLarge.copyWith(
                                      fontWeight: FontWeight.bold,
                                      color: AppColors.textPrimary,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    subtitleText,
                                    style: AppTypography.body13.copyWith(color: AppColors.textSecondary),
                                  ),
                                  if (fiche.aliases.isNotEmpty) ...[
                                    const SizedBox(height: 4),
                                    Text(
                                      '${fiche.aliases.length} alias lié(s) : ${fiche.aliases.take(2).join(', ')}${fiche.aliases.length > 2 ? '...' : ''}',
                                      style: AppTypography.body12.copyWith(color: AppColors.textMuted),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            PopupMenuButton<String>(
                              icon: const Icon(LucideIcons.moreVertical, color: AppColors.textSecondary, size: 20),
                              onSelected: (val) {
                                if (val == 'edit') {
                                  Navigator.of(context).push(
                                    MaterialPageRoute(
                                      builder: (_) => ModelSpecFormScreen(existingFiche: fiche),
                                    ),
                                  );
                                } else if (val == 'duplicate') {
                                  _duplicateFiche(fiche);
                                } else if (val == 'delete') {
                                  _deleteFiche(fiche);
                                }
                              },
                              itemBuilder: (ctx) => [
                                const PopupMenuItem(
                                  value: 'edit',
                                  child: Row(
                                    children: [
                                      Icon(LucideIcons.pencil, size: 16),
                                      SizedBox(width: 8),
                                      Text('Modifier'),
                                    ],
                                  ),
                                ),
                                const PopupMenuItem(
                                  value: 'duplicate',
                                  child: Row(
                                    children: [
                                      Icon(LucideIcons.copy, size: 16),
                                      SizedBox(width: 8),
                                      Text('Dupliquer'),
                                    ],
                                  ),
                                ),
                                const PopupMenuItem(
                                  value: 'delete',
                                  child: Row(
                                    children: [
                                      Icon(LucideIcons.trash2, size: 16, color: AppColors.error),
                                      SizedBox(width: 8),
                                      Text('Supprimer', style: TextStyle(color: AppColors.error)),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      );
                    },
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
