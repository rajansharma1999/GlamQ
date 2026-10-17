import 'package:flutter/material.dart';
import '../../app/theme/app_colors.dart';
import '../../app/theme/app_spacing.dart';
import '../../app/theme/app_typography.dart';

/// Centralized adaptive loading indicator for GlamQ.
class GlamLoadingIndicator extends StatelessWidget {
  final String? message;
  final Color? color;

  const GlamLoadingIndicator({
    super.key,
    this.message,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: AppSpacing.paddingAllLg,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircularProgressIndicator.adaptive(
              valueColor: AlwaysStoppedAnimation<Color>(
                color ?? AppColors.primary,
              ),
            ),
            if (message != null) ...[
              AppSpacing.gapVerticalMd,
              Text(
                message!,
                textAlign: TextAlign.center,
                style: AppTypography.bodyMedium(AppColors.textSecondary),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
