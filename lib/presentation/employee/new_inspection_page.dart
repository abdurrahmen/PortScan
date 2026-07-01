import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/ps_app_bar.dart';
import '../../core/widgets/ps_button.dart';
import '../../core/widgets/ps_input.dart';
import '../../core/widgets/ps_toast.dart';
import '../../core/services/session_service.dart';
import '../../data/models.dart';
import '../../data/repositories/inspection_repository.dart';
import '../../data/repositories/reserve_repository.dart';
import '../../data/repositories/category_repository.dart';
import '../../data/repositories/vessel_repository.dart';

/// Simplified inspection page:
/// • No recente/ancienne toggle — just fill in VIN + vessel
/// • Take as many photos as needed, one after another
/// • Toggle to save as reserve instead of formal inspection
class NewInspectionPage extends ConsumerStatefulWidget {
  final Vehicle? prefilledVehicle;
  const NewInspectionPage({super.key, this.prefilledVehicle});

  @override
  ConsumerState<NewInspectionPage> createState() => _NewInspectionPageState();
}

class _NewInspectionPageState extends ConsumerState<NewInspectionPage> {
  late final _vinCtrl =
      TextEditingController(text: widget.prefilledVehicle?.vin ?? '');
  final _notesCtrl = TextEditingController();
  final _kmCtrl = TextEditingController();
  String? _selectedVesselId;
  bool _saveAsReserve = false; // Toggle: inspection vs reserve
  bool _isSubmitting = false;

  // Photos: list of raw bytes captured from camera/gallery
  final List<Uint8List> _photos = [];

  final _picker = ImagePicker();

  @override
  void initState() {
    super.initState();
    _selectedVesselId = widget.prefilledVehicle?.vesselId.isNotEmpty == true
        ? widget.prefilledVehicle!.vesselId
        : null;
  }

  @override
  void dispose() {
    _vinCtrl.dispose();
    _notesCtrl.dispose();
    _kmCtrl.dispose();
    super.dispose();
  }

  // ── Camera / Gallery ──────────────────────────────────────

  Future<void> _addPhoto({required bool fromCamera}) async {
    try {
      final XFile? file = await _picker.pickImage(
        source: fromCamera ? ImageSource.camera : ImageSource.gallery,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 85,
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      setState(() => _photos.add(bytes));
    } catch (e) {
      if (mounted) {
        PSToast.show(context,
            message: 'Impossible d\'accéder à la caméra: $e',
            type: PSToastType.error);
      }
    }
  }

  void _showPhotoSourcePicker() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => Container(
        decoration: const BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.only(
            topLeft: Radius.circular(16),
            topRight: Radius.circular(16),
          ),
        ),
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading:
                  const Icon(LucideIcons.camera, color: AppColors.primary),
              title: const Text('Prendre une photo'),
              onTap: () {
                Navigator.pop(context);
                _addPhoto(fromCamera: true);
              },
            ),
            ListTile(
              leading: const Icon(LucideIcons.image,
                  color: AppColors.textSecondary),
              title: const Text('Choisir depuis la galerie'),
              onTap: () {
                Navigator.pop(context);
                _addPhoto(fromCamera: false);
              },
            ),
          ],
        ),
      ),
    );
  }

  // ── Submit ────────────────────────────────────────────────

  Future<void> _submit() async {
    final session = ref.read(sessionProvider);
    if (session == null || session.memberId.isEmpty) {
      PSToast.show(context, message: 'Session expirée', type: PSToastType.error);
      return;
    }

    final vin = _vinCtrl.text.trim().toUpperCase();
    if (vin.length != 17) {
      PSToast.show(context,
          message: 'Le VIN doit comporter 17 caractères',
          type: PSToastType.error);
      return;
    }

    if (!_saveAsReserve &&
        (_selectedVesselId == null || _selectedVesselId!.isEmpty)) {
      PSToast.show(context,
          message: 'Sélectionnez un navire', type: PSToastType.error);
      return;
    }

    setState(() => _isSubmitting = true);

    try {
      // Build photo map: photo_0, photo_1, ...
      final photoData = <String, List<int>>{};
      for (int i = 0; i < _photos.length; i++) {
        photoData['photo_$i'] = _photos[i];
      }

      if (_saveAsReserve) {
        // Save to reserve_inspections
        final reserveRepo = ref.read(reserveRepositoryProvider);
        if (reserveRepo == null) throw Exception('Session expirée');
        final categories = ref.read(categoriesProvider).valueOrNull ?? [];
        final categoryId = categories.isNotEmpty ? categories.first.id : '';
        await reserveRepo.addReserveItem(
          vin: vin,
          model: widget.prefilledVehicle?.model,
          categoryId: categoryId,
          employeeId: session.memberId,
          employeeName: session.memberName,
          photoData: photoData,
          type: VehicleType.recente,
          km: int.tryParse(_kmCtrl.text.trim()),
          notes: _notesCtrl.text.trim().isEmpty ? null : _notesCtrl.text.trim(),
        );
        if (!mounted) return;
        PSToast.show(context, message: 'Véhicule ajouté à la réserve ✓');
      } else {
        // Save to inspections
        final inspRepo = ref.read(inspectionRepositoryProvider);
        if (inspRepo == null) throw Exception('Session expirée');
        await inspRepo.addInspection(
          vin: vin,
          vesselId: _selectedVesselId ?? widget.prefilledVehicle?.vesselId,
          type: VehicleType.recente,
          model: widget.prefilledVehicle?.model,
          km: int.tryParse(_kmCtrl.text.trim()),
          notes: _notesCtrl.text.trim().isEmpty ? null : _notesCtrl.text.trim(),
          photoData: photoData,
          memberId: session.memberId,
        );
        if (!mounted) return;
        PSToast.show(context, message: 'Inspection enregistrée ✓');
      }
      Navigator.of(context).pop();
    } catch (e) {
      if (mounted) {
        PSToast.show(context, message: e.toString(), type: PSToastType.error);
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  // ── Build ─────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final vesselsAsync = ref.watch(vesselsStreamProvider);
    final activeVessels =
        vesselsAsync.valueOrNull?.where((v) => v.status == 'actif').toList() ??
            [];

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: PSAppBar(
        title: 'Nouvelle inspection',
        showBack: true,
        onBack: () => Navigator.of(context).pop(),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // ── VIN ──────────────────────────────────────
              PSInput(
                controller: _vinCtrl,
                label: 'Numéro de châssis (VIN)',
                hint: 'Scanner ou saisir...',
                isVin: true,
                trailingIcon: LucideIcons.scanLine,
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: AppSpacing.sm),
              Text('${_vinCtrl.text.trim().length}/17',
                  style: AppTypography.caption
                      .copyWith(color: AppColors.textSecondary)),

              const SizedBox(height: AppSpacing.xl),

              // ── Réserve toggle ───────────────────────────
              Container(
                decoration: BoxDecoration(
                  color: _saveAsReserve
                      ? AppColors.primarySubtle
                      : AppColors.surface,
                  borderRadius:
                      BorderRadius.circular(AppSpacing.radiusInput),
                  border: Border.all(
                    color: _saveAsReserve
                        ? AppColors.primary
                        : AppColors.border,
                  ),
                ),
                child: SwitchListTile(
                  value: _saveAsReserve,
                  onChanged: (v) => setState(() => _saveAsReserve = v),
                  title: Text(
                    'Enregistrer dans la réserve',
                    style: AppTypography.label.copyWith(
                      color: _saveAsReserve
                          ? AppColors.primary
                          : AppColors.textPrimary,
                    ),
                  ),
                  subtitle: Text(
                    _saveAsReserve
                        ? 'Ce véhicule sera ajouté à Ma Réserve'
                        : 'Ce véhicule sera enregistré comme inspection',
                    style: AppTypography.body12
                        .copyWith(color: AppColors.textSecondary),
                  ),
                  activeColor: AppColors.primary,
                  secondary: Icon(
                    _saveAsReserve
                        ? LucideIcons.archive
                        : LucideIcons.clipboardCheck,
                    color: _saveAsReserve
                        ? AppColors.primary
                        : AppColors.textSecondary,
                  ),
                ),
              ),

              const SizedBox(height: AppSpacing.xl),

              // ── Navire (only for formal inspection) ──────
              if (!_saveAsReserve) ...[
                Text('Navire',
                    style: AppTypography.label
                        .copyWith(color: AppColors.textSecondary)),
                const SizedBox(height: AppSpacing.sm),
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.base),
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
                      items: activeVessels
                          .map((v) => DropdownMenuItem(
                              value: v.id, child: Text(v.name)))
                          .toList(),
                      onChanged: (v) =>
                          setState(() => _selectedVesselId = v),
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
              ],

              // ── Km ────────────────────────────────────────
              PSInput(
                controller: _kmCtrl,
                label: 'Kilométrage (optionnel)',
                hint: '0',
                leadingIcon: LucideIcons.gauge,
                keyboardType: TextInputType.number,
              ),

              const SizedBox(height: AppSpacing.xl),

              // ── Photos ────────────────────────────────────
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Photos (${_photos.length})',
                      style: AppTypography.label
                          .copyWith(color: AppColors.textSecondary)),
                  TextButton.icon(
                    onPressed: _showPhotoSourcePicker,
                    icon: const Icon(LucideIcons.camera, size: 18),
                    label: const Text('Ajouter'),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),

              if (_photos.isEmpty)
                GestureDetector(
                  onTap: _showPhotoSourcePicker,
                  child: Container(
                    height: 100,
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius:
                          BorderRadius.circular(AppSpacing.radiusCard),
                      border: Border.all(
                          color: AppColors.border,
                          style: BorderStyle.solid),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(LucideIcons.camera,
                            size: 32, color: AppColors.textMuted),
                        const SizedBox(height: 8),
                        Text('Appuyez pour ajouter des photos',
                            style: AppTypography.body13
                                .copyWith(color: AppColors.textMuted)),
                      ],
                    ),
                  ),
                )
              else
                SizedBox(
                  height: 100,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: _photos.length + 1,
                    separatorBuilder: (_, __) =>
                        const SizedBox(width: 8),
                    itemBuilder: (ctx, i) {
                      if (i == _photos.length) {
                        // Add more button
                        return GestureDetector(
                          onTap: _showPhotoSourcePicker,
                          child: Container(
                            width: 100,
                            decoration: BoxDecoration(
                              color: AppColors.primarySubtle,
                              borderRadius:
                                  BorderRadius.circular(8),
                              border: Border.all(
                                  color: AppColors.primary
                                      .withOpacity(0.3)),
                            ),
                            child: Icon(LucideIcons.plus,
                                color: AppColors.primary),
                          ),
                        );
                      }
                      // Photo thumbnail with delete
                      return Stack(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: Image.memory(
                              _photos[i],
                              width: 100,
                              height: 100,
                              fit: BoxFit.cover,
                            ),
                          ),
                          Positioned(
                            top: 4,
                            right: 4,
                            child: GestureDetector(
                              onTap: () =>
                                  setState(() => _photos.removeAt(i)),
                              child: Container(
                                padding: const EdgeInsets.all(3),
                                decoration: const BoxDecoration(
                                  color: Colors.black54,
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(LucideIcons.x,
                                    size: 14, color: Colors.white),
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),

              const SizedBox(height: AppSpacing.xl),

              // ── Notes ─────────────────────────────────────
              PSInput(
                controller: _notesCtrl,
                label: 'Observations (optionnel)',
                hint: 'Observations, état du véhicule...',
                maxLines: 3,
              ),

              const SizedBox(height: AppSpacing.xxxl),

              PSButton(
                label: _saveAsReserve
                    ? 'Ajouter à la réserve'
                    : 'Enregistrer l\'inspection',
                isLoading: _isSubmitting,
                onPressed: _submit,
                isFullWidth: true,
              ),

              const SizedBox(height: AppSpacing.xl),
            ],
          ),
        ),
      ),
    );
  }
}
