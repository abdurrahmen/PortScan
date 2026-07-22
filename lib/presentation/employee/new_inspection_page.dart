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
import '../../core/services/gemini_service.dart';
import '../../data/models.dart';
import '../../data/repositories/inspection_repository.dart';
import '../../data/repositories/reserve_repository.dart';
import '../../data/repositories/category_repository.dart';
import '../../data/repositories/vessel_repository.dart';
import '../../data/repositories/repository_helpers.dart';

/// New inspection page:
/// • VIN field with scan-to-OCR button (camera → Mistral → fills VIN)
/// • Multi-photo: pick many from gallery OR take multiple with camera
/// • Toggle: save as formal inspection OR add to reserve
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
  bool _saveAsReserve = false;
  bool _isSubmitting = false;
  bool _isScanningVin = false; // OCR in progress

  final List<Uint8List> _photos = [];
  final _picker = ImagePicker();
  final _gemini = GeminiService();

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

  // ── VIN Scan (camera → Gemini → extract) ────────────────────

  /// Returns the correct MIME type from a file path extension.
  String _mimeFromExtension(String path) {
    final ext = path.toLowerCase().split('.').last;
    switch (ext) {
      case 'png':  return 'image/png';
      case 'webp': return 'image/webp';
      case 'heic':
      case 'heif': return 'image/heic';
      default:     return 'image/jpeg';
    }
  }

  Future<void> _scanVin() async {
    try {
      final XFile? file = await _picker.pickImage(
        source: ImageSource.camera,
        maxWidth: 1920,
        maxHeight: 1920,
        imageQuality: 90,
      );
      if (file == null) return;

      setState(() => _isScanningVin = true);

      final bytes = await file.readAsBytes();
      final mime = _mimeFromExtension(file.path);

      // Single Gemini call for VIN extraction — improved prompt for physical plates.
      final vinText = await _gemini.extractVinFromImage(
        imageBytes: bytes,
        mimeType: mime,
      );

      // Extract 17-char VIN from the response using per-token scanning
      final vin = _extractVinFromText(vinText);

      if (vin != null) {
        setState(() => _vinCtrl.text = vin);
        if (mounted) {
          PSToast.show(context, message: 'VIN détecté : $vin');
        }
      } else {
        // Show partial Gemini response so the employee can read it manually
        final preview = vinText.trim();
        final previewShort = preview.length > 50 ? '${preview.substring(0, 50)}…' : preview;
        if (mounted) {
          PSToast.show(
            context,
            message: preview.isEmpty || preview == 'NOT_FOUND'
                ? 'Aucun VIN détecté — saisissez-le manuellement.'
                : 'Aucun VIN détecté — Gemini : $previewShort',
            type: PSToastType.info,
          );
        }
      }
    } catch (e) {
      if (mounted) {
        PSToast.show(context,
            message: 'Erreur scan VIN : $e', type: PSToastType.error);
      }
    } finally {
      if (mounted) setState(() => _isScanningVin = false);
    }
  }

  /// Extracts the first valid 17-char VIN from any text by scanning each
  /// whitespace-separated token independently (handles "VIN: XXXXX" prefixes,
  /// newlines, etc.).
  String? _extractVinFromText(String text) {
    if (text.trim().isEmpty || text.trim() == 'NOT_FOUND') return null;

    final upper = text.toUpperCase();
    final tokens = upper.split(RegExp(r'\s+'));

    // Pass 1: strict VIN — no I, O, Q
    final strict = RegExp(r'^[A-HJ-NPR-Z0-9]{17}$');
    for (final token in tokens) {
      // Strip common non-alphanumeric chars that might wrap the VIN
      final clean = token.replaceAll(RegExp(r'[^A-Z0-9]'), '');
      if (strict.hasMatch(clean)) return clean;
    }

    // Pass 2: relaxed — allow I/O/Q then substitute
    final relaxed = RegExp(r'^[A-Z0-9]{17}$');
    for (final token in tokens) {
      final clean = token.replaceAll(RegExp(r'[^A-Z0-9]'), '');
      if (relaxed.hasMatch(clean)) {
        return clean
            .replaceAll('O', '0')
            .replaceAll('I', '1')
            .replaceAll('Q', '0');
      }
    }

    // Pass 3: find any 17-char run in the full string (no word boundaries)
    final strictRun = RegExp(r'[A-HJ-NPR-Z0-9]{17}');
    final m = strictRun.firstMatch(upper);
    if (m != null) return m.group(0);

    final relaxedRun = RegExp(r'[A-Z0-9]{17}');
    final m2 = relaxedRun.firstMatch(upper);
    if (m2 != null) {
      return m2.group(0)!
          .replaceAll('O', '0')
          .replaceAll('I', '1')
          .replaceAll('Q', '0');
    }

    return null;
  }

  // ── Photos ────────────────────────────────────────────────

  /// Pick multiple photos from gallery at once.
  Future<void> _pickMultipleFromGallery() async {
    try {
      final List<XFile> files = await _picker.pickMultiImage(
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 85,
      );
      if (files.isEmpty) return;
      final newBytes = await Future.wait(files.map((f) => f.readAsBytes()));
      setState(() => _photos.addAll(newBytes));
    } catch (e) {
      if (mounted) {
        PSToast.show(context,
            message: 'Erreur galerie : $e', type: PSToastType.error);
      }
    }
  }

  /// Take photos with camera one by one — loop until user cancels.
  Future<void> _takeCameraPhotos() async {
    Navigator.pop(context); // close bottom sheet
    while (mounted) {
      try {
        final XFile? file = await _picker.pickImage(
          source: ImageSource.camera,
          maxWidth: 1600,
          maxHeight: 1600,
          imageQuality: 85,
        );
        if (file == null) break; // User cancelled — stop loop
        final bytes = await file.readAsBytes();
        if (mounted) setState(() => _photos.add(bytes));

        // Ask if user wants another photo
        if (mounted) {
          final another = await showDialog<bool>(
            context: context,
            builder: (ctx) => AlertDialog(
              title: const Text('Photo ajoutée'),
              content: Text(
                  '${_photos.length} photo(s) au total. Prendre une autre ?'),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: const Text('Non, terminer')),
                TextButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    child: const Text('Oui')),
              ],
            ),
          );
          if (another != true) break;
        }
      } catch (e) {
        if (mounted) {
          PSToast.show(context,
              message: 'Erreur caméra : $e', type: PSToastType.error);
        }
        break;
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
              title: const Text('Caméra (plusieurs photos)'),
              subtitle: const Text('Prendre plusieurs photos à la suite'),
              onTap: _takeCameraPhotos,
            ),
            ListTile(
              leading: const Icon(LucideIcons.images,
                  color: AppColors.textSecondary),
              title: const Text('Galerie (sélection multiple)'),
              subtitle: const Text('Choisir plusieurs photos d\'un coup'),
              onTap: () {
                Navigator.pop(context);
                _pickMultipleFromGallery();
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
      PSToast.show(context,
          message: 'Session expirée', type: PSToastType.error);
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
      final photoData = <String, List<int>>{};
      for (int i = 0; i < _photos.length; i++) {
        photoData['photo_$i'] = _photos[i];
      }

      if (_saveAsReserve) {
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
          notes:
              _notesCtrl.text.trim().isEmpty ? null : _notesCtrl.text.trim(),
        );
        if (!mounted) return;

        // Auto-match: check if this VIN already exists in vehicles table.
        // The DB trigger trg_vehicle_insert_match_reserve handles inserts,
        // but when adding to reserve we also run the RPC manually.
        bool matched = false;
        try {
          final result = await supabaseClient.rpc(
            'match_reserve_on_import',
            params: {
              'p_company_id': session.companyId,
              'p_vins': [vin],
            },
          );
          final rows = result as List<dynamic>? ?? [];
          matched = rows.any((r) => r['matched'] == true);
        } catch (_) {
          // Non-fatal — the reserve row was saved; match will happen on next import
        }

        if (!mounted) return;
        PSToast.show(
          context,
          message: matched
              ? 'Correspondance trouvée ! Véhicule ajouté à la réserve ✓'
              : 'Véhicule ajouté à la réserve ✓',
          type: matched ? PSToastType.success : PSToastType.success,
        );
      } else {
        final inspRepo = ref.read(inspectionRepositoryProvider);
        if (inspRepo == null) throw Exception('Session expirée');
        await inspRepo.addInspection(
          vin: vin,
          vesselId: _selectedVesselId ?? widget.prefilledVehicle?.vesselId,
          type: VehicleType.recente,
          model: widget.prefilledVehicle?.model,
          km: int.tryParse(_kmCtrl.text.trim()),
          notes:
              _notesCtrl.text.trim().isEmpty ? null : _notesCtrl.text.trim(),
          photoData: photoData,
          memberId: session.memberId,
        );
        if (!mounted) return;
        PSToast.show(context, message: 'Inspection enregistrée ✓');
      }
      Navigator.of(context).pop();
    } catch (e) {
      if (mounted) {
        // Show the real error — strip the generic wrapper added by repositories
        final msg = e.toString().replaceFirst('Exception: ', '');
        PSToast.show(context, message: msg, type: PSToastType.error);
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  // ── Build ─────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final vesselsAsync = ref.watch(vesselsStreamProvider);
    final activeVessels = vesselsAsync.valueOrNull
            ?.where((v) => v.status == 'actif')
            .toList() ??
        [];

    return Stack(
      children: [
        Scaffold(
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
                  // ── VIN ──────────────────────────────────
                  PSInput(
                    controller: _vinCtrl,
                    label: 'Numéro de châssis (VIN)',
                    hint: 'Scanner ou saisir...',
                    isVin: true,
                    trailingIcon: _isScanningVin
                        ? null
                        : LucideIcons.scanLine,
                    suffixIcon: _isScanningVin
                        ? const Padding(
                            padding: EdgeInsets.all(12),
                            child: SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                  strokeWidth: 2),
                            ),
                          )
                        : null,
                    onTrailingTap: _isScanningVin ? null : _scanVin,
                    onChanged: (_) => setState(() {}),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Row(
                    children: [
                      Text('${_vinCtrl.text.trim().length}/17',
                          style: AppTypography.caption
                              .copyWith(color: AppColors.textSecondary)),
                      const SizedBox(width: 8),
                      if (_isScanningVin)
                        Text('Analyse Gemini en cours...',
                            style: AppTypography.caption
                                .copyWith(color: AppColors.primary)),
                    ],
                  ),

                  const SizedBox(height: AppSpacing.xl),

                  // ── Réserve toggle ───────────────────────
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
                      onChanged: (v) =>
                          setState(() => _saveAsReserve = v),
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
                            : 'Inspection formelle avec navire',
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

                  // ── Navire ───────────────────────────────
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
                        borderRadius: BorderRadius.circular(
                            AppSpacing.radiusInput),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<String>(
                          isExpanded: true,
                          value: _selectedVesselId,
                          hint: const Text('Sélectionner un navire'),
                          items: activeVessels
                              .map((v) => DropdownMenuItem(
                                  value: v.id,
                                  child: Text(v.name)))
                              .toList(),
                          onChanged: (v) =>
                              setState(() => _selectedVesselId = v),
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                  ],

                  // ── Km ───────────────────────────────────
                  PSInput(
                    controller: _kmCtrl,
                    label: 'Kilométrage (optionnel)',
                    hint: '0',
                    leadingIcon: LucideIcons.gauge,
                    keyboardType: TextInputType.number,
                  ),

                  const SizedBox(height: AppSpacing.xl),

                  // ── Photos ───────────────────────────────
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
                        height: 110,
                        decoration: BoxDecoration(
                          color: AppColors.surface,
                          borderRadius: BorderRadius.circular(
                              AppSpacing.radiusCard),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(LucideIcons.camera,
                                size: 32, color: AppColors.textMuted),
                            const SizedBox(height: 8),
                            Text(
                              'Appuyez pour ajouter des photos',
                              style: AppTypography.body13
                                  .copyWith(color: AppColors.textMuted),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Caméra ou galerie — plusieurs à la fois',
                              style: AppTypography.caption
                                  .copyWith(color: AppColors.textMuted),
                            ),
                          ],
                        ),
                      ),
                    )
                  else
                    SizedBox(
                      height: 110,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: _photos.length + 1,
                        separatorBuilder: (_, __) =>
                            const SizedBox(width: 8),
                        itemBuilder: (ctx, i) {
                          if (i == _photos.length) {
                            return GestureDetector(
                              onTap: _showPhotoSourcePicker,
                              child: Container(
                                width: 110,
                                decoration: BoxDecoration(
                                  color: AppColors.primarySubtle,
                                  borderRadius:
                                      BorderRadius.circular(8),
                                  border: Border.all(
                                      color: AppColors.primary
                                          .withOpacity(0.3)),
                                ),
                                child: const Icon(LucideIcons.plus,
                                    color: AppColors.primary),
                              ),
                            );
                          }
                          return Stack(
                            clipBehavior: Clip.none,
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: Image.memory(
                                  _photos[i],
                                  width: 110,
                                  height: 110,
                                  fit: BoxFit.cover,
                                ),
                              ),
                              Positioned(
                                top: -10,
                                right: -10,
                                child: GestureDetector(
                                  onTap: () => setState(
                                      () => _photos.removeAt(i)),
                                  behavior: HitTestBehavior.opaque,
                                  child: Container(
                                    width: 44,
                                    height: 44,
                                    alignment: Alignment.center,
                                    child: Container(
                                      padding: const EdgeInsets.all(4),
                                      decoration: const BoxDecoration(
                                        color: Colors.black54,
                                        shape: BoxShape.circle,
                                      ),
                                      child: const Icon(LucideIcons.x,
                                          size: 14,
                                          color: Colors.white),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                    ),

                  const SizedBox(height: AppSpacing.xl),

                  // ── Notes ────────────────────────────────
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
                    onPressed: _isSubmitting ? null : _submit,
                    isFullWidth: true,
                  ),

                  const SizedBox(height: AppSpacing.xl),
                ],
              ),
            ),
          ),
        ),

        // ── Full-screen saving overlay ────────────────────
        if (_isSubmitting)
          Container(
            color: Colors.black.withOpacity(0.35),
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: 32, vertical: 24),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.15),
                      blurRadius: 20,
                    )
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const CircularProgressIndicator(),
                    const SizedBox(height: 16),
                    Text(
                      _saveAsReserve
                          ? 'Ajout à la réserve...'
                          : 'Enregistrement...',
                      style: AppTypography.body14
                          .copyWith(color: AppColors.textPrimary),
                    ),
                    if (_photos.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          'Upload de ${_photos.length} photo(s)',
                          style: AppTypography.body12
                              .copyWith(color: AppColors.textSecondary),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}
