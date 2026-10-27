import 'package:flutter/material.dart';
import '../theme/app_spacing.dart';

/// Screen size category based on width breakpoints.
enum ResponsiveBreakpoint {
  mobile,
  tablet,
  desktop,
}

/// Responsive breakpoint constants and layout limits.
class AppBreakpoints {
  AppBreakpoints._();

  /// Mobile breakpoint (< 600px)
  static const double mobile = AppSpacing.breakpointMobile;

  /// Tablet breakpoint (600px - 1024px)
  static const double tablet = AppSpacing.breakpointTablet;

  /// Desktop breakpoint (> 1024px)
  static const double desktop = AppSpacing.breakpointDesktop;

  /// Maximum content width on desktop to prevent overstretched layouts
  static const double maxContentWidth = AppSpacing.maxContentWidth;

  /// Max width for dialogs on desktop
  static const double dialogMaxWidth = AppSpacing.dialogMaxWidth;

  /// Max width for modal sheets on desktop/tablet
  static const double sheetMaxWidth = AppSpacing.sheetMaxWidth;
}

/// Extension on [BuildContext] for responsive queries and values.
extension ResponsiveContext on BuildContext {
  /// Screen width
  double get screenWidth => MediaQuery.sizeOf(this).width;

  /// Screen height
  double get screenHeight => MediaQuery.sizeOf(this).height;

  /// Current screen breakpoint
  ResponsiveBreakpoint get breakpoint {
    final w = screenWidth;
    if (w < AppBreakpoints.mobile) return ResponsiveBreakpoint.mobile;
    if (w <= AppBreakpoints.tablet) return ResponsiveBreakpoint.tablet;
    return ResponsiveBreakpoint.desktop;
  }

  /// Whether current screen is mobile (< 600px)
  bool get isMobile => screenWidth < AppBreakpoints.mobile;

  /// Whether current screen is tablet (600px - 1024px)
  bool get isTablet {
    final w = screenWidth;
    return w >= AppBreakpoints.mobile && w <= AppBreakpoints.tablet;
  }

  /// Whether current screen is desktop (> 1024px)
  bool get isDesktop => screenWidth > AppBreakpoints.tablet;

  /// Convenience helper to pick a value based on the current breakpoint
  T responsiveValue<T>({
    required T mobile,
    T? tablet,
    T? desktop,
  }) {
    if (isDesktop && desktop != null) return desktop;
    if (isTablet && tablet != null) return tablet;
    return mobile;
  }
}

/// Builder widget that rebuilds whenever screen size crosses a breakpoint.
class ResponsiveBuilder extends StatelessWidget {
  const ResponsiveBuilder({
    super.key,
    required this.builder,
  });

  final Widget Function(BuildContext context, ResponsiveBreakpoint breakpoint) builder;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (ctx, constraints) {
        final w = constraints.maxWidth;
        final bp = w < AppBreakpoints.mobile
            ? ResponsiveBreakpoint.mobile
            : (w <= AppBreakpoints.tablet
                ? ResponsiveBreakpoint.tablet
                : ResponsiveBreakpoint.desktop);
        return builder(ctx, bp);
      },
    );
  }
}

/// Wraps page content to constrain its maximum width on PC/desktop screens
/// and center it with consistent horizontal breathing room.
class ResponsiveContent extends StatelessWidget {
  const ResponsiveContent({
    super.key,
    required this.child,
    this.maxWidth = AppBreakpoints.maxContentWidth,
    this.padding,
    this.center = true,
  });

  final Widget child;
  final double maxWidth;
  final EdgeInsetsGeometry? padding;
  final bool center;

  @override
  Widget build(BuildContext context) {
    final defaultPadding = EdgeInsets.symmetric(
      horizontal: context.responsiveValue(
        mobile: AppSpacing.base,
        tablet: AppSpacing.xl,
        desktop: AppSpacing.xxl,
      ),
    );

    Widget content = ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: Padding(
        padding: padding ?? defaultPadding,
        child: child,
      ),
    );

    if (center) {
      content = Align(
        alignment: Alignment.topCenter,
        child: content,
      );
    }

    return content;
  }
}

/// Multi-column grid that automatically selects column count by breakpoint.
class ResponsiveGrid extends StatelessWidget {
  const ResponsiveGrid({
    super.key,
    required this.children,
    this.mobileColumns = 1,
    this.tabletColumns = 2,
    this.desktopColumns = 3,
    this.spacing = AppSpacing.base,
    this.runSpacing = AppSpacing.base,
    this.childAspectRatio,
  });

  final List<Widget> children;
  final int mobileColumns;
  final int tabletColumns;
  final int desktopColumns;
  final double spacing;
  final double runSpacing;
  final double? childAspectRatio;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (ctx, constraints) {
        final w = constraints.maxWidth;
        final int columns = w < AppBreakpoints.mobile
            ? mobileColumns
            : (w <= AppBreakpoints.tablet ? tabletColumns : desktopColumns);

        if (columns <= 1) {
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (int i = 0; i < children.length; i++) ...[
                children[i],
                if (i < children.length - 1) SizedBox(height: runSpacing),
              ],
            ],
          );
        }

        final itemWidth = (w - (columns - 1) * spacing) / columns;

        return Wrap(
          spacing: spacing,
          runSpacing: runSpacing,
          children: children.map((child) {
            Widget item = SizedBox(
              width: itemWidth,
              child: child,
            );
            if (childAspectRatio != null) {
              item = SizedBox(
                width: itemWidth,
                height: itemWidth / childAspectRatio!,
                child: child,
              );
            }
            return item;
          }).toList(),
        );
      },
    );
  }
}

/// Dialog container with desktop max-width constraint and keyboard shortcuts.
class ResponsiveDialog extends StatelessWidget {
  const ResponsiveDialog({
    super.key,
    required this.child,
    this.maxWidth = AppBreakpoints.dialogMaxWidth,
    this.padding = const EdgeInsets.all(AppSpacing.xxl),
  });

  final Widget child;
  final double maxWidth;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: Material(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(AppSpacing.radiusModal),
          elevation: 4,
          child: Padding(
            padding: padding,
            child: child,
          ),
        ),
      ),
    );
  }
}
