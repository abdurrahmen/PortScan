import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../theme/app_typography.dart';
import '../responsive/responsive_layout.dart';
import '../../data/models.dart';
import '../../data/repositories/vehicle_repository.dart';
import '../../data/repositories/vessel_repository.dart';
import '../../data/repositories/category_repository.dart';
import 'ps_input.dart';
import 'transiteur_picker.dart';

/// Bottom sheet for adding a new vehicle or editing an existing one.
///
/// Pass [existingVehicle] to open in edit mode.
/// Pass [defaultVesselId] to pre-select a vessel when adding.
class VehicleFormSheet extends ConsumerStatefulWidget {
  final Vehicle? existingVehicle;
  final String? defaultVesselId;

  const VehicleFormSheet({
    super.key,
    this.existingVehicle,
    this.defaultVesselId,
  });

  static Future<void> show(
    BuildContext context, {
    Vehicle? existingVehicle,
    String? defaultVesselId,
  }) {
    final container = ProviderScope.containerOf(context);
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      constraints: const BoxConstraints(maxWidth: AppBreakpoints.sheetMaxWidth),
      backgroundColor: Colors.transparent,
      builder: (context) => UncontrolledProviderScope(
        container: container,
        child: Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(context).viewInsets.bottom,
          ),
          child: VehicleFormSheet(
            existingVehicle: existingVehicle,
            defaultVesselId: defaultVesselId,
          ),
        ),
      ),
    );
  }

  @override
  ConsumerState<VehicleFormSheet> createState() => _VehicleFormSheetState();
}

class _VehicleFormSheetState extends ConsumerState<VehicleFormSheet> {
  late final _vinCtrl =
      TextEditingController(text: widget.existingVehicle?.vin ?? '');
  late final _modelCtrl =
      TextEditingController(text: widget.existingVehicle?.model ?? '');

  late String _selectedTransiteur =
      widget.existingVehicle?.transiteur ?? '';
  late String? _selectedVesselId =
      widget.existingVehicle?.vesselId ?? widget.defaultVesselId;
  late String? _selectedCategoryId = widget.existingVehicle?.categoryId;
  late bool _urgent = widget.existingVehicle?.urgent ?? false;

  bool _isSaving = false;

  bool get _isEditMode => widget.existingVehicle != null;

  @override
  void dispose() {
    _vinCtrl.dispose();
    _modelCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final vin = _vinCtrl.text.trim().toUpperCase();

    // VIN required for add; not editable in edit mode
    if (!_isEditMode && vin.length != 17) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Le VIN doit comporter exactement 17 caractères.'),
          backgroundColor: AppColors.error,
        ),
      );
      return;
    }

    if (!_isEditMode && (_selectedVesselId == null || _selectedVesselId!.isEmpty)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Sélectionnez un navire.'),
          backgroundColor: AppColors.error,
        ),
      );
      return;
    }

    setState(() => _isSaving = true);

    try {
      final repo = ref.read(vehicleRepositoryProvider);
      if (repo == null) throw Exception('Session expirée.');

      if (_isEditMode) {
        await repo.updateVehicle(
          vin: widget.existingVehicle!.vin,
          model: _modelCtrl.text,
          transiteur: _selectedTransiteur,
          categoryId: _selectedCategoryId ?? '',
          vesselId: _selectedVesselId,
          urgent: _urgent,
        );
      } else {
        await repo.addVehicle(
          vin: vin,
          vesselId: _selectedVesselId!,
          model: _modelCtrl.text,
          transiteur: _selectedTransiteur,
          categoryId: _selectedCategoryId,
          urgent: _urgent,
        );
      }

      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.toString().replaceFirst('Exception: ', '')),
            backgroundColor: AppColors.error,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _confirmDelete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Supprimer ce véhicule ?'),
        content: Text(
          'Le VIN ${widget.existingVehicle!.vin} sera supprimé définitivement.',
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Annuler')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _isSaving = true);
    try {
      final repo = ref.read(vehicleRepositoryProvider);
      if (repo == null) throw Exception('Session expirée.');
      await repo.deleteVehicle(widget.existingVehicle!.vin);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text(e.toString()),
              backgroundColor: AppColors.error),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final vessels = ref.watch(vesselsStreamProvider).valueOrNull ?? [];
    final activeVessels = vessels.where((v) => v.status == 'actif').toList();
    final categories = ref.watch(categoriesProvider).valueOrNull ?? [];

    // Ensure the selected vessel is present in the list, even if completed/inactive
    final displayVessels = List<Vessel>.from(activeVessels);
    if (_selectedVesselId != null &&
        !displayVessels.any((v) => v.id == _selectedVesselId)) {
      final matchingVessel = vessels.firstWhere(
        (v) => v.id == _selectedVesselId,
        orElse: () => Vessel(id: _selectedVesselId!, name: 'Navire archivé/autre'),
      );
      displayVessels.add(matchingVessel);
    }

    // Ensure the selected category is present in the list
    final displayCategories = List<VehicleCategory>.from(categories);
    if (_selectedCategoryId != null &&
        _selectedCategoryId!.isNotEmpty &&
        !displayCategories.any((c) => c.id == _selectedCategoryId)) {
      displayCategories.add(VehicleCategory(
        id: _selectedCategoryId!,
        name: 'Catégorie inconnue',
        colorIndex: 0,
      ));
    }

    // Derive distinct transiteurs from all vehicles in the DB
    final allVehicles = ref.watch(vehiclesStreamProvider).valueOrNull ?? [];
    final existingTransiteurs = allVehicles
        .map((v) => v.transiteur ?? '')
        .where((t) => t.isNotEmpty)
        .toSet()
        .toList()
      ..sort();

    return Container(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(20),
          topRight: Radius.circular(20),
        ),
      ),
      padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Drag handle
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Header
            Row(
              children: [
                Icon(
                  _isEditMode ? LucideIcons.pencil : LucideIcons.car,
                  size: 20,
                  color: AppColors.primary,
                ),
                const SizedBox(width: 8),
                Text(
                  _isEditMode ? 'Modifier le véhicule' : 'Ajouter un véhicule',
                  style: AppTypography.heading18
                      .copyWith(color: AppColors.textPrimary),
                ),
                const Spacer(),
                if (_isEditMode)
                  IconButton(
                    icon: const Icon(LucideIcons.trash2,
                        size: 20, color: AppColors.error),
                    onPressed: _isSaving ? null : _confirmDelete,
                    tooltip: 'Supprimer',
                  ),
              ],
            ),
            const SizedBox(height: 20),

            // VIN — read-only in edit mode
            if (_isEditMode)
              _InfoRow(
                label: 'VIN',
                value: widget.existingVehicle!.vin,
                icon: LucideIcons.fingerprint,
              )
            else ...[
              PSInput(
                controller: _vinCtrl,
                label: 'Numéro VIN *',
                hint: '17 caractères',
                isVin: true,
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 4),
              Text('${_vinCtrl.text.trim().length}/17',
                  style: AppTypography.caption
                      .copyWith(color: AppColors.textSecondary)),
            ],

            const SizedBox(height: 16),

            // Model
            PSInput(
              controller: _modelCtrl,
              label: 'Modèle',
              hint: 'ex: Toyota Corolla',
              leadingIcon: LucideIcons.car,
            ),
            const SizedBox(height: 16),

            // Transiteur
            Text('Transitaire',
                style: AppTypography.label
                    .copyWith(color: AppColors.textSecondary)),
            const SizedBox(height: 6),
            TransiteurPicker(
              value: _selectedTransiteur,
              existingTransiteurs: existingTransiteurs,
              onChanged: (val) => setState(() => _selectedTransiteur = val),
            ),
            const SizedBox(height: 16),

            // Vessel picker
            Text('Navire *',
                style: AppTypography.label
                    .copyWith(color: AppColors.textSecondary)),
            const SizedBox(height: 6),
            Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: AppSpacing.base),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius:
                    BorderRadius.circular(AppSpacing.radiusInput),
                border: Border.all(color: AppColors.border),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  isExpanded: true,
                  value: _selectedVesselId,
                  hint: const Text('Sélectionner un navire'),
                  items: displayVessels
                      .map((v) => DropdownMenuItem(
                          value: v.id, child: Text(v.name)))
                      .toList(),
                  onChanged: (v) =>
                      setState(() => _selectedVesselId = v),
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Category picker
            Text('Catégorie',
                style: AppTypography.label
                    .copyWith(color: AppColors.textSecondary)),
            const SizedBox(height: 6),
            Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: AppSpacing.base),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius:
                    BorderRadius.circular(AppSpacing.radiusInput),
                border: Border.all(color: AppColors.border),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  isExpanded: true,
                  value: _selectedCategoryId,
                  hint: const Text('Aucune catégorie'),
                  items: [
                    const DropdownMenuItem<String>(
                      value: '',
                      child: Text('Aucune catégorie'),
                    ),
                    ...displayCategories.map((c) => DropdownMenuItem(
                        value: c.id, child: Text(c.name))),
                  ],
                  onChanged: (v) =>
                      setState(() => _selectedCategoryId = v),
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Urgent toggle
            Container(
              decoration: BoxDecoration(
                color: _urgent
                    ? AppColors.errorBg
                    : AppColors.surface,
                borderRadius:
                    BorderRadius.circular(AppSpacing.radiusInput),
                border: Border.all(
                  color: _urgent ? AppColors.error : AppColors.border,
                ),
              ),
              child: SwitchListTile(
                value: _urgent,
                onChanged: (v) => setState(() => _urgent = v),
                title: Text(
                  'Priorité urgente',
                  style: AppTypography.label.copyWith(
                    color:
                        _urgent ? AppColors.error : AppColors.textPrimary,
                  ),
                ),
                secondary: Icon(
                  LucideIcons.alertTriangle,
                  color:
                      _urgent ? AppColors.error : AppColors.textMuted,
                ),
                activeThumbColor: AppColors.error,
              ),
            ),

            const SizedBox(height: 24),

            // Save button
            SizedBox(
              height: 52,
              child: ElevatedButton(
                onPressed: _isSaving ? null : _save,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: _isSaving
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : Text(
                        _isEditMode
                            ? 'Enregistrer les modifications'
                            : 'Ajouter le véhicule',
                        style: const TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 15),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  const _InfoRow(
      {required this.label, required this.value, required this.icon});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(AppSpacing.radiusInput),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          Icon(icon, size: 18, color: AppColors.textMuted),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label,
                  style: AppTypography.caption
                      .copyWith(color: AppColors.textSecondary)),
              Text(value,
                  style: AppTypography.mono15
                      .copyWith(color: AppColors.textPrimary)),
            ],
          ),
        ],
      ),
    );
  }
}
