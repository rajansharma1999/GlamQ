import 'package:flutter/material.dart';
import '../../app/theme/app_colors.dart';
import '../../app/theme/app_radius.dart';
import '../../app/theme/app_spacing.dart';
import '../../app/theme/app_typography.dart';

/// Semantic variants for status chips.
enum GlamStatusVariant {
  success,
  warning,
  error,
  info,
  neutral,
}

/// Standardized status chip for bookings, queues, and order states.
///
/// Examples:
/// - "Confirmed" / "Completed" -> [GlamStatusVariant.success]
/// - "In Queue" / "Waiting" -> [GlamStatusVariant.warning]
/// - "Cancelled" / "Failed" -> [GlamStatusVariant.error]
/// - "Serving Now" / "Active" -> [GlamStatusVariant.info]
/// - "Scheduled" / "Draft" -> [GlamStatusVariant.neutral]
class GlamStatusChip extends StatelessWidget {
  final String label;
  final GlamStatusVariant variant;
  final IconData? icon;

  const GlamStatusChip({
    super.key,
    required this.label,
    this.variant = GlamStatusVariant.neutral,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final (backgroundColor, textColor, borderColor) = switch (variant) {
      GlamStatusVariant.success => (
          AppColors.successContainer,
          AppColors.success,
          AppColors.success.withValues(alpha: 0.25),
        ),
      GlamStatusVariant.warning => (
          AppColors.warningContainer,
          AppColors.warning,
          AppColors.warning.withValues(alpha: 0.25),
        ),
      GlamStatusVariant.error => (
          AppColors.errorContainer,
          AppColors.error,
          AppColors.error.withValues(alpha: 0.25),
        ),
      GlamStatusVariant.info => (
          AppColors.infoContainer,
          AppColors.info,
          AppColors.info.withValues(alpha: 0.25),
        ),
      GlamStatusVariant.neutral => (
          AppColors.surfaceVariant,
          AppColors.textSecondary,
          AppColors.border,
        ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: AppSpacing.xxs + 1,
      ),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: AppRadius.borderPill,
        border: Border.all(color: borderColor, width: 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: textColor),
            AppSpacing.gapHorizontalXxs,
          ],
          Flexible(
            child: Text(
              label,
              style: AppTypography.labelSmall(textColor).copyWith(
                fontWeight: FontWeight.w600,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}
