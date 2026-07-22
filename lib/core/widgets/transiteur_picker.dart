import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../theme/app_typography.dart';

/// A smart Transitaire selector typeahead.
///
/// Shows a live-filtering autocomplete field for transitaires.
/// Includes an external "+" floating button to add a new transitaire dynamically.
///
/// [value]              – currently selected / typed name.
/// [existingTransiteurs] – list of transitaire names currently in use.
/// [onChanged]          – callback when selection or text changes.
/// [isRequired]         – colors input border warning color when empty.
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
  late final TextEditingController _ctrl;
  final FocusNode _focusNode = FocusNode();
  final LayerLink _layerLink = LayerLink();
  final GlobalKey _textFieldKey = GlobalKey();
  OverlayEntry? _overlayEntry;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: widget.value);
    _focusNode.addListener(_onFocusChange);
  }

  @override
  void didUpdateWidget(TransiteurPicker oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.value != oldWidget.value && widget.value != _ctrl.text) {
      _ctrl.text = widget.value;
    }
  }

  @override
  void dispose() {
    _hideOverlay();
    _ctrl.dispose();
    _focusNode.removeListener(_onFocusChange);
    _focusNode.dispose();
    super.dispose();
  }

  void _onFocusChange() {
    if (_focusNode.hasFocus) {
      _showOverlay();
    } else {
      _hideOverlay();
    }
  }

  void _showOverlay() {
    _hideOverlay();
    if (!mounted) return;

    final overlayState = Overlay.of(context);
    _overlayEntry = OverlayEntry(
      builder: (context) {
        return Positioned(
          width: _getTextFieldWidth(),
          child: CompositedTransformFollower(
            link: _layerLink,
            showWhenUnlinked: false,
            targetAnchor: Alignment.bottomLeft,
            followerAnchor: Alignment.topLeft,
            offset: const Offset(0, 4),
            child: _buildOverlayContent(),
          ),
        );
      },
    );
    overlayState.insert(_overlayEntry!);
  }

  void _hideOverlay() {
    _overlayEntry?.remove();
    _overlayEntry = null;
  }

  double _getTextFieldWidth() {
    final renderBox = _textFieldKey.currentContext?.findRenderObject() as RenderBox?;
    return renderBox?.size.width ?? 280.0;
  }

  void _selectOption(String option) {
    _ctrl.text = option;
    widget.onChanged(option);
    _focusNode.unfocus();
    _hideOverlay();
  }

  void _onTextChanged(String text) {
    widget.onChanged(text.trim());
    if (_focusNode.hasFocus) {
      _overlayEntry?.markNeedsBuild();
    }
  }

  void _showAddDialog() {
    final addCtrl = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Nouveau transitaire'),
        content: TextField(
          controller: addCtrl,
          decoration: const InputDecoration(
            hintText: 'Nom du transitaire',
            border: OutlineInputBorder(),
          ),
          autofocus: true,
          textCapitalization: TextCapitalization.words,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Annuler'),
          ),
          TextButton(
            onPressed: () {
              final newName = addCtrl.text.trim();
              if (newName.isNotEmpty) {
                _ctrl.text = newName;
                widget.onChanged(newName);
                _focusNode.unfocus();
                _hideOverlay();
              }
              Navigator.pop(ctx);
            },
            child: const Text('Créer'),
          ),
        ],
      ),
    );
  }

  bool get _isEmpty => widget.value.trim().isEmpty;

  Color get _borderColor {
    if (widget.isRequired && _isEmpty) return AppColors.warning;
    return AppColors.border;
  }

  Widget _buildOverlayContent() {
    final query = _ctrl.text.toLowerCase().trim();
    final filtered = widget.existingTransiteurs
        .where((t) => t.isNotEmpty)
        .toSet()
        .toList()
      ..sort();

    final matching = filtered
        .where((t) => t.toLowerCase().contains(query))
        .toList();

    return Material(
      elevation: 4,
      borderRadius: BorderRadius.circular(8),
      color: AppColors.surface,
      child: Container(
        decoration: BoxDecoration(
          border: Border.all(color: AppColors.border),
          borderRadius: BorderRadius.circular(8),
        ),
        constraints: const BoxConstraints(maxHeight: 200),
        child: matching.isEmpty
            ? Padding(
                padding: const EdgeInsets.all(AppSpacing.base),
                child: Text(
                  'Aucun transitaire correspondant',
                  style: AppTypography.body13.copyWith(color: AppColors.textMuted),
                ),
              )
            : ListView.builder(
                padding: EdgeInsets.zero,
                shrinkWrap: true,
                itemCount: matching.length,
                itemBuilder: (context, index) {
                  final t = matching[index];
                  return ListTile(
                    dense: true,
                    leading: const Icon(LucideIcons.building2, size: 14, color: AppColors.textMuted),
                    title: Text(
                      t,
                      style: AppTypography.body13.copyWith(color: AppColors.textPrimary),
                    ),
                    onTap: () => _selectOption(t),
                  );
                },
              ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return CompositedTransformTarget(
      link: _layerLink,
      child: Row(
        children: [
          Expanded(
            child: TextField(
              key: _textFieldKey,
              controller: _ctrl,
              focusNode: _focusNode,
              onChanged: _onTextChanged,
              style: AppTypography.body13.copyWith(color: AppColors.textPrimary),
              decoration: InputDecoration(
                hintText: 'Transitaire ${widget.isRequired ? '*' : ''}',
                hintStyle: AppTypography.body13.copyWith(
                  color: widget.isRequired && _isEmpty
                      ? AppColors.warning
                      : AppColors.textMuted,
                ),
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(
                    horizontal: 10, vertical: 10),
                prefixIcon: const Icon(LucideIcons.building2,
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
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Container(
            height: 38,
            width: 38,
            decoration: BoxDecoration(
              color: AppColors.primary,
              borderRadius: BorderRadius.circular(AppSpacing.radiusInput),
            ),
            child: IconButton(
              padding: EdgeInsets.zero,
              icon: const Icon(LucideIcons.plus, color: Colors.white, size: 18),
              onPressed: _showAddDialog,
            ),
          ),
        ],
      ),
    );
  }
}
