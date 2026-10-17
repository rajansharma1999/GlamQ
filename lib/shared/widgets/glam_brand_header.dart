import 'package:flutter/material.dart';
import '../../app/theme/app_colors.dart';
import '../../app/theme/app_radius.dart';
import '../../app/theme/app_spacing.dart';
import '../../app/theme/app_typography.dart';
import '../../core/constants/app_constants.dart';

/// Text-based brand treatment for GlamQ.
///
/// Concept: Glam + Queue.
/// The "Glam" is rendered in deep authoritative navy, while the "Q"
/// incorporates a warm amber queue token dot/badge to subtly communicate
/// appointment booking and turn tracking.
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
      return Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          RichText(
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
          ),
          AppSpacing.gapHorizontalXxs,
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
            decoration: BoxDecoration(
              color: isDarkBackground
                  ? AppColors.secondaryDark.withValues(alpha: 0.35)
                  : AppColors.secondaryContainer,
              border: isDarkBackground
                  ? Border.all(color: AppColors.secondaryLight.withValues(alpha: 0.6), width: 0.8)
                  : null,
              borderRadius: AppRadius.borderPill,
            ),
            child: Text(
              'QUEUE',
              style: AppTypography.labelSmall(
                isDarkBackground ? AppColors.secondaryLight : AppColors.secondaryDark,
              ).copyWith(
                fontSize: 9,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.5,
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
