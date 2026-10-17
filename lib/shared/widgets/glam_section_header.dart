import 'package:flutter/material.dart';
import '../../app/theme/app_colors.dart';
import '../../app/theme/app_spacing.dart';
import '../../app/theme/app_typography.dart';

/// Standard section header for lists and dashboards.
class GlamSectionHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  final String? actionLabel;
  final VoidCallback? onActionPressed;

  const GlamSectionHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.actionLabel,
    this.onActionPressed,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  style: AppTypography.titleLarge(AppColors.textPrimary),
                ),
                if (subtitle != null) ...[
                  AppSpacing.gapVerticalXxs,
                  Text(
                    subtitle!,
                    style: AppTypography.bodySmall(AppColors.textSecondary),
                  ),
                ],
              ],
            ),
          ),
          if (actionLabel != null && onActionPressed != null) ...[
            TextButton(
              onPressed: onActionPressed,
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
                minimumSize: const Size(48, 36),
              ),
              child: Text(
                actionLabel!,
                style: AppTypography.labelLarge(AppColors.primary),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
