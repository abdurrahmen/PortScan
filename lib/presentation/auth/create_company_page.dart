import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:toastification/toastification.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/ps_app_bar.dart';
import '../../core/widgets/ps_button.dart';
import '../../core/widgets/ps_card.dart';
import '../../core/widgets/ps_input.dart';
import '../../core/services/session_service.dart';

/// A3 — Create Company: company name, your name, PIN setup.
class CreateCompanyPage extends ConsumerStatefulWidget {
  const CreateCompanyPage({super.key});

  @override
  ConsumerState<CreateCompanyPage> createState() => _CreateCompanyPageState();
}

class _CreateCompanyPageState extends ConsumerState<CreateCompanyPage> {
  final _companyCtrl = TextEditingController();
  final _nameCtrl = TextEditingController();
  final List<TextEditingController> _pinCtrls = List.generate(4, (_) => TextEditingController());
  final List<TextEditingController> _confirmCtrls = List.generate(4, (_) => TextEditingController());
  final List<FocusNode> _pinFocusNodes = List.generate(4, (_) => FocusNode());
  final List<FocusNode> _confirmFocusNodes = List.generate(4, (_) => FocusNode());
  bool _isLoading = false;

  @override
  void dispose() {
    _companyCtrl.dispose();
    _nameCtrl.dispose();
    for (final c in _pinCtrls) { c.dispose(); }
    for (final c in _confirmCtrls) { c.dispose(); }
    for (final f in _pinFocusNodes) { f.dispose(); }
    for (final f in _confirmFocusNodes) { f.dispose(); }
    super.dispose();
  }

  Future<void> _createCompany() async {
    final companyName = _companyCtrl.text.trim();
    final bossName = _nameCtrl.text.trim();
    final pin = _pinCtrls.map((c) => c.text).join();
    final confirm = _confirmCtrls.map((c) => c.text).join();

    if (companyName.isEmpty || bossName.isEmpty) {
      toastification.show(
        context: context,
        title: const Text('Erreur'),
        description: const Text('Veuillez remplir tous les champs.'),
        type: ToastificationType.error,
        autoCloseDuration: const Duration(seconds: 4),
      );
      return;
    }

    if (pin.length < 4 || confirm.length < 4) {
      toastification.show(
        context: context,
        title: const Text('Erreur'),
        description: const Text('Le code PIN doit comporter 4 chiffres.'),
        type: ToastificationType.error,
        autoCloseDuration: const Duration(seconds: 4),
      );
      return;
    }

    if (pin != confirm) {
      toastification.show(
        context: context,
        title: const Text('Erreur'),
        description: const Text('Les codes PIN ne correspondent pas.'),
        type: ToastificationType.error,
        autoCloseDuration: const Duration(seconds: 4),
      );
      return;
    }

    setState(() => _isLoading = true);

    try {
      final supabase = Supabase.instance.client;
      final List<dynamic> response = await supabase.rpc('create_company_with_boss', params: {
        'p_company_name': companyName,
        'p_boss_name': bossName,
        'p_pin': pin,
      });

      if (response.isEmpty) {
        throw Exception('Une erreur est survenue lors de la création.');
      }

      final res = response.first as Map<String, dynamic>;
      final companyId = res['company_id'] as String;
      final memberId = res['member_id'] as String;
      final joinCode = res['join_code'] as String;

      await ref.read(sessionProvider.notifier).setSession(AppSession(
        companyId: companyId,
        memberId: memberId,
        role: 'boss',
        name: bossName,
        companyName: companyName,
        joinCode: joinCode,
      ));

      if (!mounted) return;

      // Show join code to boss in a dialog
      await showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) => AlertDialog(
          backgroundColor: AppColors.surface,
          title: Text('Entreprise créée !', style: AppTypography.heading20.copyWith(color: AppColors.textPrimary)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Partagez ce code avec vos employés pour qu\'ils rejoignent l\'entreprise :',
                style: AppTypography.body14.copyWith(color: AppColors.textSecondary),
              ),
              const SizedBox(height: AppSpacing.lg),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(AppSpacing.md),
                decoration: BoxDecoration(
                  color: AppColors.background,
                  borderRadius: BorderRadius.circular(AppSpacing.radiusInput),
                  border: Border.all(color: AppColors.border),
                ),
                child: Center(
                  child: SelectableText(
                    joinCode,
                    style: AppTypography.heading28.copyWith(
                      color: AppColors.primary,
                      letterSpacing: 2,
                    ),
                  ),
                ),
              ),
            ],
          ),
          actions: [
            PSButton(
              label: 'Continuer vers le tableau de bord',
              onPressed: () => Navigator.of(context).pop(),
              isFullWidth: true,
            ),
          ],
        ),
      );

      if (!mounted) return;
      Navigator.of(context).pushReplacementNamed('/boss');

    } catch (e) {
      toastification.show(
        context: context,
        title: const Text('Erreur de création'),
        description: Text(e is AppException ? e.message : 'Impossible de créer l\'entreprise. Vérifiez votre connexion.'),
        type: ToastificationType.error,
        autoCloseDuration: const Duration(seconds: 5),
      );
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: const PSAppBar(title: 'Créer mon entreprise', showBack: true),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: PSCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  PSInput(
                    controller: _companyCtrl,
                    label: 'Nom de l\'entreprise',
                    hint: 'Ex: PortLog Algérie',
                    enabled: !_isLoading,
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  PSInput(
                    controller: _nameCtrl,
                    label: 'Votre nom',
                    hint: 'Prénom et nom',
                    enabled: !_isLoading,
                  ),
                  const SizedBox(height: AppSpacing.xl),
                  Text('Code PIN', style: AppTypography.label.copyWith(color: AppColors.textSecondary)),
                  const SizedBox(height: AppSpacing.sm),
                  _buildPinRow(_pinCtrls, _pinFocusNodes),
                  const SizedBox(height: AppSpacing.base),
                  Text('Confirmer le code PIN', style: AppTypography.label.copyWith(color: AppColors.textSecondary)),
                  const SizedBox(height: AppSpacing.sm),
                  _buildPinRow(_confirmCtrls, _confirmFocusNodes),
                  const SizedBox(height: AppSpacing.xxl),
                  PSButton(
                    label: 'Créer',
                    isLoading: _isLoading,
                    onPressed: _createCompany,
                    isFullWidth: true,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPinRow(List<TextEditingController> controllers, List<FocusNode> focusNodes) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: List.generate(4, (i) {
        return Container(
          width: 56,
          height: 56,
          margin: EdgeInsets.only(right: i < 3 ? AppSpacing.md : 0),
          child: TextField(
            controller: controllers[i],
            focusNode: focusNodes[i],
            obscureText: true,
            textAlign: TextAlign.center,
            maxLength: 1,
            keyboardType: TextInputType.number,
            style: AppTypography.heading20.copyWith(color: AppColors.textPrimary),
            decoration: InputDecoration(
              counterText: '',
              contentPadding: EdgeInsets.zero,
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
                borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
              ),
              filled: true,
              fillColor: AppColors.surface,
            ),
            onChanged: (val) {
              if (val.isNotEmpty && i < 3) {
                focusNodes[i + 1].requestFocus();
              } else if (val.isEmpty && i > 0) {
                focusNodes[i - 1].requestFocus();
              }
            },
          ),
        );
      }),
    );
  }
}
