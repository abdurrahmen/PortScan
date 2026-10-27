import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';

/// White card with border, 12px radius, 16px padding (spec §8).
class PSCard extends StatelessWidget {
  const PSCard({
    super.key,
    required this.child,
    this.padding,
    this.onTap,
    this.color,
    this.backgroundColor,
  });

  final Widget child;
  final EdgeInsetsGeometry? padding;
  final VoidCallback? onTap;
  final Color? color;
  final Color? backgroundColor;

  @override
  Widget build(BuildContext context) {
    final card = Container(
      padding: padding ?? const EdgeInsets.all(AppSpacing.base),
      decoration: BoxDecoration(
        color: backgroundColor ?? color ?? AppColors.surface,
        borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
        border: Border.all(color: AppColors.border),
      ),
      child: child,
    );

    if (onTap != null) {
      return Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
          hoverColor: AppColors.primarySubtle.withValues(alpha: 0.5),
          mouseCursor: SystemMouseCursors.click,
          child: card,
        ),
      );
    }

    return card;
  }
}
