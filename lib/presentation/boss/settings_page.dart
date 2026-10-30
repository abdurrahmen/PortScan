import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/responsive/responsive_layout.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/ps_app_bar.dart';
import '../../core/widgets/ps_button.dart';
import '../../core/widgets/ps_card.dart';
import '../../core/widgets/ps_input.dart';
import '../../core/widgets/ps_vin_chip.dart';
import '../../core/services/session_service.dart';
import '../../features/pv/screens/model_specs_list_screen.dart';

class SettingsPage extends ConsumerStatefulWidget {
  const SettingsPage({super.key});

  @override
  ConsumerState<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends ConsumerState<SettingsPage> {
  final _geminiKeyCtrl = TextEditingController();
  bool _showGeminiKey = false;
  bool _isSavingKey = false;
  String? _keySaveMessage;

  @override
  void initState() {
    super.initState();
    _loadExistingKey();
  }

  @override
  void dispose() {
    _geminiKeyCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadExistingKey() async {
    try {
      final session = ref.read(sessionProvider);
      if (session == null || session.companyId.isEmpty) return;
      final supabase = Supabase.instance.client;
      final res = await supabase
          .from('companies')
          .select('gemini_api_key')
          .eq('id', session.companyId)
          .maybeSingle();
      final key = res?['gemini_api_key'] as String?;
      if (key != null && key.isNotEmpty && mounted) {
        // Show a masked placeholder so the boss knows a key is stored
        _geminiKeyCtrl.text = key;
      }
    } catch (_) {}
  }

  Future<void> _saveGeminiKey() async {
    final key = _geminiKeyCtrl.text.trim();
    if (key.isEmpty) return;

    setState(() {
      _isSavingKey = true;
      _keySaveMessage = null;
    });

    try {
      final session = ref.read(sessionProvider);
      if (session == null || session.companyId.isEmpty) {
        throw Exception('Session expirée.');
      }
      final supabase = Supabase.instance.client;
      await supabase
          .from('companies')
          .update({'gemini_api_key': key})
          .eq('id', session.companyId);

      if (mounted) {
        setState(() => _keySaveMessage = 'Clé enregistrée ✓');
      }
    } catch (e) {
      if (mounted) {
        setState(() => _keySaveMessage = 'Erreur : $e');
      }
    } finally {
      if (mounted) setState(() => _isSavingKey = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: const PSAppBar(title: 'Paramètres'),
      body: ResponsiveContent(
        maxWidth: 680,
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            // ── Entreprise ──────────────────────────────────────────────
            Text('ENTREPRISE',
                style: AppTypography.sectionHeader
                    .copyWith(color: AppColors.textSecondary)),
            const SizedBox(height: AppSpacing.sm),
            PSCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(session?.displayCompanyName ?? 'Mon entreprise',
                      style: AppTypography.heading18
                          .copyWith(color: AppColors.textPrimary)),
                  const SizedBox(height: AppSpacing.md),
                  Text('Code d\'invitation',
                      style: AppTypography.label
                          .copyWith(color: AppColors.textSecondary)),
                  const SizedBox(height: AppSpacing.sm),
                  Row(
                    children: [
                      PsVinChip(vin: session?.joinCode ?? '------'),
                      const Spacer(),
                      IconButton(
                        icon: const Icon(LucideIcons.copy, size: 20),
                        tooltip: 'Copier',
                        onPressed: () {
                          final code = session?.joinCode ?? '';
                          if (code.isNotEmpty) {
                            Clipboard.setData(ClipboardData(text: code));
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Code copié')),
                            );
                          }
                        },
                      ),
                      IconButton(
                        icon: const Icon(LucideIcons.share2, size: 20),
                        tooltip: 'Partager',
                        onPressed: () {
                          final code = session?.joinCode ?? '';
                          if (code.isNotEmpty) {
                            // ignore: deprecated_member_use
                            Share.share(
                                'Rejoignez mon entreprise sur PortScan avec le code : $code');
                          }
                        },
                      ),
                    ],
                  ),
                ],
              ),
            ),

            const SizedBox(height: AppSpacing.xl),

            // ── Clé API IA ──────────────────────────────────────────────
            Text('CLÉ API IA (GEMINI)',
                style: AppTypography.sectionHeader
                    .copyWith(color: AppColors.textSecondary)),
            const SizedBox(height: AppSpacing.sm),
            PSCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  PSInput(
                    controller: _geminiKeyCtrl,
                    label: 'Clé API Gemini (Google AI)',
                    hint: 'AIzaSy...',
                    leadingIcon: LucideIcons.key,
                    obscureText: !_showGeminiKey,
                    suffixIcon: IconButton(
                      icon: Icon(
                        _showGeminiKey ? LucideIcons.eyeOff : LucideIcons.eye,
                        size: 20,
                        color: AppColors.textMuted,
                      ),
                      onPressed: () =>
                          setState(() => _showGeminiKey = !_showGeminiKey),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    'Obtenez une clé gratuite sur aistudio.google.com — aucune carte bancaire requise.',
                    style: AppTypography.body12
                        .copyWith(color: AppColors.textSecondary),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Row(
                    children: [
                      Expanded(
                        child: PSButton(
                          label: 'Enregistrer',
                          isLoading: _isSavingKey,
                          onPressed: _saveGeminiKey,
                        ),
                      ),
                      const SizedBox(width: 12),
                      TextButton(
                        onPressed: () async {
                          final uri = Uri.parse('https://aistudio.google.com');
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text('Ouvrez : ${uri.toString()}'),
                            ),
                          );
                        },
                        child: Text('Obtenir une clé',
                            style: AppTypography.body12
                                .copyWith(color: AppColors.primary)),
                      ),
                    ],
                  ),
                  if (_keySaveMessage != null) ...[
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      _keySaveMessage!,
                      style: AppTypography.body13.copyWith(
                        color: _keySaveMessage!.contains('✓')
                            ? AppColors.success
                            : AppColors.error,
                      ),
                    ),
                  ],
                ],
              ),
            ),

            // ── Expertise & PV (Boss only) ──────────────────────────────
            if (session?.role == 'boss') ...[
              Text('EXPERTISE & PV',
                  style: AppTypography.sectionHeader
                      .copyWith(color: AppColors.textSecondary)),
              const SizedBox(height: AppSpacing.sm),
              PSCard(
                child: Column(
                  children: [
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(LucideIcons.fileSpreadsheet, color: AppColors.primary),
                      title: Text('Fiches modèles',
                          style: AppTypography.body14
                              .copyWith(color: AppColors.textPrimary, fontWeight: FontWeight.w600)),
                      subtitle: Text(
                        'Caractéristiques techniques réutilisables par modèle',
                        style: AppTypography.body12
                            .copyWith(color: AppColors.textSecondary),
                      ),
                      trailing: const Icon(LucideIcons.chevronRight,
                          size: 18, color: AppColors.textSecondary),
                      onTap: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const ModelSpecsListScreen(),
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.xl),
            ],

            // ── Compte ──────────────────────────────────────────────────
            Text('COMPTE',
                style: AppTypography.sectionHeader
                    .copyWith(color: AppColors.textSecondary)),
            const SizedBox(height: AppSpacing.sm),
            PSCard(
              child: Column(
                children: [
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(LucideIcons.userCheck, color: AppColors.primary),
                    title: Text('Changer d\'utilisateur',
                        style: AppTypography.body14
                            .copyWith(color: AppColors.primary)),
                    subtitle: Text(
                      'Revenir à la sélection de profil',
                      style: AppTypography.body12
                          .copyWith(color: AppColors.textSecondary),
                    ),
                    trailing: const Icon(LucideIcons.chevronRight,
                        size: 18, color: AppColors.primary),
                    onTap: () async {
                      await ref
                          .read(sessionProvider.notifier)
                          .switchProfile();
                      if (context.mounted) {
                        Navigator.of(context)
                            .pushReplacementNamed('/select-profile');
                      }
                    },
                  ),
                ],
              ),
            ),

            const SizedBox(height: AppSpacing.xl),

            // ── Apparence ───────────────────────────────────────────────
            Text('APPARENCE',
                style: AppTypography.sectionHeader
                    .copyWith(color: AppColors.textSecondary)),
            const SizedBox(height: AppSpacing.sm),
            PSCard(
              child: ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text('Langue',
                    style: AppTypography.body14
                        .copyWith(color: AppColors.textPrimary)),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('Français',
                        style: AppTypography.body14
                            .copyWith(color: AppColors.textSecondary)),
                    const Icon(LucideIcons.chevronRight, size: 20),
                  ],
                ),
              ),
            ),

            const SizedBox(height: AppSpacing.xl),

            // ── À propos ────────────────────────────────────────────────
            Text('À PROPOS',
                style: AppTypography.sectionHeader
                    .copyWith(color: AppColors.textSecondary)),
            const SizedBox(height: AppSpacing.sm),
            PSCard(
              child: Column(
                children: [
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('Version',
                        style: AppTypography.body14
                            .copyWith(color: AppColors.textPrimary)),
                    trailing: Text('2.1.0',
                        style: AppTypography.body14
                            .copyWith(color: AppColors.textSecondary)),
                  ),
                  const Divider(),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('Support',
                        style: AppTypography.body14
                            .copyWith(color: AppColors.primary)),
                    trailing: const Icon(LucideIcons.externalLink,
                        size: 16, color: AppColors.primary),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
