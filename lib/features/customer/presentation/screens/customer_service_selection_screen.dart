import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_radius.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../app/theme/app_typography.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../shared/widgets/glam_card.dart';
import '../../../../shared/widgets/glam_section_header.dart';
import '../../../../shared/widgets/glam_status_chip.dart';
import '../../domain/models/category_group.dart';

/// Reusable Service Selection Screen for GlamQ.
///
/// Implements progressive disclosure in the customer discovery flow:
/// Category Group → Category → Service → Shop → Booking/Queue
///
/// Features:
/// - Single data-driven reusable screen for any category
/// - Full-width cards within ResponsiveContainer (maxWidth 1040)
/// - Clean customer-friendly hierarchy
/// - Entire card is the navigation target with a subtle right-facing arrow cue
class CustomerServiceSelectionScreen extends StatelessWidget {
  final CategoryGroup categoryGroup;
  final ChildCategory category;
  final String? headerTitle;
  final String? headerSubtitle;

  const CustomerServiceSelectionScreen({
    super.key,
    required this.categoryGroup,
    required this.category,
    this.headerTitle,
    this.headerSubtitle,
  });

  @override
  Widget build(BuildContext context) {
    final isSpa = categoryGroup.id == 'spa' || category.id == 'spa';

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(
          isSpa ? 'SPA' : category.name,
          style: AppTypography.titleLarge(AppColors.textInverse).copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: AppColors.textInverse),
          tooltip: 'Back',
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go(isSpa ? '/customer/home' : '/customer/category-group/${categoryGroup.id}');
            }
          },
        ),
      ),
      body: SafeArea(
        child: ResponsiveContainer(
          maxWidth: 1040,
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.md,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // 1. Category Context Banner
                _buildCategoryBanner(isSpa),
                AppSpacing.gapVerticalLg,

                // 2. Section Header with customer-friendly phrasing
                GlamSectionHeader(
                  title: headerTitle ??
                      (isSpa ? 'Choose a SPA Service' : 'Choose a service'),
                  subtitle: headerSubtitle ??
                      (isSpa
                          ? 'Find nearby spas offering the treatment you need'
                          : 'Select what you need'),
                ),
                if (isSpa) ...[
                  AppSpacing.gapVerticalXs,
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: AppSpacing.xs),
                    decoration: BoxDecoration(
                      color: AppColors.primaryContainer.withValues(alpha: 0.35),
                      borderRadius: AppRadius.borderMedium,
                      border: Border.all(color: AppColors.primary.withValues(alpha: 0.2)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.info_outline, size: 16, color: AppColors.primary),
                        AppSpacing.gapHorizontalXs,
                        Expanded(
                          child: Text(
                            'Select a treatment below to view nearby spas offering it with pricing and available appointment slots.',
                            style: AppTypography.caption(AppColors.textPrimary).copyWith(
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                AppSpacing.gapVerticalSm,

                // 3. Full-Width Data-Driven Service Cards
                ...category.services.map(
                  (service) => Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                    child: _buildServiceOptionCard(context, service, isSpa),
                  ),
                ),

                // Bottom safe space
                const SizedBox(height: 64),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Category Context Overview Card.
  Widget _buildCategoryBanner(bool isSpa) {
    final count = category.services.length;
    final countLabel = count == 1 ? '1 Service' : '$count Services';

    return GlamCard(
      padding: AppSpacing.paddingAllMd,
      color: AppColors.surface,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: AppColors.primaryContainer,
              borderRadius: AppRadius.borderMedium,
            ),
            child: Icon(
              category.icon,
              color: AppColors.primary,
              size: 24,
            ),
          ),
          AppSpacing.gapHorizontalMd,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isSpa ? 'SPA' : category.name,
                  style: AppTypography.headlineSmall(AppColors.textPrimary).copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                AppSpacing.gapVerticalXxs,
                Text(
                  isSpa
                      ? 'Massage, relaxation & wellness'
                      : '${categoryGroup.title} • ${category.description}',
                  style: AppTypography.bodySmall(AppColors.secondaryDark).copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (isSpa) ...[
                  AppSpacing.gapVerticalXxs,
                  Text(
                    'Find nearby spas offering the treatment you need',
                    style: AppTypography.caption(AppColors.textSecondary),
                  ),
                ],
              ],
            ),
          ),
          AppSpacing.gapHorizontalSm,
          GlamStatusChip(
            label: countLabel,
            variant: GlamStatusVariant.info,
          ),
        ],
      ),
    );
  }

  /// Full-width Service Option Card.
  Widget _buildServiceOptionCard(BuildContext context, CategoryService service, bool isSpa) {
    return GlamCard(
      onTap: () {
        // Navigate to Explore filtered to this category and service
        final categoryParam = isSpa ? 'SPA' : category.name;
        context.push(
          '/customer/explore?category=${Uri.encodeComponent(categoryParam)}&service=${Uri.encodeComponent(service.name)}',
        );
      },
      padding: AppSpacing.paddingAllMd,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: AppColors.surfaceVariant,
              borderRadius: AppRadius.borderMedium,
            ),
            child: Icon(
              service.icon,
              color: AppColors.primary,
              size: 22,
            ),
          ),
          AppSpacing.gapHorizontalMd,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        service.name,
                        style: AppTypography.titleMedium(AppColors.textPrimary).copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    if (service.defaultPrice != null) ...[
                      AppSpacing.gapHorizontalSm,
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'Starting from',
                            style: AppTypography.caption(AppColors.textSecondary).copyWith(
                              fontSize: 10,
                            ),
                          ),
                          Text(
                            service.defaultPrice!,
                            style: AppTypography.titleSmall(AppColors.primary).copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
                AppSpacing.gapVerticalXxs,
                Text(
                  service.description,
                  style: AppTypography.bodySmall(AppColors.textSecondary),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                if (service.defaultDuration != null) ...[
                  AppSpacing.gapVerticalXxs,
                  Row(
                    children: [
                      const Icon(Icons.timer_outlined, size: 12, color: AppColors.textSecondary),
                      AppSpacing.gapHorizontalXxs,
                      Text(
                        service.defaultDuration!,
                        style: AppTypography.caption(AppColors.textSecondary).copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          AppSpacing.gapHorizontalSm,
          const Icon(
            Icons.arrow_forward_ios,
            size: 16,
            color: AppColors.textSecondary,
          ),
        ],
      ),
    );
  }
}
