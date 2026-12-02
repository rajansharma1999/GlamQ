import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../app/router.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_radius.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../app/theme/app_typography.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../shared/widgets/glam_button.dart';
import '../../../../shared/widgets/glam_card.dart';
import '../../../../shared/widgets/glam_empty_state.dart';
import '../../domain/models/customer_cart.dart';
import '../../domain/models/customer_catalog.dart';
import '../providers/customer_catalog_provider.dart';
import '../../../../core/services/supabase_service.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';
import '../providers/customer_saved_shops_provider.dart';
import '../widgets/shop_services_modal.dart';

/// Screen for viewing and managing saved/favorite shops.
class CustomerSavedShopsScreen extends ConsumerWidget {
  const CustomerSavedShopsScreen({super.key});

  void _openShop(
    BuildContext context,
    WidgetRef ref,
    ExploreShopItem shop,
  ) {
    // Resolve services for this shop from the catalog provider
    final catalogAsync = ref.read(customerCatalogProvider);
    final allServices = catalogAsync.value?.services ?? const <ExploreServiceItem>[];

    final targetShopRawId = shop.id.trim();
    final targetShopEffectiveId = shop.effectiveId.trim();
    final targetShopName = shop.name.trim().toLowerCase();

    final validServices = allServices.where((s) {
      // 1. Basic service integrity: non-empty trimmed name and effectiveId
      if (s.name.trim().isEmpty || s.effectiveId.trim().isEmpty) {
        return false;
      }

      final serviceShopId = s.shopId.trim();

      // 2. Authoritative ID matching: If service has a usable shopId, it MUST match the target shop.
      // Conflicting non-empty shopId is strictly rejected and cannot bypass to shopName.
      if (serviceShopId.isNotEmpty) {
        final matchesRawId = targetShopRawId.isNotEmpty && serviceShopId == targetShopRawId;
        final matchesEffectiveId = targetShopEffectiveId.isNotEmpty && serviceShopId == targetShopEffectiveId;
        return matchesRawId || matchesEffectiveId;
      }

      // 3. Name fallback: Permitted ONLY when the service has no usable shopId.
      final serviceShopName = s.shopName.trim().toLowerCase();
      return targetShopName.isNotEmpty && serviceShopName == targetShopName;
    }).toList();

    if (validServices.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('This shop has not added any bookable services yet.'),
          duration: Duration(seconds: 2),
        ),
      );
      return;
    }

    final shopServices = validServices.map((s) {
      return CustomerCartItem(
        serviceId: s.effectiveId,
        serviceName: s.name,
        pricePaise: s.pricePaise,
        durationMinutes: s.durationMinutes,
        category: s.category,
      );
    }).toList();

    ShopServicesModal.show(
      context,
      shopId: shop.effectiveId,
      shopName: shop.name,
      shopAddress: shop.address,
      shopRating: '',
      availableServices: shopServices,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final savedShops = ref.watch(customerSavedShopsProvider);
    final authState = ref.watch(authControllerProvider);
    final isInitialized = ref.watch(isSupabaseInitializedProvider);
    final isPersisted = isInitialized && authState.isAuthenticated && !authState.isMockSession;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(
          'Saved Shops',
          style: AppTypography.titleLarge(AppColors.textInverse).copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      body: SafeArea(
        child: ResponsiveContainer(
          maxWidth: 720,
          child: Column(
            children: [
              // Notice banner explaining storage status
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: AppSpacing.sm,
                ),
                decoration: const BoxDecoration(
                  color: AppColors.surfaceVariant,
                  border: Border(
                    bottom: BorderSide(color: AppColors.border),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      isPersisted ? Icons.cloud_done_outlined : Icons.info_outline,
                      size: 16,
                      color: isPersisted ? AppColors.success : AppColors.textSecondary,
                    ),
                    AppSpacing.gapHorizontalXs,
                    Expanded(
                      child: Text(
                        isPersisted
                            ? 'Cloud Synced · Your favorite shops are saved to your secure GlamQ account.'
                            : 'Local Demo Session · Favorites are held in memory and are not retained after a browser refresh.',
                        style: AppTypography.caption(AppColors.textSecondary),
                      ),
                    ),
                  ],
                ),
              ),

              // Content list or empty state
              Expanded(
                child: savedShops.isEmpty
                    ? GlamEmptyState(
                        icon: Icons.favorite_border,
                        title: 'No Saved Shops Yet',
                        description:
                            'Bookmark your preferred salons, barbers, and spas to access their menus and book in seconds.',
                        actionLabel: 'Explore Nearby Shops',
                        onActionPressed: () => context.go('/customer/explore'),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.all(AppSpacing.md),
                        itemCount: savedShops.length,
                        separatorBuilder: (_, _) => AppSpacing.gapVerticalSm,
                        itemBuilder: (context, index) {
                          final shop = savedShops[index];
                          return GlamCard(
                            padding: const EdgeInsets.all(AppSpacing.md),
                            onTap: () => context.push(
                              AppRoutes.customerShopDetailPath(shop.effectiveId),
                              extra: shop,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Container(
                                      width: 44,
                                      height: 44,
                                      decoration: BoxDecoration(
                                        color: AppColors.primaryContainer,
                                        borderRadius: AppRadius.borderMedium,
                                      ),
                                      child: const Icon(
                                        Icons.storefront_outlined,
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
                                            shop.name,
                                            style: AppTypography.titleMedium(AppColors.textPrimary).copyWith(
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                          AppSpacing.gapVerticalXxs,
                                          Text(
                                            shop.address,
                                            style: AppTypography.bodySmall(AppColors.textSecondary),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ],
                                      ),
                                    ),
                                    IconButton(
                                      icon: const Icon(Icons.favorite, color: AppColors.error),
                                      tooltip: 'Remove from favorites',
                                      onPressed: () async {
                                        final success = await ref.read(customerSavedShopsProvider.notifier).removeShop(shop.effectiveId);
                                        if (!context.mounted) return;
                                        if (success) {
                                          ScaffoldMessenger.of(context).showSnackBar(
                                            SnackBar(
                                              content: Text('Removed "${shop.name}" from saved shops.'),
                                              duration: const Duration(seconds: 2),
                                              action: SnackBarAction(
                                                label: 'Undo',
                                                onPressed: () {
                                                  ref.read(customerSavedShopsProvider.notifier).addShop(shop);
                                                },
                                              ),
                                            ),
                                          );
                                        } else {
                                          final error = ref.read(customerSavedShopsProvider.notifier).errorMessage ?? 'Failed to remove saved shop.';
                                          ScaffoldMessenger.of(context).showSnackBar(
                                            SnackBar(
                                              content: Text(error),
                                              backgroundColor: AppColors.error,
                                            ),
                                          );
                                        }
                                      },
                                    ),
                                  ],
                                ),
                                AppSpacing.gapVerticalSm,
                                const Divider(height: 1),
                                AppSpacing.gapVerticalSm,
                                Row(
                                  children: [
                                    if (shop.hasRealRating) ...[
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
                                              shop.rating,
                                              style: AppTypography.caption(AppColors.secondaryDark).copyWith(
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      AppSpacing.gapHorizontalSm,
                                    ],
                                    Expanded(
                                      child: Text(
                                        shop.categories.isNotEmpty
                                            ? shop.categories.join(' • ')
                                            : 'Service Partner',
                                        style: AppTypography.caption(AppColors.textSecondary),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    GlamPrimaryButton(
                                      label: 'View Services',
                                      isFullWidth: false,
                                      onPressed: () => _openShop(context, ref, shop),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
