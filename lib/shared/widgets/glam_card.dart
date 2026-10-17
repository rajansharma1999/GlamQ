import 'package:flutter/material.dart';
import '../../app/theme/app_colors.dart';
import '../../app/theme/app_radius.dart';
import '../../app/theme/app_spacing.dart';

/// Standard card container for GlamQ.
///
/// Features:
/// - Clean 1px border outline with zero excessive shadows
/// - Consistent rounded corners
/// - Built-in touch feedback if [onTap] is provided
class GlamCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;
  final VoidCallback? onTap;
  final Color? color;
  final Color? borderColor;
  final BorderRadius? borderRadius;
  final double? width;

  const GlamCard({
    super.key,
    required this.child,
    this.padding = AppSpacing.paddingAllMd,
    this.margin,
    this.onTap,
    this.color,
    this.borderColor,
    this.borderRadius,
    this.width = double.infinity,
  });

  @override
  Widget build(BuildContext context) {
    final effectiveRadius = borderRadius ?? AppRadius.borderLarge;
    final effectiveBorderColor = borderColor ?? AppColors.border;
    final effectiveColor = color ?? AppColors.surface;

    final content = Padding(
      padding: padding,
      child: child,
    );

    return Container(
      width: width,
      margin: margin,
      decoration: BoxDecoration(
        color: effectiveColor,
        borderRadius: effectiveRadius,
        border: Border.all(color: effectiveBorderColor, width: 1),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: effectiveRadius,
        child: onTap != null
            ? InkWell(
                onTap: onTap,
                borderRadius: effectiveRadius,
                child: content,
              )
            : content,
      ),
    );
  }
}
