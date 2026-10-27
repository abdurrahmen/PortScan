import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/responsive/responsive_layout.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/services/session_service.dart';
import '../../data/repositories/member_repository.dart';
import '../../data/models.dart';

/// A6 — Enter PIN: avatar + dots + numeric keypad + shake animation.
class PinEntryPage extends ConsumerStatefulWidget {
  const PinEntryPage({super.key});

  @override
  ConsumerState<PinEntryPage> createState() => _PinEntryPageState();
}

class _PinEntryPageState extends ConsumerState<PinEntryPage> with SingleTickerProviderStateMixin {
  final FocusNode _focusNode = FocusNode();
  String _pin = '';
  bool _error = false;
  bool _isLoading = false;
  late AnimationController _shakeController;
  late Animation<double> _shakeAnimation;

  Member? _member;
  String _nextRoute = '/boss';

  @override
  void initState() {
    super.initState();
    _shakeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    );
    _shakeAnimation = Tween<double>(begin: 0, end: 1).animate(
      CurvedAnimation(parent: _shakeController, curve: Curves.elasticIn),
    );
    _shakeController.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        _shakeController.reset();
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final args = ModalRoute.of(context)?.settings.arguments;
    if (args is Map) {
      _member = args['member'] as Member?;
      _nextRoute = args['nextRoute'] as String? ?? '/boss';
    }
  }

  @override
  void dispose() {
    _focusNode.dispose();
    _shakeController.dispose();
    super.dispose();
  }

  void _handleKeyEvent(KeyEvent event) {
    if (event is! KeyDownEvent) return;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.backspace || key == LogicalKeyboardKey.delete) {
      _onKeyTap('delete');
    } else if (event.character != null && RegExp(r'^[0-9]$').hasMatch(event.character!)) {
      _onKeyTap(event.character!);
    }
  }

  void _onKeyTap(String key) {
    if (_isLoading) return;

    if (key == 'delete') {
      if (_pin.isNotEmpty) {
        setState(() {
          _pin = _pin.substring(0, _pin.length - 1);
          _error = false;
        });
      }
      return;
    }

    if (_pin.length >= 4) return;

    setState(() {
      _pin += key;
      _error = false;
    });

    if (_pin.length == 4) {
      _verifyPin();
    }
  }

  Future<void> _verifyPin() async {
    final member = _member;
    if (member == null) return;

    setState(() => _isLoading = true);

    try {
      final repo = ref.read(memberRepositoryProvider);
      if (repo == null) throw AppException('Session expirée. Veuillez vous reconnecter.');
      final valid = await repo.verifyPin(member.id, _pin);
      
      if (!mounted) return;

      if (valid) {
        final currentSession = ref.read(sessionProvider);
        if (currentSession != null) {
          await ref.read(sessionProvider.notifier).setSession(AppSession(
            companyId: currentSession.companyId,
            memberId: member.id,
            role: member.role == UserRole.boss ? 'boss' : 'employee',
            name: member.name,
            joinCode: currentSession.joinCode,
          ));
        }

        if (mounted) {
          Navigator.of(context).pushReplacementNamed(_nextRoute);
        }
      } else {
        setState(() {
          _error = true;
          _pin = '';
        });
        _shakeController.forward();
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = true;
          _pin = '';
        });
        _shakeController.forward();
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final member = _member;
    final bgColor = member != null
        ? AppColors.getCategoryBg(member.avatarColorIndex)
        : AppColors.primaryLight;
    final textColor = member != null
        ? AppColors.getCategoryText(member.avatarColorIndex)
        : AppColors.primary;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: KeyboardListener(
          focusNode: _focusNode,
          autofocus: true,
          onKeyEvent: _handleKeyEvent,
          child: SingleChildScrollView(
            child: ResponsiveContent(
              maxWidth: 420,
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: AppSpacing.base),
              child: Column(
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: IconButton(
                      icon: const Icon(Icons.arrow_back_ios_new, size: 20),
                      mouseCursor: SystemMouseCursors.click,
                      tooltip: 'Retour aux profils',
                      onPressed: () => Navigator.of(context).pushReplacementNamed('/select-profile'),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xl),
                  // Avatar
                  Container(
                    width: 80,
                    height: 80,
                    decoration: BoxDecoration(
                      color: bgColor,
                      shape: BoxShape.circle,
                    ),
                    child: Center(
                      child: Text(
                        member?.initials ?? '??',
                        style: AppTypography.heading24.copyWith(color: textColor),
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Text(
                    member?.name ?? 'Utilisateur',
                    style: AppTypography.heading18.copyWith(color: AppColors.textPrimary),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: AppSpacing.xxl),
                  // PIN dots
                  AnimatedBuilder(
                    animation: _shakeAnimation,
                    builder: (context, child) {
                      final offset = _shakeAnimation.value * 12 *
                          ((_shakeController.value * 6).toInt().isEven ? 1 : -1);
                      return Transform.translate(
                        offset: Offset(offset, 0),
                        child: child,
                      );
                    },
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: List.generate(4, (i) {
                        final filled = i < _pin.length;
                        return Container(
                          width: 16,
                          height: 16,
                          margin: EdgeInsets.only(right: i < 3 ? 16 : 0),
                          decoration: BoxDecoration(
                            color: _error
                                ? AppColors.error
                                : filled
                                    ? AppColors.primary
                                    : Colors.transparent,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: _error
                                  ? AppColors.error
                                  : filled
                                      ? AppColors.primary
                                      : AppColors.border,
                              width: 2,
                            ),
                          ),
                        );
                      }),
                    ),
                  ),
                  if (_error) ...[
                    const SizedBox(height: AppSpacing.md),
                    Text(
                      'Code incorrect',
                      style: AppTypography.body13.copyWith(color: AppColors.error),
                    ),
                  ] else ...[
                    const SizedBox(height: AppSpacing.md),
                    Text(
                      'Entrez votre code PIN à 4 chiffres',
                      style: AppTypography.caption.copyWith(color: AppColors.textSecondary),
                    ),
                  ],
                  const SizedBox(height: AppSpacing.xxl),
                  // Keypad
                  _buildKeypad(),
                  const SizedBox(height: AppSpacing.xl),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildKeypad() {
    final keys = [
      ['1', '2', '3'],
      ['4', '5', '6'],
      ['7', '8', '9'],
      ['', '0', 'delete'],
    ];

    return Column(
      children: keys.map((row) {
        return Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.md),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: row.map((key) {
              if (key.isEmpty) {
                return const SizedBox(width: 76, height: 64);
              }
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: _KeypadButton(
                  label: key,
                  onTap: () => _onKeyTap(key),
                ),
              );
            }).toList(),
          ),
        );
      }).toList(),
    );
  }
}

class _KeypadButton extends StatelessWidget {
  const _KeypadButton({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDelete = label == 'delete';

    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(AppSpacing.radiusInput),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppSpacing.radiusInput),
        hoverColor: AppColors.primarySubtle.withValues(alpha: 0.5),
        mouseCursor: SystemMouseCursors.click,
        child: Container(
          width: 64,
          height: 64,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppSpacing.radiusInput),
            border: Border.all(color: AppColors.border),
          ),
          child: Center(
            child: isDelete
                ? const Icon(Icons.backspace_outlined, size: 22, color: AppColors.textSecondary)
                : Text(
                    label,
                    style: AppTypography.heading20.copyWith(color: AppColors.textPrimary),
                  ),
          ),
        ),
      ),
    );
  }
}
