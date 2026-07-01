import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/ps_app_bar.dart';
import '../../core/widgets/ps_button.dart';
import '../../core/widgets/ps_input.dart';
import '../../core/utils/photo_placeholder.dart';
import '../../core/services/session_service.dart';
import '../../data/models.dart';
import '../../data/repositories/reserve_repository.dart';
import '../../data/repositories/category_repository.dart';

class PreCapturePage extends ConsumerStatefulWidget {
  final Vehicle? prefilledVehicle;
  const PreCapturePage({super.key, this.prefilledVehicle});

  @override
  ConsumerState<PreCapturePage> createState() => _PreCapturePageState();
}

class _PreCapturePageState extends ConsumerState<PreCapturePage> {
  late VehicleType _selectedType = widget.prefilledVehicle?.type ?? VehicleType.recente;
  late final _vinCtrl = TextEditingController(text: widget.prefilledVehicle?.vin ?? '');
  final _notesCtrl = TextEditingController();
  final _kmCtrl = TextEditingController();
  final Set<String> _takenPhotos = {};
  bool _isSubmitting = false;

  @override
  void dispose() {
    _vinCtrl.dispose();
    _notesCtrl.dispose();
    _kmCtrl.dispose();
    super.dispose();
  }

  List<String> get _photoLabels => _selectedType == VehicleType.recente
      ? ['Plaque', 'Châssis', 'Avant', 'Arrière']
      : ['Avant', 'Compteur km', 'Plaque', 'Châssis'];

  Future<void> _submit() async {
    final session = ref.read(sessionProvider);
    final repo = ref.read(reserveRepositoryProvider);
    if (session == null || session.memberId.isEmpty || repo == null) {
      _showError('Session expirée');
      return;
    }

    if (_selectedType == VehicleType.recente && _vinCtrl.text.trim().length != 17) {
      _showError('Le VIN doit comporter 17 caractères');
      return;
    }

    if (_takenPhotos.length < 4) {
      _showError('Les 4 photos sont obligatoires');
      return;
    }

    final categories = ref.read(categoriesProvider).valueOrNull ?? [];
    final categoryId = categories.isNotEmpty ? categories.first.id : '';

    setState(() => _isSubmitting = true);

    try {
      final photoData = <String, List<int>>{};
      for (final label in _takenPhotos) {
        photoData[photoLabelToKey(label)] = kPlaceholderJpegBytes;
      }

      await repo.addReserveItem(
        vin: _selectedType == VehicleType.recente ? _vinCtrl.text.trim().toUpperCase() : '',
        model: widget.prefilledVehicle?.model,
        categoryId: categoryId,
        employeeId: session.memberId,
        employeeName: session.memberName,
        photoData: photoData,
        type: _selectedType,
        km: _selectedType == VehicleType.ancienne ? int.tryParse(_kmCtrl.text.trim()) : null,
        notes: _notesCtrl.text.trim().isEmpty ? null : _notesCtrl.text.trim(),
      );

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Véhicule ajouté à votre réserve ✓'), backgroundColor: AppColors.success),
      );
      Navigator.pop(context);
    } catch (e) {
      _showError(e.toString());
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  void _showError(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), backgroundColor: AppColors.error),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: PSAppBar(
        title: 'Pré-capturer un véhicule',
        showBack: true,
        onBackOverride: () => Navigator.pop(context),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.base),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(AppSpacing.base),
              decoration: BoxDecoration(
                color: AppColors.primarySubtle,
                borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
              ),
              child: Row(
                children: [
                  const Icon(LucideIcons.archive, size: 20, color: AppColors.primary),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Text(
                      'Ce véhicule n\'est pas encore demandé. Il sera livré automatiquement si le patron en fait la demande.',
                      style: AppTypography.body13.copyWith(color: AppColors.textPrimary),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            Container(
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(AppSpacing.radiusInput),
                border: Border.all(color: AppColors.border),
              ),
              child: Row(
                children: [
                  _buildTypeOption(VehicleType.recente, 'Récente', LucideIcons.car),
                  _buildTypeOption(VehicleType.ancienne, 'Ancienne', LucideIcons.wrench),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.xl),
            if (_selectedType == VehicleType.recente) ...[
              PSInput(
                controller: _vinCtrl,
                label: 'Code VIN (17 caractères)',
                hint: 'Entrez le VIN...',
                maxLength: 17,
                style: AppTypography.mono15,
                onChanged: (_) => setState(() {}),
              ),
              if (_vinCtrl.text.length == 17)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Row(
                    children: [
                      const Icon(LucideIcons.checkCircle2, size: 16, color: AppColors.success),
                      const SizedBox(width: 6),
                      Text('Prêt à capturer', style: AppTypography.body13.copyWith(color: AppColors.success)),
                    ],
                  ),
                ),
              const SizedBox(height: AppSpacing.lg),
            ] else ...[
              PSInput(
                controller: _kmCtrl,
                label: 'Kilométrage',
                hint: '0',
                keyboardType: TextInputType.number,
                prefixIcon: const Icon(LucideIcons.gauge, size: 20),
              ),
              const SizedBox(height: AppSpacing.lg),
            ],
            _buildPhotoGrid(),
            const SizedBox(height: AppSpacing.lg),
            PSInput(
              controller: _notesCtrl,
              label: 'Observations',
              hint: 'État du véhicule, dommages...',
              maxLines: 3,
            ),
            const SizedBox(height: AppSpacing.xxl),
            PSButton(
              label: 'Ajouter à ma réserve',
              isFullWidth: true,
              isLoading: _isSubmitting,
              onPressed: _submit,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTypeOption(VehicleType type, String label, IconData icon) {
    final isSelected = _selectedType == type;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() {
          _selectedType = type;
          _takenPhotos.clear();
        }),
        child: Container(
          height: 48,
          decoration: BoxDecoration(
            color: isSelected ? AppColors.primaryLight : Colors.transparent,
            borderRadius: BorderRadius.circular(AppSpacing.radiusInput - 1),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 20, color: isSelected ? AppColors.primary : AppColors.textSecondary),
              const SizedBox(width: 8),
              Text(label, style: AppTypography.label.copyWith(color: isSelected ? AppColors.primary : AppColors.textSecondary)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPhotoGrid() {
    final icons = [LucideIcons.hash, LucideIcons.idCard, LucideIcons.arrowUp, LucideIcons.arrowDown];

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisSpacing: 12,
        crossAxisSpacing: 12,
        childAspectRatio: 1.2,
      ),
      itemCount: _photoLabels.length,
      itemBuilder: (context, i) {
        final label = _photoLabels[i];
        final isTaken = _takenPhotos.contains(label);
        return GestureDetector(
          onTap: () => setState(() {
            if (isTaken) {
              _takenPhotos.remove(label);
            } else {
              _takenPhotos.add(label);
            }
          }),
          child: Container(
            decoration: BoxDecoration(
              color: isTaken ? AppColors.primaryLight.withOpacity(0.5) : AppColors.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: isTaken ? AppColors.primary : AppColors.border),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(isTaken ? LucideIcons.image : icons[i % icons.length], size: 24, color: isTaken ? AppColors.primary : AppColors.textMuted),
                const SizedBox(height: 8),
                Text(label, style: AppTypography.body12.copyWith(color: isTaken ? AppColors.primary : AppColors.textSecondary)),
              ],
            ),
          ),
        );
      },
    );
  }
}
