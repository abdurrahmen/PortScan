import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/responsive/responsive_layout.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/widgets/ps_app_bar.dart';
import '../../../core/widgets/ps_button.dart';
import '../../../core/widgets/ps_card.dart';
import '../../../core/widgets/ps_chip.dart';
import '../../../core/widgets/ps_input.dart';
import '../data/vehicle_model_spec_repository.dart';
import '../models/pv_fields.dart';
import '../models/vehicle_model_spec.dart';
import '../utils/pv_alias_utils.dart';

class ModelSpecFormScreen extends ConsumerStatefulWidget {
  final VehicleModelSpec? existingFiche;
  final String? initialName;
  final Map<String, String>? initialSpecs;

  const ModelSpecFormScreen({
    super.key,
    this.existingFiche,
    this.initialName,
    this.initialSpecs,
  });

  @override
  ConsumerState<ModelSpecFormScreen> createState() => _ModelSpecFormScreenState();
}

class _ModelSpecFormScreenState extends ConsumerState<ModelSpecFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  final Map<String, TextEditingController> _controllers = {};
  final List<String> _aliases = [];
  final TextEditingController _newAliasCtrl = TextEditingController();
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(
      text: widget.existingFiche?.name ?? widget.initialName ?? '',
    );

    if (widget.existingFiche != null) {
      _aliases.addAll(widget.existingFiche!.aliases);
    }

    final initialMap = widget.existingFiche?.specs ?? widget.initialSpecs ?? {};
    for (final field in kPvSpecFields) {
      _controllers[field.key] = TextEditingController(
        text: initialMap[field.key] ?? '',
      );
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _newAliasCtrl.dispose();
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _addAlias() {
    final text = _newAliasCtrl.text.trim();
    if (text.isEmpty) return;
    if (_aliases.any((a) => a.toLowerCase() == text.toLowerCase())) {
      _newAliasCtrl.clear();
      return;
    }
    setState(() {
      _aliases.add(text);
      _newAliasCtrl.clear();
    });
  }

  void _removeAlias(String alias) {
    setState(() {
      _aliases.remove(alias);
    });
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;

    final repo = ref.read(vehicleModelSpecRepositoryProvider);
    if (repo == null) return;

    setState(() => _isSaving = true);

    try {
      final specs = <String, String>{};
      for (final entry in _controllers.entries) {
        final val = normBlank(entry.value.text);
        if (val.isNotEmpty) {
          specs[entry.key] = val;
        }
      }

      if (widget.existingFiche != null) {
        await repo.update(
          id: widget.existingFiche!.id,
          name: _nameCtrl.text.trim(),
          specs: specs,
          aliases: _aliases,
        );
      } else {
        await repo.create(
          name: _nameCtrl.text.trim(),
          specs: specs,
          aliases: _aliases,
        );
      }

      if (mounted) {
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(widget.existingFiche != null
                ? 'Fiche modèle mise à jour.'
                : 'Fiche modèle enregistrée.'),
            backgroundColor: AppColors.success,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isSaving = false);
        final err = e.toString().toLowerCase();
        final msg = err.contains('unique') || err.contains('name')
            ? 'Une fiche portant ce nom existe déjà.'
            : 'Erreur lors de l\'enregistrement : $e';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(msg), backgroundColor: AppColors.error),
        );
      }
    }
  }

  Widget _buildSectionFields(PvSection section, bool isWide) {
    final sectionFields = kPvSpecFields.where((f) => f.section == section).toList();

    if (!isWide) {
      return Column(
        children: sectionFields.map((field) {
          return Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: PSTextField(
              controller: _controllers[field.key],
              label: field.label,
              hint: field.example.isNotEmpty ? 'Ex: ${field.example}' : null,
              onChanged: (_) {},
            ),
          );
        }).toList(),
      );
    }

    final rows = <Widget>[];
    for (int i = 0; i < sectionFields.length; i += 2) {
      final f1 = sectionFields[i];
      final f2 = (i + 1 < sectionFields.length) ? sectionFields[i + 1] : null;

      rows.add(
        Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.sm),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: PSTextField(
                  controller: _controllers[f1.key],
                  label: f1.label,
                  hint: f1.example.isNotEmpty ? 'Ex: ${f1.example}' : null,
                  onChanged: (_) {},
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: f2 != null
                    ? PSTextField(
                        controller: _controllers[f2.key],
                        label: f2.label,
                        hint: f2.example.isNotEmpty ? 'Ex: ${f2.example}' : null,
                        onChanged: (_) {},
                      )
                    : const SizedBox.shrink(),
              ),
            ],
          ),
        ),
      );
    }

    return Column(children: rows);
  }

  @override
  Widget build(BuildContext context) {
    final isEditing = widget.existingFiche != null;
    final isWide = MediaQuery.of(context).size.width >= 640;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: PSAppBar(
        title: isEditing ? 'Modifier la fiche' : 'Nouvelle fiche modèle',
      ),
      body: ResponsiveContent(
        maxWidth: 900,
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.all(AppSpacing.base),
            children: [
              // Notice banner
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.primarySubtle,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: AppColors.primaryLight),
                ),
                child: Row(
                  children: [
                    const Icon(LucideIcons.info, size: 18, color: AppColors.primary),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Un champ laissé vide s\'imprime « // » sur le PV officiel.',
                        style: AppTypography.body13.copyWith(color: AppColors.primaryDark),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.base),

              // Name of the fiche
              PSCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('IDENTIFICATION DE LA FICHE',
                        style: AppTypography.sectionHeader.copyWith(color: AppColors.textSecondary)),
                    const SizedBox(height: AppSpacing.sm),
                    PSTextField(
                      controller: _nameCtrl,
                      label: 'Nom de la fiche modèle *',
                      hint: 'Ex: KIA K5 2024',
                      validator: (val) {
                        if (val == null || val.trim().isEmpty) {
                          return 'Le nom de la fiche est obligatoire';
                        }
                        return null;
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.base),

              // 1. Identification section
              PSCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('1. IDENTIFICATION',
                        style: AppTypography.sectionHeader.copyWith(color: AppColors.textSecondary)),
                    const SizedBox(height: AppSpacing.md),
                    _buildSectionFields(PvSection.identification, isWide),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.base),

              // 2. Dimensions section
              PSCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('2. DIMENSIONS ET POIDS',
                        style: AppTypography.sectionHeader.copyWith(color: AppColors.textSecondary)),
                    const SizedBox(height: AppSpacing.md),
                    _buildSectionFields(PvSection.dimensions, isWide),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.base),

              // 3. Moteur section
              PSCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('3. MOTEUR',
                        style: AppTypography.sectionHeader.copyWith(color: AppColors.textSecondary)),
                    const SizedBox(height: AppSpacing.md),
                    _buildSectionFields(PvSection.moteur, isWide),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.base),

              // 4. Transmission section
              PSCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('4. TRANSMISSION',
                        style: AppTypography.sectionHeader.copyWith(color: AppColors.textSecondary)),
                    const SizedBox(height: AppSpacing.md),
                    _buildSectionFields(PvSection.transmission, isWide),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.base),

              // Alias management
              PSCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('ALIAS DU MODÈLE',
                        style: AppTypography.sectionHeader.copyWith(color: AppColors.textSecondary)),
                    const SizedBox(height: 4),
                    Text(
                      'Les chaînes de caractères qui déclenchent la sélection automatique de cette fiche lors de l\'import.',
                      style: AppTypography.body12.copyWith(color: AppColors.textSecondary),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    if (_aliases.isNotEmpty) ...[
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: _aliases.map((alias) {
                          return Chip(
                            label: Text(alias, style: AppTypography.body13),
                            backgroundColor: AppColors.surfaceSubtle,
                            deleteIcon: const Icon(LucideIcons.x, size: 14),
                            onDeleted: () => _removeAlias(alias),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                              side: const BorderSide(color: AppColors.border),
                            ),
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: AppSpacing.md),
                    ],
                    Row(
                      children: [
                        Expanded(
                          child: PSTextField(
                            controller: _newAliasCtrl,
                            hint: 'Ajouter un alias (ex: K5 GT-LINE)',
                            onChanged: (_) {},
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        IconButton.filled(
                          icon: const Icon(LucideIcons.plus, size: 18),
                          style: IconButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            foregroundColor: Colors.white,
                          ),
                          onPressed: _addAlias,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.xl),

              // Submit button
              PSButton(
                label: isEditing ? 'Enregistrer les modifications' : 'Créer la fiche',
                isLoading: _isSaving,
                onPressed: _save,
              ),
              const SizedBox(height: AppSpacing.xxl),
            ],
          ),
        ),
      ),
    );
  }
}
