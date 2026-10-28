import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../theme/app_typography.dart';
import '../responsive/responsive_layout.dart';

/// Bottom sheet for adding a new vessel ("Ajouter un navire").
/// Validates name (≥ 3 chars) and shows an "Abandonner ?" dialog on back.
class AddVesselSheet extends StatefulWidget {
  final void Function(String name) onAdd;

  const AddVesselSheet({super.key, required this.onAdd});

  /// Convenience method to show the sheet.
  static void show(BuildContext context, {required void Function(String name) onAdd}) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      constraints: const BoxConstraints(maxWidth: AppBreakpoints.sheetMaxWidth),
      backgroundColor: Colors.transparent,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
        child: AddVesselSheet(onAdd: onAdd),
      ),
    );
  }

  @override
  State<AddVesselSheet> createState() => _AddVesselSheetState();
}

class _AddVesselSheetState extends State<AddVesselSheet> {
  final _nameCtrl = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  bool _isDirty = false;

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  Future<bool> _confirmDiscard() async {
    if (!_isDirty) return true;
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Abandonner ?'),
        content: const Text('Le nom du navire sera perdu.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Continuer'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            child: const Text('Abandonner'),
          ),
        ],
      ),
    );
    return result ?? false;
  }

  void _submit() {
    if (_formKey.currentState!.validate()) {
      widget.onAdd(_nameCtrl.text.trim());
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        final shouldPop = await _confirmDiscard();
        if (shouldPop && context.mounted) {
          Navigator.of(context).pop();
        }
      },
      child: Container(
        decoration: const BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.only(
            topLeft: Radius.circular(20),
            topRight: Radius.circular(20),
          ),
        ),
        padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Drag handle
            Container(
              width: 32, height: 4,
              decoration: BoxDecoration(
                color: AppColors.border,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                const Icon(LucideIcons.ship, size: 20, color: AppColors.primary),
                const SizedBox(width: 8),
                Text('Ajouter un navire', style: AppTypography.heading18.copyWith(color: AppColors.textPrimary)),
                const Spacer(),
                IconButton(
                  icon: const Icon(LucideIcons.x, size: 20),
                  onPressed: () async {
                    final shouldPop = await _confirmDiscard();
                    if (shouldPop && context.mounted) Navigator.of(context).pop();
                  },
                ),
              ],
            ),
            const SizedBox(height: 20),
            Form(
              key: _formKey,
              child: TextFormField(
                controller: _nameCtrl,
                autofocus: true,
                onChanged: (v) => setState(() => _isDirty = v.isNotEmpty),
                style: AppTypography.body16.copyWith(color: AppColors.textPrimary),
                decoration: InputDecoration(
                  hintText: 'Nom du navire (ex: MSC Fantasia)',
                  hintStyle: AppTypography.body16.copyWith(color: AppColors.textMuted),
                  prefixIcon: const Icon(LucideIcons.ship, size: 18, color: AppColors.textMuted),
                  filled: true,
                  fillColor: AppColors.background,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppSpacing.radiusInput),
                    borderSide: const BorderSide(color: AppColors.border),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppSpacing.radiusInput),
                    borderSide: const BorderSide(color: AppColors.border),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppSpacing.radiusInput),
                    borderSide: const BorderSide(color: AppColors.primary, width: 2),
                  ),
                ),
                validator: (v) {
                  if (v == null || v.trim().isEmpty) return 'Veuillez saisir un nom';
                  if (v.trim().length < 3) return 'Le nom doit contenir au moins 3 caractères';
                  return null;
                },
                onFieldSubmitted: (_) => _submit(),
              ),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _submit,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                icon: const Icon(LucideIcons.plus, size: 18),
                label: Text('Créer le navire', style: AppTypography.label.copyWith(color: Colors.white)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
