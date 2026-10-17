import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_radius.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../app/theme/app_typography.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../shared/widgets/glam_brand_header.dart';
import '../../../../shared/widgets/glam_button.dart';
import '../../../../shared/widgets/glam_card.dart';
import '../../../../shared/widgets/glam_section_header.dart';
import '../../../../shared/widgets/glam_status_chip.dart';
import '../../../../shared/widgets/glam_text_field.dart';
import '../../domain/models/category_group.dart';
import '../../domain/models/customer_catalog.dart';
import '../providers/customer_catalog_provider.dart';

/// Customer Home Screen — Primary Product Screen for GlamQ.
///
/// Hierarchy:
/// 1. Top app bar (Navy with contrast-safe brand header)
/// 2. Location & supporting phrase ("Find nearby shops and book your turn.")
/// 3. Search ("Search shops, services, or areas")
/// 4. Active Turn card (Rendered ONLY when customer has an active turn; removed otherwise)
/// 5. Categories (Space-efficient, compact 6 MVP categories)
/// 6. Available Shops (Shop name, rating, address/categories, status, Book action)
class CustomerHomeScreen extends ConsumerStatefulWidget {
  const CustomerHomeScreen({super.key});

  @override
  ConsumerState<CustomerHomeScreen> createState() => _CustomerHomeScreenState();
}

class _CustomerHomeScreenState extends ConsumerState<CustomerHomeScreen> {
  // Mock customer state: true when customer has an active turn in progress
  bool _hasActiveTurn = true;

  @override
  Widget build(BuildContext context) {
    final catalogAsync = ref.watch(customerCatalogProvider);
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const GlamBrandHeader(isCompact: true, isDarkBackground: true),
        actions: [
          IconButton(
            icon: const Icon(Icons.notifications_none_outlined, color: AppColors.textInverse),
            tooltip: 'Notifications',
            onPressed: () {},
          ),
          // Subtle demo switcher to verify active turn vs empty state
          IconButton(
            icon: Icon(
              _hasActiveTurn ? Icons.visibility_outlined : Icons.visibility_off_outlined,
              color: AppColors.textInverse.withValues(alpha: 0.8),
              size: 20,
            ),
            tooltip: _hasActiveTurn ? 'Demo: Toggle active turn off' : 'Demo: Toggle active turn on',
            onPressed: () => setState(() => _hasActiveTurn = !_hasActiveTurn),
          ),
          IconButton(
            icon: const Icon(Icons.swap_horiz_outlined, color: AppColors.textInverse),
            tooltip: 'Switch Role (Dev)',
            onPressed: () => context.go('/auth'),
          ),
        ],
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
                // 1. LOCATION & SUPPORTING PHRASE
                _buildLocationSection(),
                AppSpacing.gapVerticalSm,

                // 2. SEARCH BAR
                GlamTextField(
                  hintText: 'Search shops, services, or areas',
                  prefixIcon: const Icon(Icons.search, size: 20),
                  readOnly: true,
                  onTap: () => context.go('/customer/explore'),
                ),
                AppSpacing.gapVerticalMd,

                // 3. ACTIVE TURN CARD (Displayed ONLY when customer has an active turn)
                if (_hasActiveTurn) ...[
                  _buildActiveTurnCard(context),
                  AppSpacing.gapVerticalLg,
                ],

                // 4. CATEGORIES (Two-Level Hierarchy: 3 Prominent Sector Groups)
                const GlamSectionHeader(
                  title: 'Categories',
                  subtitle: 'What do you need today?',
                ),
                AppSpacing.gapVerticalSm,
                _buildCategoryGroupCards(context),
                AppSpacing.gapVerticalLg,

                // 5. AVAILABLE SHOPS
                GlamSectionHeader(
                  title: 'Available Shops',
                  subtitle: 'Partner shops and instant bookings',
                  actionLabel: 'View All',
                  onActionPressed: () => context.go('/customer/explore'),
                ),
                AppSpacing.gapVerticalSm,

                ..._buildShopsSection(context, catalogAsync),

                // Bottom safe space so content is not obscured behind bottom navigation bar
                const SizedBox(height: 64),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Location header with GlamQ supporting phrase.
  Widget _buildLocationSection() {
    return Row(
      children: [
        const Icon(Icons.location_on, size: 20, color: AppColors.primary),
        AppSpacing.gapHorizontalXs,
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      'Indiranagar, Bengaluru',
                      style: AppTypography.titleSmall(AppColors.textPrimary).copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const Icon(Icons.keyboard_arrow_down, size: 18, color: AppColors.textSecondary),
                ],
              ),
              Text(
                'Find nearby shops and book your turn.',
                style: AppTypography.caption(AppColors.textSecondary),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// Live Active Turn Card — Communicates GlamQ's core value proposition.
  Widget _buildActiveTurnCard(BuildContext context) {
    return GlamCard(
      borderColor: AppColors.secondary.withValues(alpha: 0.5),
      color: AppColors.secondaryContainer.withValues(alpha: 0.2),
      padding: AppSpacing.paddingAllMd,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header: Live Queue indicator & Shop Name
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: const BoxDecoration(
                            color: AppColors.secondary,
                            shape: BoxShape.circle,
                          ),
                        ),
                        AppSpacing.gapHorizontalXs,
                        Text(
                          'ACTIVE TURN',
                          style: AppTypography.labelSmall(AppColors.secondaryDark).copyWith(
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.8,
                          ),
                        ),
                      ],
                    ),
                    AppSpacing.gapVerticalXxs,
                    Text(
                      'Urban Gents Barber',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.titleMedium(AppColors.textPrimary).copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
              const GlamStatusChip(
                label: 'In Queue',
                variant: GlamStatusVariant.warning,
                icon: Icons.hourglass_top_outlined,
              ),
            ],
          ),
          const Divider(height: AppSpacing.md),

          // Core Turn Tokens: YOUR TURN vs SERVING NOW
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'YOUR TURN',
                    style: AppTypography.labelSmall(AppColors.secondaryDark).copyWith(
                      letterSpacing: 0.8,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    '#Q-14',
                    style: AppTypography.displayMedium(AppColors.primary).copyWith(
                      fontWeight: FontWeight.w900,
                      height: 1.1,
                    ),
                  ),
                ],
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    'SERVING NOW',
                    style: AppTypography.labelSmall(AppColors.textSecondary).copyWith(
                      letterSpacing: 0.8,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    '#Q-11',
                    style: AppTypography.headlineLarge(AppColors.secondaryDark).copyWith(
                      fontWeight: FontWeight.w800,
                      height: 1.1,
                    ),
                  ),
                ],
              ),
            ],
          ),
          AppSpacing.gapVerticalSm,

          // Real-time Queue Stats
          Container(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: AppSpacing.xs),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: AppRadius.borderMedium,
              border: Border.all(color: AppColors.border),
            ),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.xs,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.people_outline, color: AppColors.primary, size: 16),
                    AppSpacing.gapHorizontalXxs,
                    Text(
                      '3 customers ahead',
                      style: AppTypography.bodySmall(AppColors.textPrimary).copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.timer_outlined, color: AppColors.secondary, size: 16),
                    AppSpacing.gapHorizontalXxs,
                    Text(
                      '~15 mins',
                      style: AppTypography.labelMedium(AppColors.secondaryDark).copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          AppSpacing.gapVerticalMd,

          // Primary CTA: Track My Turn
          GlamPrimaryButton(
            label: 'Track My Turn',
            icon: const Icon(Icons.location_searching, size: 18),
            onPressed: () => context.go('/customer/bookings'),
          ),
        ],
      ),
    );
  }

  /// Four Prominent Category-Group Cards for GlamQ category hierarchy:
  /// 1. Hair & Skin (Salon • Barber • Beauty Parlour)
  /// 2. SPA (Massage, relaxation & wellness)
  /// 3. Clothing (Boutique • Dry Cleaner)
  /// 4. Auto Care (Wash • Service • Repair • Modify)
  Widget _buildCategoryGroupCards(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: CategoryGroupData.allGroups.map((group) {
        return Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.sm),
          child: _buildCategoryGroupCard(context, group),
        );
      }).toList(),
    );
  }

  Widget _buildCategoryGroupCard(BuildContext context, CategoryGroup group) {
    return GlamCard(
      onTap: () => context.push('/customer/category-group/${group.id}'),
      padding: AppSpacing.paddingAllMd,
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: AppColors.primaryContainer,
              borderRadius: AppRadius.borderMedium,
            ),
            child: Icon(
              group.icon,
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
                  group.title,
                  style: AppTypography.titleMedium(AppColors.textPrimary).copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                AppSpacing.gapVerticalXxs,
                Text(
                  group.subtitle,
                  style: AppTypography.bodySmall(AppColors.textSecondary),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          AppSpacing.gapHorizontalXs,
          const Icon(
            Icons.arrow_forward_ios,
            size: 16,
            color: AppColors.primary,
          ),
        ],
      ),
    );
  }

  List<Widget> _buildShopsSection(
    BuildContext context,
    AsyncValue<CustomerCatalog> catalogAsync,
  ) {
    return catalogAsync.when(
      data: (catalog) {
        if (catalog.shops.isEmpty) {
          return [
            GlamCard(
              padding: AppSpacing.paddingAllMd,
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
                  child: Column(
                    children: [
                      const Icon(Icons.storefront_outlined, size: 36, color: AppColors.textDisabled),
                      AppSpacing.gapVerticalXs,
                      Text(
                        'No partner shops currently available.',
                        style: AppTypography.bodySmall(AppColors.textSecondary),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ];
        }

        const maxHomeShops = 6;
        final previewShops = catalog.shops.take(maxHomeShops).toList();
        final widgets = <Widget>[];

        for (final shop in previewShops) {
          final subtitle = shop.categories.isNotEmpty
              ? shop.categories.join(' • ')
              : (shop.address.isNotEmpty ? shop.address : 'Salon & Care');

          widgets.add(
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: _buildShopCard(
                context,
                name: shop.name,
                rating: shop.rating,
                categoryDistance: subtitle,
                availability: shop.availability,
                queueStatusLabel: catalog.isMockData ? 'Live Queue:' : 'Appointments:',
                queueStatusValue: catalog.isMockData
                    ? shop.queueInfo
                    : (shop.queueInfo.isNotEmpty ? shop.queueInfo : 'Slots Available'),
                onTap: () => context.go(
                  '/customer/explore?shopId=${Uri.encodeComponent(shop.effectiveId)}',
                ),
              ),
            ),
          );
        }

        if (catalog.shops.length > previewShops.length) {
          widgets.add(
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.xs, bottom: AppSpacing.sm),
              child: GlamOutlinedButton(
                label: 'View All ${catalog.shops.length} Shops',
                icon: const Icon(Icons.storefront_outlined, size: 16),
                onPressed: () => context.go('/customer/explore'),
              ),
            ),
          );
        }

        return widgets;
      },
      loading: () => [
        const Padding(
          padding: EdgeInsets.symmetric(vertical: AppSpacing.lg),
          child: Center(
            child: SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          ),
        ),
      ],
      error: (err, stack) => [
        GlamCard(
          padding: AppSpacing.paddingAllMd,
          child: Column(
            children: [
              const Icon(Icons.error_outline, size: 32, color: AppColors.error),
              AppSpacing.gapVerticalXs,
              Text(
                'Unable to load shops right now.',
                style: AppTypography.bodySmall(AppColors.textSecondary),
              ),
              AppSpacing.gapVerticalSm,
              TextButton.icon(
                onPressed: () => ref.refresh(customerCatalogProvider),
                icon: const Icon(Icons.refresh, size: 16),
                label: const Text('Retry'),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// Shop Card prioritizing:
  /// - Shop name
  /// - Rating
  /// - Distance/location
  /// - Availability
  /// - Visually prominent live queue information
  /// - Primary action: Book →
  Widget _buildShopCard(
    BuildContext context, {
    required String name,
    required String rating,
    required String categoryDistance,
    required String availability,
    String? queueStatusLabel,
    String? queueStatusValue,
    String? waitingCount,
    String? estimatedWait,
    VoidCallback? onTap,
  }) {
    final statusLabel = queueStatusLabel ?? 'Live Queue:';
    final statusValue = queueStatusValue ??
        ((waitingCount != null && estimatedWait != null)
            ? '$waitingCount • $estimatedWait'
            : 'Available Slots');

    return GlamCard(
      onTap: onTap ?? () => context.go('/customer/explore'),
      padding: AppSpacing.paddingAllMd,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header: Name & Rating
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      style: AppTypography.titleMedium(AppColors.textPrimary).copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    AppSpacing.gapVerticalXxs,
                    Text(
                      categoryDistance,
                      style: AppTypography.bodySmall(AppColors.textSecondary),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.secondaryContainer,
                  borderRadius: AppRadius.borderSmall,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.star, size: 14, color: AppColors.secondaryDark),
                    AppSpacing.gapHorizontalXxs,
                    Text(
                      rating,
                      style: AppTypography.labelSmall(AppColors.secondaryDark).copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          AppSpacing.gapVerticalSm,

          // Visually Prominent Live Queue Container
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.sm,
              vertical: AppSpacing.xs,
            ),
            decoration: BoxDecoration(
              color: AppColors.secondaryContainer.withValues(alpha: 0.35),
              borderRadius: AppRadius.borderMedium,
              border: Border.all(
                color: AppColors.secondary.withValues(alpha: 0.3),
                width: 1,
              ),
            ),
            child: Row(
              children: [
                const Icon(Icons.queue, color: AppColors.secondaryDark, size: 16),
                AppSpacing.gapHorizontalXs,
                Text(
                  statusLabel,
                  style: AppTypography.labelSmall(AppColors.secondaryDark).copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                AppSpacing.gapHorizontalXs,
                Expanded(
                  child: Text(
                    statusValue,
                    style: AppTypography.bodySmall(AppColors.textPrimary).copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
          AppSpacing.gapVerticalSm,

          // Bottom Row: Availability Status and Primary Action
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 7,
                      height: 7,
                      decoration: const BoxDecoration(
                        color: AppColors.success,
                        shape: BoxShape.circle,
                      ),
                    ),
                    AppSpacing.gapHorizontalXxs,
                    Flexible(
                      child: Text(
                        availability,
                        style: AppTypography.caption(AppColors.textSecondary),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
              AppSpacing.gapHorizontalSm,
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Book',
                    style: AppTypography.labelMedium(AppColors.primary).copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const Icon(Icons.arrow_forward, size: 16, color: AppColors.primary),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}
