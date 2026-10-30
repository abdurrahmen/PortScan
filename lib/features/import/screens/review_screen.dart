import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/responsive/responsive_layout.dart';
import '../../../core/widgets/ps_app_bar.dart';
import '../notifiers/import_notifier.dart';
import '../models/import_models.dart';
import '../../../data/repositories/vessel_repository.dart';

class ReviewScreen extends ConsumerStatefulWidget {
  const ReviewScreen({super.key});

  @override
  ConsumerState<ReviewScreen> createState() => _ReviewScreenState();
}

class _ReviewScreenState extends ConsumerState<ReviewScreen> {
  Future<bool> _handleBackNavigation(BuildContext context, ImportNotifier notifier) async {
    final shouldLeave = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Abandonner la vérification ?'),
        content: const Text('Les données extraites seront perdues si vous quittez maintenant.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Rester')),
          TextButton(
            onPressed: () {
              notifier.resetState();
              Navigator.of(ctx).pop(true);
            },
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            child: const Text('Abandonner'),
          ),
        ],
      ),
    );
    return shouldLeave ?? false;
  }

  void _goBackSafely(BuildContext context, ImportNotifier notifier) {
    notifier.resetState();
    // ReviewScreen is embedded inside ImportScreen's state machine — it is not
    // a separate route. Calling Navigator.pop() here would pop the entire
    // ImportScreen page, which crashes when it's used inside the shell.
    // Instead, resetting ImportState switches ImportScreen back to the idle
    // view automatically. No Navigator call needed.
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(importProvider);
    final notifier = ref.read(importProvider.notifier);

    ref.listen<ImportState>(importProvider, (prev, next) {
      if (next.phase == ImportPhase.done && context.mounted) {
        final failed = next.failedVins.length;
        final msg = failed > 0
            ? '${next.importedCount} véhicule(s) importé(s). $failed échec(s).'
            : '${next.importedCount} véhicule(s) importé(s) avec succès.';
        showDialog(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(failed > 0 && next.importedCount == 0 ? 'Échec de l\'import' : 'Import terminé'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(msg),
                if (failed > 0 && next.errorMessage != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.red.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.red.withValues(alpha: 0.3)),
                    ),
                    child: Text(
                      'Détail : ${next.errorMessage}',
                      style: const TextStyle(fontSize: 12, color: Colors.red),
                    ),
                  ),
                ],
              ],
            ),
            actions: [
              TextButton(
                onPressed: () {
                  notifier.resetState();
                  Navigator.of(ctx).pop();
                },
                child: const Text('OK'),
              ),
            ],
          ),
        );
      }
    });

    final totalVehicles = state.reviewItems.length;
    final matchedCount = state.reviewItems.where((v) => v.reserveMatched).length;
    final invalidCount = state.reviewItems.where((v) => !v.vinValid && v.type == 'recente').length;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        final shouldPop = await _handleBackNavigation(context, notifier);
        if (shouldPop && context.mounted) {
          _goBackSafely(context, notifier);
        }
      },
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: PSAppBar(
          title: 'Vérification des données',
          showBack: true,
          // Override back button to go through the confirmation dialog
          // instead of calling Navigator.pop() directly (which crashes
          // because ReviewScreen is embedded inside ImportScreen's state
          // machine — it is NOT a separate route).
          onBack: () async {
            final shouldLeave = await _handleBackNavigation(context, notifier);
            if (shouldLeave && context.mounted) {
              _goBackSafely(context, notifier);
            }
          },
        ),
        body: Column(
          children: [
            _buildSummaryBar(totalVehicles, matchedCount, invalidCount),
            Expanded(
              child: _buildReviewList(state, notifier),
            ),
          ],
        ),
        bottomNavigationBar: state.phase == ImportPhase.importing
            ? _buildImportingBar()
            : _buildBottomBar(context, state, notifier),
      ),
    );
  }

  Widget _buildImportingBar() {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: const SafeArea(
        child: ResponsiveContent(
          maxWidth: 1000,
          padding: EdgeInsets.all(16),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
              SizedBox(width: 12),
              Text('Import en cours...'),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSummaryBar(int total, int matched, int invalid) {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: ResponsiveContent(
        maxWidth: 1000,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            _buildSummaryItem('$total', 'Détectés', LucideIcons.layers),
            if (matched > 0) ...[
              const SizedBox(width: 12),
              _buildSummaryItem('$matched', 'En réserve', LucideIcons.checkCheck, color: AppColors.success),
            ],
            if (invalid > 0) ...[
              const SizedBox(width: 12),
              _buildSummaryItem('$invalid', 'A corriger', LucideIcons.alertTriangle, color: AppColors.error),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildSummaryItem(String value, String label, IconData icon, {Color? color}) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: color?.withValues(alpha: 0.08) ?? AppColors.surface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: color?.withValues(alpha: 0.2) ?? AppColors.border),
        ),
        child: Row(
          children: [
            Icon(icon, size: 16, color: color ?? AppColors.textSecondary),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(value, style: AppTypography.label.copyWith(color: color ?? AppColors.textPrimary)),
                Text(label, style: AppTypography.body12.copyWith(color: color?.withValues(alpha: 0.8) ?? AppColors.textSecondary, fontSize: 10)),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildReviewList(ImportState state, ImportNotifier notifier) {
    // Group by file name
    final Map<String, List<ExtractedVehicle>> groups = {};
    for (var item in state.reviewItems) {
        groups.putIfAbsent(item.sourceFileName, () => []).add(item);
    }

    return ResponsiveContent(
      maxWidth: 1000,
      padding: EdgeInsets.zero,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          for (final entry in groups.entries) ...[
            _buildGroupHeader(entry.key, entry.value.length),
            const SizedBox(height: 12),
            for (int i = 0; i < entry.value.length; i++)
              _VehicleCard(
                vehicle: entry.value[i],
                onToggle: () => notifier.toggleSelection(state.reviewItems.indexOf(entry.value[i])),
                onUpdate: (model, vessel, category, owner) => notifier.updateReviewItem(
                  state.reviewItems.indexOf(entry.value[i]),
                  model: model,
                  vessel: vessel,
                  category: category,
                  ownerName: owner,
                ),
                onApplyOwnerToAll: (owner) => notifier.applyOwnerToAll(
                  owner,
                  sourceFileName: entry.key,
                ),
              ).animate(delay: Duration(milliseconds: 50 * i)).fadeIn().slideX(begin: 0.03),
            const SizedBox(height: 24),
          ],
        ],
      ),
    );
  }

  Widget _buildGroupHeader(String name, int count) {
      return Row(
        children: [
          const Icon(LucideIcons.fileText, size: 16, color: AppColors.textSecondary),
          const SizedBox(width: 8),
          Text(name, style: AppTypography.label.copyWith(color: AppColors.textSecondary)),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(color: AppColors.border, borderRadius: BorderRadius.circular(4)),
            child: Text('$count', style: AppTypography.body12.copyWith(fontWeight: FontWeight.bold)),
          ),
        ],
      );
  }

  Widget _buildBottomBar(BuildContext context, ImportState state, ImportNotifier notifier) {
    final selectedCount = state.reviewItems.where((v) => v.selected && (v.vinValid || v.type == 'ancienne')).length;

    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: SafeArea(
        child: ResponsiveContent(
          maxWidth: 1000,
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: notifier.pickFiles,
                  style: OutlinedButton.styleFrom(
                     padding: const EdgeInsets.symmetric(vertical: 16),
                     shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  child: const Text('Ajouter'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: ElevatedButton(
                  onPressed: state.phase == ImportPhase.importing || selectedCount == 0
                      ? null
                      : notifier.importSelected,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  child: Text('Importer ($selectedCount)', style: const TextStyle(fontWeight: FontWeight.bold)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _VehicleCard extends ConsumerWidget {
  final ExtractedVehicle vehicle;
  final VoidCallback onToggle;
  final Function(String?, String?, String?, String?) onUpdate;
  final ValueChanged<String>? onApplyOwnerToAll;

  const _VehicleCard({
    required this.vehicle,
    required this.onToggle,
    required this.onUpdate,
    this.onApplyOwnerToAll,
  });

  void _showOwnerEditDialog(BuildContext context) {
    final controller = TextEditingController(text: vehicle.ownerName ?? '');
    bool applyToAll = false;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (dialogCtx, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: const Text('Modifier le propriétaire'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: controller,
                decoration: const InputDecoration(
                  labelText: 'Nom ou Raison Sociale',
                  hintText: 'Ex: SARL GLOBAL MOTORS',
                  border: OutlineInputBorder(),
                ),
                textCapitalization: TextCapitalization.characters,
                autofocus: true,
              ),
              const SizedBox(height: 12),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: applyToAll,
                onChanged: (val) => setDialogState(() => applyToAll = val ?? false),
                title: const Text(
                  'Appliquer à tous les véhicules de ce document',
                  style: TextStyle(fontSize: 13),
                ),
                controlAffinity: ListTileControlAffinity.leading,
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Annuler'),
            ),
            TextButton(
              onPressed: () {
                final text = controller.text.trim();
                if (applyToAll) {
                  onApplyOwnerToAll?.call(text);
                } else {
                  onUpdate(null, null, null, text);
                }
                Navigator.of(ctx).pop();
              },
              child: const Text('Enregistrer'),
            ),
          ],
        ),
      ),
    );
  }

  void _showModelEditDialog(BuildContext context) {
    final controller = TextEditingController(text: vehicle.model);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Modifier le modèle'),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(
            hintText: 'Ex: Shacman F2000',
            border: OutlineInputBorder(),
          ),
          textCapitalization: TextCapitalization.characters,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Annuler'),
          ),
          TextButton(
            onPressed: () {
              onUpdate(controller.text.trim(), null, null, null);
              Navigator.of(ctx).pop();
            },
            child: const Text('Enregistrer'),
          ),
        ],
      ),
    );
  }

  void _showVesselEditDialog(BuildContext context, WidgetRef ref) {
    final vessels = ref.read(vesselsStreamProvider).valueOrNull ?? [];

    showDialog(
      context: context,
      builder: (ctx) {
        String? selectedVessel = vehicle.vessel;
        bool isAddingNew = false;
        final newVesselController = TextEditingController();

        return StatefulBuilder(
          builder: (dialogContext, setState) {
            final hasMatch = vessels.any((v) => v.name.trim().toLowerCase() == selectedVessel?.trim().toLowerCase());
            return AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              title: const Text('Associer un navire'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (!isAddingNew) ...[
                      DropdownButtonFormField<String>(
                        initialValue: hasMatch
                            ? vessels.firstWhere((v) => v.name.trim().toLowerCase() == selectedVessel?.trim().toLowerCase()).name
                            : (vessels.isNotEmpty ? vessels.first.name : null),
                        hint: const Text('Sélectionner un navire'),
                        decoration: const InputDecoration(
                          border: OutlineInputBorder(),
                          contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        ),
                        isExpanded: true,
                        items: vessels
                            .map((v) => DropdownMenuItem(
                                  value: v.name,
                                  child: Text(v.name),
                                ))
                            .toList(),
                        onChanged: (val) {
                          setState(() {
                            selectedVessel = val;
                          });
                        },
                      ),
                      const SizedBox(height: 16),
                      ElevatedButton.icon(
                        icon: const Icon(LucideIcons.plus, size: 16),
                        label: const Text('Créer un nouveau navire'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                        onPressed: () {
                          setState(() {
                            isAddingNew = true;
                          });
                        },
                      ),
                    ] else ...[
                      TextField(
                        controller: newVesselController,
                        decoration: const InputDecoration(
                          labelText: 'Nom du nouveau navire',
                          hintText: 'Ex: Grande Benin',
                          border: OutlineInputBorder(),
                        ),
                        autofocus: true,
                        textCapitalization: TextCapitalization.sentences,
                      ),
                      const SizedBox(height: 16),
                      TextButton.icon(
                        icon: const Icon(LucideIcons.list, size: 16),
                        label: const Text('Choisir un navire existant'),
                        onPressed: () {
                          setState(() {
                            isAddingNew = false;
                          });
                        },
                      ),
                    ],
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: const Text('Annuler'),
                ),
                TextButton(
                  onPressed: () {
                    final finalVessel = isAddingNew
                        ? newVesselController.text.trim()
                        : (selectedVessel ?? (vessels.isNotEmpty ? vessels.first.name : null));
                    if (finalVessel != null && finalVessel.isNotEmpty) {
                      onUpdate(null, finalVessel, null, null);
                    }
                    Navigator.of(ctx).pop();
                  },
                  child: const Text('Associer'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bool isInvalid = !vehicle.vinValid && vehicle.type == 'recente';

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: vehicle.selected ? AppColors.primarySubtle.withValues(alpha: 0.4) : Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: vehicle.selected ? AppColors.primary : AppColors.border,
          width: vehicle.selected ? 1.5 : 1,
        ),
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Checkbox(
                  value: vehicle.selected,
                  onChanged: vehicle.vinType == 'non_standard' ? null : (v) => onToggle(),
                  activeColor: AppColors.primary,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              vehicle.vin ?? 'Ancienne — sans VIN',
                              style: GoogleFonts.jetBrainsMono(
                                fontWeight: FontWeight.bold,
                                fontSize: 15,
                                color: vehicle.vin == null ? AppColors.textMuted : AppColors.textPrimary,
                              ),
                            ),
                          ),
                          _buildBadge(
                            vehicle.type == 'recente' ? 'Récente' : 'Ancienne',
                            vehicle.type == 'recente' ? AppColors.primary : Colors.grey,
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      _buildInlineEditField(
                        label: 'Modèle',
                        value: vehicle.model ?? '',
                        icon: LucideIcons.car,
                        onTap: () => _showModelEditDialog(context),
                      ),
                      const SizedBox(height: 8),
                      _buildInlineEditField(
                        label: 'Propriétaire',
                        value: (vehicle.ownerName != null && vehicle.ownerName!.isNotEmpty)
                            ? vehicle.ownerName!
                            : 'Non renseigné (toucher pour éditer)',
                        icon: LucideIcons.user,
                        onTap: () => _showOwnerEditDialog(context),
                      ),
                      const SizedBox(height: 8),
                      _buildInlineEditField(
                        label: 'Navire',
                        value: vehicle.vessel ?? '',
                        icon: LucideIcons.ship,
                        onTap: () => _showVesselEditDialog(context, ref),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (vehicle.reserveMatched || isInvalid || vehicle.alreadyExists || vehicle.vinType == 'non_standard')
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.border.withValues(alpha: 0.3),
                borderRadius: const BorderRadius.only(bottomLeft: Radius.circular(11), bottomRight: Radius.circular(11)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      if (vehicle.reserveMatched)
                        _buildStatusTag('Déjà en réserve', AppColors.success, LucideIcons.checkCheck),
                      if (isInvalid)
                        _buildStatusTag('VIN Invalide', AppColors.error, LucideIcons.alertTriangle),
                      if (vehicle.alreadyExists)
                        _buildStatusTag('Déjà importé', AppColors.error, LucideIcons.copy),
                      if (vehicle.vinType == 'non_standard')
                        _buildStatusTag('ID non standard (${vehicle.vin?.length ?? 0} car.)', const Color(0xFF92400E), LucideIcons.alertTriangle),
                    ],
                  ),
                  if (vehicle.vinType == 'non_standard')
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFEF3C7),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: const Text(
                          'Numéro de série non standard — saisie manuelle requise',
                          style: TextStyle(fontSize: 11, color: Color(0xFF92400E), fontWeight: FontWeight.w600),
                        ),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildBadge(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.bold),
      ),
    );
  }

  Widget _buildStatusTag(String label, Color color, IconData icon) {
    return Container(
      margin: const EdgeInsets.only(right: 8),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 4),
          Text(label, style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }

  Widget _buildInlineEditField({
    required String label,
    required String value,
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(4),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            Icon(icon, size: 14, color: AppColors.textMuted),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                value.isEmpty ? 'Non spécifié' : value,
                style: AppTypography.body14.copyWith(
                  color: value.isEmpty ? AppColors.textMuted : AppColors.textPrimary,
                  fontStyle: value.isEmpty ? FontStyle.italic : FontStyle.normal,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Icon(LucideIcons.pencil, size: 12, color: AppColors.textMuted.withValues(alpha: 0.5)),
          ],
        ),
      ),
    );
  }

}
