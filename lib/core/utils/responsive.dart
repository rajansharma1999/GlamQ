import 'package:flutter/material.dart';

/// Screen size breakpoints for GlamQ.
class ResponsiveBreakpoints {
  ResponsiveBreakpoints._();

  static const double mobileMax = 600;
  static const double tabletMax = 1024;
}

/// Helpful responsive extensions on [BuildContext].
extension ResponsiveContextExtensions on BuildContext {
  double get screenWidth => MediaQuery.sizeOf(this).width;
  double get screenHeight => MediaQuery.sizeOf(this).height;

  bool get isMobile => screenWidth < ResponsiveBreakpoints.mobileMax;
  bool get isTablet =>
      screenWidth >= ResponsiveBreakpoints.mobileMax &&
      screenWidth < ResponsiveBreakpoints.tabletMax;
  bool get isDesktop => screenWidth >= ResponsiveBreakpoints.tabletMax;
}

/// A container that centers and constrains width on wide screens (tablets & desktop web)
/// ensuring content does not stretch awkwardly on wide monitors.
class ResponsiveContainer extends StatelessWidget {
  final Widget child;
  final double maxWidth;
  final EdgeInsetsGeometry? padding;

  const ResponsiveContainer({
    super.key,
    required this.child,
    this.maxWidth = 640,
    this.padding,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: padding != null ? Padding(padding: padding!, child: child) : child,
      ),
    );
  }
}
