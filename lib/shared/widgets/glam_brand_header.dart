import 'package:flutter/material.dart';
import '../../app/theme/app_colors.dart';
import '../../app/theme/app_radius.dart';
import '../../app/theme/app_spacing.dart';
import '../../app/theme/app_typography.dart';
import '../../core/constants/app_constants.dart';

/// Text-based brand treatment for GlamQ.
///
/// Approved brand identity:
/// GlamQ — Your Time. Your Turn.
class GlamBrandHeader extends StatelessWidget {
  final bool showTagline;
  final bool isCompact;
  final bool isDarkBackground;

  const GlamBrandHeader({
    super.key,
    this.showTagline = true,
    this.isCompact = false,
    this.isDarkBackground = false,
  });

  @override
  Widget build(BuildContext context) {
    final glamColor = isDarkBackground ? AppColors.textInverse : AppColors.primary;
    final qColor = isDarkBackground ? AppColors.secondaryLight : AppColors.secondary;

    if (isCompact) {
      final brandText = RichText(
        text: TextSpan(
          style: AppTypography.titleLarge(glamColor).copyWith(
            fontWeight: FontWeight.w800,
            letterSpacing: -0.5,
          ),
          children: [
            const TextSpan(text: 'Glam'),
            TextSpan(
              text: 'Q',
              style: TextStyle(
                color: qColor,
                fontWeight: FontWeight.w900,
              ),
            ),
          ],
        ),
      );

      if (!showTagline) {
        return brandText;
      }

      return Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          brandText,
          AppSpacing.gapHorizontalXs,
          Text(
            '—',
            style: TextStyle(
              color: isDarkBackground
                  ? AppColors.textInverse.withValues(alpha: 0.6)
                  : AppColors.textSecondary,
              fontWeight: FontWeight.w400,
              fontSize: 14,
            ),
          ),
          AppSpacing.gapHorizontalXs,
          Flexible(
            child: Text(
              AppConstants.appTagline,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.labelMedium(
                isDarkBackground
                    ? AppColors.textInverse.withValues(alpha: 0.9)
                    : AppColors.textSecondary,
              ).copyWith(
                fontWeight: FontWeight.w600,
                letterSpacing: 0.2,
              ),
            ),
          ),
        ],
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        // Brand Mark
        Container(
          width: 56,
          height: 56,
          decoration: BoxDecoration(
            color: AppColors.primaryContainer,
            borderRadius: AppRadius.borderLarge,
          ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              Text(
                'Q',
                style: AppTypography.displayMedium(AppColors.primary).copyWith(
                  fontWeight: FontWeight.w900,
                  height: 1.0,
                ),
              ),
              Positioned(
                right: 12,
                bottom: 12,
                child: Container(
                  width: 8,
                  height: 8,
                  decoration: const BoxDecoration(
                    color: AppColors.secondary,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            ],
          ),
        ),
        AppSpacing.gapVerticalSm,

        // Brand Name: Glam + Q
        RichText(
          textAlign: TextAlign.center,
          text: TextSpan(
            style: AppTypography.displaySmall(glamColor).copyWith(
              fontWeight: FontWeight.w800,
              letterSpacing: -0.5,
            ),
            children: [
              const TextSpan(text: 'Glam'),
              TextSpan(
                text: 'Q',
                style: TextStyle(
                  color: qColor,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ],
          ),
        ),

        if (showTagline) ...[
          AppSpacing.gapVerticalXxs,
          Text(
            AppConstants.appTagline,
            textAlign: TextAlign.center,
            style: AppTypography.bodySmall(
              isDarkBackground ? AppColors.textInverse.withValues(alpha: 0.8) : AppColors.textSecondary,
            ),
          ),
        ],
      ],
    );
  }
}
