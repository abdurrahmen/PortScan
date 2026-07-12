import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../theme/app_typography.dart';

/// A smart Transitaire picker.
///
/// Shows a dropdown with all [existingTransiteurs] to choose from.
/// The last item is always **"＋ Ajouter un nouveau transitaire"** which
/// switches to an inline [TextField] so the user can type a custom name.
///
/// [value]      – currently selected / typed name (may be empty).
/// [onChanged]  – called whenever the selection changes.
/// [isRequired] – when true, colours the border orange when empty.
class TransiteurPicker extends StatefulWidget {
  final String value;
  final List<String> existingTransiteurs;
  final ValueChanged<String> onChanged;
  final bool isRequired;

  const TransiteurPicker({
    super.key,
    required this.value,
    required this.existingTransiteurs,
    required this.onChanged,
    this.isRequired = false,
  });

  @override
  State<TransiteurPicker> createState() => _TransiteurPickerState();
}

class _TransiteurPickerState extends State<TransiteurPicker> {
  static const _addNewSentinel = '__ADD_NEW__';

  late bool _isTypingNew;
  late final TextEditingController _ctrl;

  @override
  void initState() {
    super.initState();
    // If the current value isn't in the known list, start in "typing" mode
    // so the user can see/edit the custom value immediately.
    final knownList = widget.existingTransiteurs;
    _isTypingNew =
        widget.value.isNotEmpty && !knownList.contains(widget.value);
    _ctrl = TextEditingController(text: widget.value);
  }

  @override
  void didUpdateWidget(TransiteurPicker oldWidget) {
    super.didUpdateWidget(oldWidget);
    // If an external rebuild changes the value, keep ui in sync.
    if (widget.value != oldWidget.value && !_isTypingNew) {
      _ctrl.text = widget.value;
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  bool get _isEmpty => widget.value.trim().isEmpty;

  Color get _borderColor {
    if (widget.isRequired && _isEmpty) return AppColors.warning;
    return AppColors.border;
  }

  Widget _buildDropdown() {
    // Deduplicate and sort, excluding empty strings.
    final options = widget.existingTransiteurs
        .where((t) => t.isNotEmpty)
        .toSet()
        .toList()
      ..sort();

    // Determine what value to show in the dropdown.
    // If the current value is not in options, treat as "no selection".
    final dropdownValue =
        options.contains(widget.value) ? widget.value : null;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.base),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppSpacing.radiusInput),
        border: Border.all(color: _borderColor),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          isExpanded: true,
          value: dropdownValue,
          hint: Text(
            'Transitaire * (obligatoire)',
            style: AppTypography.body13.copyWith(
              color: widget.isRequired && _isEmpty
                  ? AppColors.warning
                  : AppColors.textMuted,
            ),
          ),
          items: [
            // Existing options
            ...options.map(
              (t) => DropdownMenuItem(
                value: t,
                child: Row(
                  children: [
                    Icon(LucideIcons.building2,
                        size: 14, color: AppColors.textMuted),
                    const SizedBox(width: 8),
                    Text(t,
                        style: AppTypography.body13
                            .copyWith(color: AppColors.textPrimary)),
                  ],
                ),
              ),
            ),
            // "Add new" option
            DropdownMenuItem(
              value: _addNewSentinel,
              child: Row(
                children: [
                  Icon(LucideIcons.plus,
                      size: 14, color: AppColors.primary),
                  const SizedBox(width: 8),
                  Text(
                    'Ajouter un nouveau transitaire',
                    style: AppTypography.body13
                        .copyWith(color: AppColors.primary),
                  ),
                ],
              ),
            ),
          ],
          onChanged: (selected) {
            if (selected == _addNewSentinel) {
              setState(() {
                _isTypingNew = true;
                _ctrl.text = '';
              });
              widget.onChanged('');
            } else if (selected != null) {
              widget.onChanged(selected);
            }
          },
        ),
      ),
    );
  }

  Widget _buildTextField() {
    return Row(
      children: [
        Expanded(
          child: TextField(
            autofocus: true,
            controller: _ctrl,
            style: AppTypography.body13
                .copyWith(color: AppColors.textPrimary),
            decoration: InputDecoration(
              hintText: 'Nom du transitaire',
              hintStyle: AppTypography.body13
                  .copyWith(color: AppColors.textMuted),
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(
                  horizontal: 10, vertical: 10),
              prefixIcon: Icon(LucideIcons.building2,
                  size: 14, color: AppColors.textMuted),
              border: OutlineInputBorder(
                borderRadius:
                    BorderRadius.circular(AppSpacing.radiusInput),
                borderSide: BorderSide(color: _borderColor),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius:
                    BorderRadius.circular(AppSpacing.radiusInput),
                borderSide: BorderSide(color: _borderColor),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius:
                    BorderRadius.circular(AppSpacing.radiusInput),
                borderSide:
                    const BorderSide(color: AppColors.primary, width: 1.5),
              ),
            ),
            onChanged: (val) => widget.onChanged(val.trim()),
          ),
        ),
        // Cancel — go back to dropdown if there are existing options
        if (widget.existingTransiteurs.isNotEmpty) ...[
          const SizedBox(width: 6),
          Tooltip(
            message: 'Choisir parmi les transitaires existants',
            child: IconButton(
              icon: Icon(LucideIcons.chevronsUpDown,
                  size: 18, color: AppColors.textMuted),
              onPressed: () {
                setState(() {
                  _isTypingNew = false;
                  _ctrl.text = '';
                });
                widget.onChanged('');
              },
            ),
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    // If there are no existing transiteurs at all, just show the text field.
    if (widget.existingTransiteurs.isEmpty || _isTypingNew) {
      return _buildTextField();
    }
    return _buildDropdown();
  }
}
