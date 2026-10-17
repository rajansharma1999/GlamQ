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
import 'customer_service_selection_screen.dart';

/// Reusable Category-Group Screen for GlamQ.
///
/// Displays child categories for any selected top-level group:
/// - Hair & Skin → Salon, Barber, Beauty Parlour
/// - Clothing → Boutique, Dry Cleaner
/// - Auto Care → Car & Bike Washing, Car & Bike Servicing, Car & Bike Repairing, Car & Bike Modification
///
/// Features:
/// - Single unified reusable screen receiving a [CategoryGroup]
/// - Data-driven list generation
/// - Preserves GlamQ visual design language, cards, spacing, and contrast
class CustomerCategoryGroupScreen extends StatelessWidget {
  final CategoryGroup categoryGroup;

  const CustomerCategoryGroupScreen({
    super.key,
    required this.categoryGroup,
  });

  @override
  Widget build(BuildContext context) {
    if (categoryGroup.id == 'spa' && categoryGroup.categories.isNotEmpty) {
      return CustomerServiceSelectionScreen(
        categoryGroup: categoryGroup,
        category: categoryGroup.categories.first,
        headerTitle: 'Choose a SPA Service',
        headerSubtitle: 'Find nearby spas offering the treatment you need',
      );
    }

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(
          categoryGroup.title,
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
              context.go('/customer/home');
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
                // 1. Group Overview Banner Card
                _buildGroupHeaderCard(),
                AppSpacing.gapVerticalLg,

                // 2. Section Header
                GlamSectionHeader(
                  title: 'Select Category',
                  subtitle: 'Choose what you need to find nearby shops',
                ),
                AppSpacing.gapVerticalSm,

                // 3. Data-driven Child Category Cards
                ...categoryGroup.categories.map(
                  (child) => Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                    child: _buildChildCategoryCard(context, child),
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

  /// Top overview card highlighting the group and included categories.
  Widget _buildGroupHeaderCard() {
    final count = categoryGroup.categories.length;
    final countLabel = count == 1 ? '1 Category' : '$count Categories';

    return GlamCard(
      padding: AppSpacing.paddingAllMd,
      color: AppColors.surface,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: AppColors.primaryContainer,
                  borderRadius: AppRadius.borderMedium,
                ),
                child: Icon(
                  categoryGroup.icon,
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
                      categoryGroup.title,
                      style: AppTypography.headlineSmall(AppColors.textPrimary).copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    AppSpacing.gapVerticalXxs,
                    Text(
                      categoryGroup.subtitle,
                      style: AppTypography.bodySmall(AppColors.secondaryDark).copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              GlamStatusChip(
                label: countLabel,
                variant: GlamStatusVariant.info,
              ),
            ],
          ),
          AppSpacing.gapVerticalSm,
          Text(
            categoryGroup.description,
            style: AppTypography.bodyMedium(AppColors.textSecondary),
          ),
        ],
      ),
    );
  }

  /// Individual child category card.
  Widget _buildChildCategoryCard(BuildContext context, ChildCategory child) {
    return GlamCard(
      onTap: () {
        // Navigate to Service Selection screen for this category
        context.push('/customer/category-group/${categoryGroup.id}/category/${child.id}');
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
              child.icon,
              color: AppColors.primary,
              size: 22,
            ),
          ),
          AppSpacing.gapHorizontalMd,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  child.name,
                  style: AppTypography.titleMedium(AppColors.textPrimary).copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                AppSpacing.gapVerticalXxs,
                Text(
                  child.description,
                  style: AppTypography.bodySmall(AppColors.textSecondary),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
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
