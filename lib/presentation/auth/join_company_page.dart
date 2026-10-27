import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:toastification/toastification.dart';
import '../../core/responsive/responsive_layout.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/ps_app_bar.dart';
import '../../core/widgets/ps_button.dart';
import '../../core/widgets/ps_card.dart';
import '../../core/services/session_service.dart';

/// A4 — Join Company: single 6-char code input with paste support.
class JoinCompanyPage extends ConsumerStatefulWidget {
  const JoinCompanyPage({super.key});

  @override
  ConsumerState<JoinCompanyPage> createState() => _JoinCompanyPageState();
}

class _JoinCompanyPageState extends ConsumerState<JoinCompanyPage> {
  final _ctrl = TextEditingController();
  final _focus = FocusNode();
  bool _isLoading = false;

  @override
  void dispose() {
    _ctrl.dispose();
    _focus.dispose();
    super.dispose();
  }

  String get _code => _ctrl.text.trim().toUpperCase();

  Future<void> _joinCompany() async {
    final code = _code;
    if (code.length < 6) return;

    setState(() => _isLoading = true);

    try {
      final supabase = Supabase.instance.client;
      final response = await supabase
          .from('companies')
          .select('id, name')
          .eq('join_code', code)
          .maybeSingle();

      if (response == null) {
        throw AppException('Code d\'entreprise invalide. Veuillez réessayer.');
      }

      final companyId = response['id'] as String;
      await ref.read(sessionProvider.notifier).updateCompanyIdOnly(companyId, code);

      if (!mounted) return;
      Navigator.of(context).pushReplacementNamed('/select-profile');
    } catch (e) {
      toastification.show(
        context: context,
        title: const Text('Code invalide'),
        description: Text(
          e is AppException
              ? e.message
              : 'Une erreur s\'est produite. Vérifiez votre réseau.',
        ),
        type: ToastificationType.error,
        autoCloseDuration: const Duration(seconds: 4),
      );
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final codeLen = _code.length;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: const PSAppBar(title: 'Rejoindre une entreprise', showBack: true),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.xl),
        child: ResponsiveContent(
          maxWidth: 440,
          child: PSCard(
              child: Column(
                children: [
                  const SizedBox(height: AppSpacing.base),
                  Text(
                    'Entrez le code d\'entreprise',
                    style: AppTypography.heading20
                        .copyWith(color: AppColors.textPrimary),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    'Demandez ce code à votre responsable. Vous pouvez le coller directement.',
                    style: AppTypography.body14
                        .copyWith(color: AppColors.textSecondary),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: AppSpacing.xxl),

                  // Single input — supports paste, delete, autocomplete
                  TextField(
                    controller: _ctrl,
                    focusNode: _focus,
                    enabled: !_isLoading,
                    textAlign: TextAlign.center,
                    maxLength: 6,
                    textCapitalization: TextCapitalization.characters,
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp('[a-zA-Z0-9]')),
                      _UpperCaseFormatter(),
                    ],
                    style: AppTypography.heading28.copyWith(
                      color: AppColors.textPrimary,
                      letterSpacing: 8,
                    ),
                    decoration: InputDecoration(
                      counterText: '',
                      hintText: 'XXXXXX',
                      hintStyle: AppTypography.heading28.copyWith(
                        color: AppColors.textMuted,
                        letterSpacing: 8,
                      ),
                      border: OutlineInputBorder(
                        borderRadius:
                            BorderRadius.circular(AppSpacing.radiusInput),
                        borderSide: const BorderSide(color: AppColors.border),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius:
                            BorderRadius.circular(AppSpacing.radiusInput),
                        borderSide: const BorderSide(color: AppColors.border),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius:
                            BorderRadius.circular(AppSpacing.radiusInput),
                        borderSide: const BorderSide(
                            color: AppColors.primary, width: 2),
                      ),
                      filled: true,
                      fillColor: AppColors.surface,
                      contentPadding: const EdgeInsets.symmetric(
                          vertical: 18, horizontal: 16),
                    ),
                    onChanged: (_) => setState(() {}),
                    onSubmitted: (_) => _joinCompany(),
                  ),

                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    '$codeLen / 6',
                    style: AppTypography.caption
                        .copyWith(color: AppColors.textSecondary),
                  ),

                  const SizedBox(height: AppSpacing.xxl),
                  PSButton(
                    label: 'Continuer',
                    isLoading: _isLoading,
                    onPressed: _joinCompany,
                    isFullWidth: true,
                    isEnabled: codeLen == 6,
                  ),
                  const SizedBox(height: AppSpacing.base),
                ],
              ),
            ),
          ),
        ),
      );
  }
}

class _UpperCaseFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
      TextEditingValue oldValue, TextEditingValue newValue) {
    return newValue.copyWith(text: newValue.text.toUpperCase());
  }
}
