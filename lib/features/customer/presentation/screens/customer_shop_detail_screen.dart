import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../app/router.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_radius.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../app/theme/app_typography.dart';
import '../../../../core/errors/failure.dart';
import '../../../../core/utils/catalog_identifiers.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../shared/widgets/glam_brand_header.dart';
import '../../../../shared/widgets/glam_button.dart';
import '../../../../shared/widgets/glam_card.dart';
import '../../../../shared/widgets/glam_empty_state.dart';
import '../../../../shared/widgets/glam_error_state.dart';
import '../../../../shared/widgets/glam_loading_indicator.dart';
import '../../../../shared/widgets/glam_section_header.dart';
import '../../../../shared/widgets/glam_status_chip.dart';
import '../../domain/models/category_group.dart';
import '../../domain/models/customer_cart.dart';
import '../../domain/models/customer_catalog.dart';
import '../../domain/models/shop_storefront_details.dart';
import '../providers/customer_saved_shops_provider.dart';
import '../providers/customer_shop_storefront_provider.dart';
import '../widgets/shop_services_modal.dart';

/// Customer-Facing Shop Detail Screen.
///
/// Enables customers to inspect a partner business's profile, full address,
/// map directions, about narrative, confirmed weekly hours, and verified reviews
/// status before launching the appointment booking flow.
///
/// Adheres strictly to GlamQ branding: "GlamQ — Your Time. Your Turn."
class CustomerShopDetailScreen extends ConsumerStatefulWidget {
  final String shopId;
  final ExploreShopItem? initialShop;
  final Future<bool> Function(Uri uri)? launchUrlHandler;

  const CustomerShopDetailScreen({
    super.key,
    required this.shopId,
    this.initialShop,
    this.launchUrlHandler,
  });

  @override
  ConsumerState<CustomerShopDetailScreen> createState() =>
      _CustomerShopDetailScreenState();
}

class _CustomerShopDetailScreenState
    extends ConsumerState<CustomerShopDetailScreen> {
  Future<void> _copyAddress(BuildContext context, String address) async {
    final trimmed = address.trim();
    if (trimmed.isEmpty) return;

    await Clipboard.setData(ClipboardData(text: trimmed));
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Address copied to clipboard!'),
        duration: Duration(seconds: 2),
      ),
    );
  }

  Future<void> _openMapLocation(BuildContext context, String address) async {
    final trimmed = address.trim();
    if (trimmed.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Address is unavailable for map navigation.'),
          duration: Duration(seconds: 2),
        ),
      );
      return;
    }

    final encodedQuery = Uri.encodeComponent(trimmed);
    final mapUri = Uri.parse(
      'https://www.google.com/maps/search/?api=1&query=$encodedQuery',
    );

    try {
      bool launched = false;
      if (widget.launchUrlHandler != null) {
        launched = await widget.launchUrlHandler!(mapUri);
      } else {
        launched = await launchUrl(mapUri, mode: LaunchMode.externalApplication);
      }

      if (!launched && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Could not open map application. Address copied to clipboard instead.',
            ),
            duration: Duration(seconds: 3),
          ),
        );
        await Clipboard.setData(ClipboardData(text: trimmed));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Could not open map application. Address copied to clipboard instead.',
            ),
            duration: Duration(seconds: 3),
          ),
        );
        await Clipboard.setData(ClipboardData(text: trimmed));
      }
    }
  }

  void _openBookingFlow(
    BuildContext context,
    String shopId,
    String shopName,
    String shopAddress,
    String shopRating,
    List<ExploreServiceItem> services,
  ) {
    final validServices = services
        .where((s) => s.name.trim().isNotEmpty && s.effectiveId.trim().isNotEmpty)
        .toList();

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
      final numericString = s.price.replaceAll(RegExp(r'[^0-9]'), '');
      final rupees = int.tryParse(numericString) ?? 350;
      final durationMins =
          int.tryParse(s.duration.replaceAll(RegExp(r'[^0-9]'), '')) ?? 30;
      return CustomerCartItem(
        serviceId: s.effectiveId,
        serviceName: s.name,
        pricePaise: s.pricePaise > 0 ? s.pricePaise : rupees * 100,
        durationMinutes:
            s.durationMinutes > 0 ? s.durationMinutes : durationMins,
        category: s.category,
        description: s.description ?? ' • ',
      );
    }).toList();

    ShopServicesModal.show(
      context,
      shopId: shopId,
      shopName: shopName,
      shopAddress: shopAddress,
      shopRating: '',
      availableServices: shopServices,
    );
  }

  bool _matchesShopId(ExploreShopItem? shop, String shopId) {
    if (shop == null) return false;
    final trimmedId = shopId.trim().toLowerCase();
    return shop.effectiveId.toLowerCase() == trimmedId ||
        shop.id.toLowerCase() == trimmedId ||
        shop.name.toLowerCase() == trimmedId;
  }

  @override
  Widget build(BuildContext context) {
    final storefrontAsync = ref.watch(customerShopStorefrontProvider(widget.shopId));

    return storefrontAsync.when(
      data: (storefront) {
        return _buildStorefrontContent(context, storefront);
      },
      loading: () {
        if (_matchesShopId(widget.initialShop, widget.shopId)) {
          return _buildInitialLoadingContent(context, widget.initialShop!);
        }
        return Scaffold(
          backgroundColor: AppColors.background,
          appBar: AppBar(
            title: Text(
              'Shop Details',
              style: AppTypography.titleLarge(AppColors.textInverse).copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            leading: _buildBackButton(context),
          ),
          body: const SafeArea(
            child: Center(
              child: GlamLoadingIndicator(message: 'Loading shop details...'),
            ),
          ),
        );
      },
      error: (err, _) {
        if (err is NotFoundFailure || (err is Failure && err.code == 'NOT_FOUND')) {
          return Scaffold(
            backgroundColor: AppColors.background,
            appBar: AppBar(
              title: Text(
                'Shop Details',
                style: AppTypography.titleLarge(AppColors.textInverse).copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              leading: _buildBackButton(context),
            ),
            body: SafeArea(
              child: Center(
                child: GlamEmptyState(
                  icon: Icons.store_mall_directory_outlined,
                  title: 'Shop Not Found',
                  description: 'The requested shop does not exist or has been removed from the catalog.',
                  actionLabel: 'Back to Explore',
                  onActionPressed: () {
                    if (context.canPop()) {
                      context.pop();
                    } else {
                      context.go(AppRoutes.customerExplore);
                    }
                  },
                ),
              ),
            ),
          );
        }
        return Scaffold(
          backgroundColor: AppColors.background,
          appBar: AppBar(
            title: Text(
              'Shop Details',
              style: AppTypography.titleLarge(AppColors.textInverse).copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            leading: _buildBackButton(context),
          ),
          body: SafeArea(
            child: Center(
              child: GlamErrorState(
                message: 'Unable to load shop details. Please check your connection and retry.',
                onRetry: () => ref.refresh(customerShopStorefrontProvider(widget.shopId)),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildBackButton(BuildContext context) {
    return IconButton(
      icon: const Icon(Icons.arrow_back, color: AppColors.textInverse),
      tooltip: 'Back',
      onPressed: () {
        if (context.canPop()) {
          context.pop();
        } else {
          context.go(AppRoutes.customerExplore);
        }
      },
    );
  }

  /// Resolves an appropriate Material icon based on exact canonical category and group IDs.
  static IconData _resolveStorefrontIcon(List<String> categories) {
    for (final cat in categories) {
      final child = CategoryGroupData.findChildCategory(cat);
      final group = CategoryGroupData.findGroupByChildCategory(cat);
      final childId = child?.id.trim().toLowerCase() ?? cat.trim().toLowerCase();
      final groupId = group?.id.trim().toLowerCase() ?? '';

      if (childId == 'salon' || childId == 'barber') {
        return Icons.content_cut;
      }
      if (childId == 'beauty-parlour' || childId == 'spa' || groupId == 'spa') {
        return Icons.spa_outlined;
      }
      if (childId == 'boutique') {
        return Icons.checkroom_outlined;
      }
      if (childId == 'dry-cleaner') {
        return Icons.local_laundry_service_outlined;
      }
      if (groupId == 'auto-care' ||
          childId == 'car-bike-washing' ||
          childId == 'car-bike-servicing' ||
          childId == 'car-bike-repairing' ||
          childId == 'car-bike-modification') {
        return Icons.directions_car_outlined;
      }
    }
    return Icons.storefront_outlined;
  }

  /// Initial optimistic header while live storefront details load.
  Widget _buildInitialLoadingContent(BuildContext context, ExploreShopItem initial) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(
          'Shop Details',
          style: AppTypography.titleLarge(AppColors.textInverse).copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        leading: _buildBackButton(context),
      ),
      body: SafeArea(
        child: ResponsiveContainer(
          maxWidth: 800,
          child: SingleChildScrollView(
            padding: AppSpacing.screenPadding,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildInitialHeroCard(context, initial),
                AppSpacing.gapVerticalMd,
                GlamCard(
                  padding: AppSpacing.paddingAllLg,
                  child: const Center(
                    child: GlamLoadingIndicator(message: 'Loading verified services & schedule...'),
                  ),
                ),
                AppSpacing.gapVerticalLg,
                _buildLocationCard(context, initial.address, initial.address.isNotEmpty),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildInitialHeroCard(BuildContext context, ExploreShopItem initial) {
    final heroIcon = _resolveStorefrontIcon(initial.categories);
    final initialCategoriesText = initial.categories.isNotEmpty
        ? initial.categories.join(' • ')
        : (initial.group.isNotEmpty && initial.group != 'General'
            ? initial.group
            : 'Partner Business');

    return GlamCard(
      padding: AppSpacing.paddingAllLg,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: AppColors.primaryContainer,
              borderRadius: AppRadius.borderMedium,
            ),
            child: Icon(heroIcon, color: AppColors.primary, size: 34),
          ),
          AppSpacing.gapHorizontalMd,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  initial.name,
                  style: AppTypography.headlineSmall(AppColors.textPrimary)
                      .copyWith(fontWeight: FontWeight.bold),
                ),
                AppSpacing.gapVerticalXxs,
                Text(
                  initialCategoriesText,
                  style: AppTypography.bodySmall(AppColors.secondaryDark)
                      .copyWith(fontWeight: FontWeight.w600),
                ),
                AppSpacing.gapVerticalXs,
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    if (initial.hasRealRating)
                      _buildRatingBadge(initial.rating, initial.hasRealRating, false),
                    const GlamStatusChip(
                      label: 'Connecting to business...',
                      variant: GlamStatusVariant.info,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Complete, authoritative live storefront view.
  Widget _buildStorefrontContent(
    BuildContext context,
    ShopStorefrontDetails storefront,
  ) {
    final hasAddress = storefront.address.trim().isNotEmpty;
    final isSaved = ref.watch(customerSavedShopsProvider).any(
          (s) => s.effectiveId == storefront.id || s.id == storefront.id,
        );

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(
          'Shop Details',
          style: AppTypography.titleLarge(AppColors.textInverse).copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        leading: _buildBackButton(context),
        actions: [
          IconButton(
            tooltip: isSaved ? 'Remove from Saved' : 'Save Shop',
            icon: Icon(
              isSaved ? Icons.favorite : Icons.favorite_border,
              color: isSaved ? AppColors.error : AppColors.textInverse,
            ),
            onPressed: () async {
              final syntheticShop = ExploreShopItem(
                id: storefront.id,
                name: storefront.name,
                address: storefront.address,
                rating: storefront.rating,
                group: storefront.categories.isNotEmpty
                    ? (CategoryGroupData.findGroupByChildCategory(storefront.categories.first)?.title ?? 'General')
                    : 'General',
                categories: storefront.categories.isNotEmpty
                    ? storefront.categories
                    : const ['Service Partner'],
                availability: storefront.canAcceptBookings ? 'Bookings Available' : 'Bookings Unavailable',
                queueInfo: storefront.canAcceptBookings ? 'Appointments Available' : 'Bookings Paused',
                hasRealRating: storefront.hasRealRating,
              );
              final wasSaved = isSaved;
              final success = await ref
                  .read(customerSavedShopsProvider.notifier)
                  .toggleSave(syntheticShop);
              if (!mounted) return;
              if (success) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      wasSaved
                          ? 'Removed "${storefront.name}" from favorites.'
                          : 'Saved "${storefront.name}" to favorites.',
                    ),
                    duration: const Duration(seconds: 1),
                  ),
                );
              }
            },
          ),
        ],
      ),
      body: SafeArea(
        child: ResponsiveContainer(
          maxWidth: 800,
          child: SingleChildScrollView(
            padding: AppSpacing.screenPadding,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // 1. SHOP IDENTITY HERO CARD
                _buildStorefrontHeroCard(context, storefront),
                AppSpacing.gapVerticalMd,

                // 2. PRIMARY BOOKING ENTRY POINT CARD
                _buildBookingActionCard(context, storefront),
                AppSpacing.gapVerticalLg,

                // 3. LOCATION & ADDRESS CARD
                _buildLocationCard(context, storefront.address, hasAddress),
                AppSpacing.gapVerticalLg,

                // 4. ABOUT & AMENITIES SECTION
                _buildAboutSection(context, storefront),
                AppSpacing.gapVerticalLg,

                // 5. WEEKLY OPERATING HOURS CARD
                _buildWeeklyHoursSection(context, storefront),
                AppSpacing.gapVerticalLg,

                // 6. CUSTOMER REVIEWS SECTION
                _buildReviewsSection(context, storefront),
                AppSpacing.gapVerticalXl,

                // 7. BRAND FOOTER
                const GlamBrandHeader(),
                AppSpacing.gapVerticalMd,
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStorefrontHeroCard(
    BuildContext context,
    ShopStorefrontDetails storefront,
  ) {
    final heroIcon = _resolveStorefrontIcon(storefront.categories);
    final categoriesText = storefront.categories.isNotEmpty
        ? storefront.categories.join(' • ')
        : (storefront.activeServices.isNotEmpty
            ? storefront.activeServices.map((s) => s.category).where((c) => c.isNotEmpty).toSet().join(' • ')
            : 'Partner Business');

    // Availability status chip label & variant reflecting genuine booking capability
    String availabilityLabel;
    GlamStatusVariant statusVariant;

    if (!storefront.operatingHoursConfirmed) {
      availabilityLabel = 'Hours Unconfirmed — Bookings Paused';
      statusVariant = GlamStatusVariant.warning;
    } else if (!storefront.timezoneConfirmed ||
        storefront.timezone == null ||
        storefront.timezone!.trim().isEmpty) {
      availabilityLabel = 'Schedule Verification in Progress';
      statusVariant = GlamStatusVariant.warning;
    } else if (storefront.activeServices.isEmpty) {
      availabilityLabel = 'Bookings Unavailable';
      statusVariant = GlamStatusVariant.warning;
    } else if (storefront.canAcceptBookings) {
      availabilityLabel = 'Bookings Available';
      statusVariant = GlamStatusVariant.info;
    } else {
      availabilityLabel = 'Bookings Unavailable';
      statusVariant = GlamStatusVariant.warning;
    }

    return GlamCard(
      padding: AppSpacing.paddingAllLg,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: AppColors.primaryContainer,
                  borderRadius: AppRadius.borderMedium,
                ),
                child: Icon(heroIcon, color: AppColors.primary, size: 34),
              ),
              AppSpacing.gapHorizontalMd,
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      storefront.name,
                      style: AppTypography.headlineSmall(AppColors.textPrimary)
                          .copyWith(fontWeight: FontWeight.bold),
                    ),
                    AppSpacing.gapVerticalXxs,
                    Text(
                      categoriesText,
                      style: AppTypography.bodySmall(AppColors.secondaryDark)
                          .copyWith(fontWeight: FontWeight.w600),
                    ),
                    if (storefront.serves != null && storefront.serves!.isNotEmpty) ...[
                      AppSpacing.gapVerticalXxs,
                      Text(
                        'Serves: ${storefront.serves}',
                        style: AppTypography.bodySmall(AppColors.textSecondary),
                      ),
                    ],
                    AppSpacing.gapVerticalXs,
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (storefront.hasRealRating)
                          _buildRatingBadge(storefront.rating, storefront.hasRealRating, false),
                        GlamStatusChip(
                          label: availabilityLabel,
                          variant: statusVariant,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildRatingBadge(String rating, bool hasRealRating, bool isMockData) {
    if (hasRealRating && !isMockData) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: AppColors.secondary.withValues(alpha: 0.15),
          borderRadius: AppRadius.borderSmall,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.star, color: AppColors.secondary, size: 14),
            const SizedBox(width: 4),
            Text(
              rating,
              style: AppTypography.labelSmall(AppColors.textPrimary)
                  .copyWith(fontWeight: FontWeight.bold),
            ),
          ],
        ),
      );
    }

    return const SizedBox.shrink();
  }

  Widget _buildBookingActionCard(
    BuildContext context,
    ShopStorefrontDetails storefront,
  ) {
    final canBook = storefront.canAcceptBookings;

    // Calculate starting price
    int minPaise = 0;
    if (storefront.activeServices.isNotEmpty) {
      final validPrices = storefront.activeServices.map((s) => s.pricePaise).where((p) => p > 0).toList();
      if (validPrices.isNotEmpty) {
        validPrices.sort();
        minPaise = validPrices.first;
      }
    }
    final startingPrice = minPaise > 0 ? '₹${(minPaise / 100).round()}' : null;

    String bookingDescription =
        'Select services, assign your preferred stylist, and schedule your appointment.';

    if (!storefront.operatingHoursConfirmed) {
      bookingDescription =
          'Online bookings are temporarily paused while operating hours verification is completed.';
    } else if (!storefront.timezoneConfirmed ||
        storefront.timezone == null ||
        storefront.timezone!.trim().isEmpty) {
      bookingDescription =
          'Online bookings are temporarily paused while timezone verification is completed.';
    } else if (storefront.activeServices.isEmpty) {
      bookingDescription =
          'This shop has not added any bookable services yet.';
    } else if (!canBook) {
      bookingDescription =
          'Online bookings are temporarily unavailable for this business.';
    }

    return GlamCard(
      color: AppColors.secondaryContainer.withValues(alpha: 0.25),
      borderColor: AppColors.secondary.withValues(alpha: 0.4),
      padding: AppSpacing.paddingAllMd,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Book Services & Digital Turn',
                      style: AppTypography.titleMedium(AppColors.textPrimary)
                          .copyWith(fontWeight: FontWeight.bold),
                    ),
                    AppSpacing.gapVerticalXxs,
                    Text(
                      bookingDescription,
                      style: AppTypography.bodySmall(AppColors.textSecondary),
                    ),
                  ],
                ),
              ),
              if (startingPrice != null && canBook) ...[
                AppSpacing.gapHorizontalSm,
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      'Starting from',
                      style: AppTypography.caption(AppColors.textSecondary).copyWith(fontSize: 10),
                    ),
                    Text(
                      startingPrice,
                      style: AppTypography.titleMedium(AppColors.primary)
                          .copyWith(fontWeight: FontWeight.w800),
                    ),
                  ],
                ),
              ],
            ],
          ),
          if (storefront.activeServices.isNotEmpty && canBook) ...[
            AppSpacing.gapVerticalSm,
            Text(
              '${storefront.activeServices.length} service options configured for online booking.',
              style: AppTypography.caption(AppColors.secondaryDark).copyWith(fontWeight: FontWeight.w600),
            ),
          ],
          AppSpacing.gapVerticalMd,
          GlamPrimaryButton(
            label: canBook ? 'View Services & Book' : 'Bookings Temporarily Unavailable',
            icon: Icon(
              canBook ? Icons.calendar_month_outlined : Icons.schedule_outlined,
              size: 18,
            ),
            onPressed: canBook
                ? () => _openBookingFlow(
                      context,
                      storefront.id,
                      storefront.name,
                      storefront.address,
                      '',
                      storefront.activeServices,
                    )
                : null,
          ),
        ],
      ),
    );
  }

  Widget _buildLocationCard(
    BuildContext context,
    String address,
    bool hasAddress,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const GlamSectionHeader(
          title: 'Location & Address',
          subtitle: 'Storefront location and navigation assistance',
        ),
        AppSpacing.gapVerticalSm,
        GlamCard(
          padding: AppSpacing.paddingAllMd,
          child: hasAddress
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: AppColors.primaryContainer,
                            borderRadius: AppRadius.borderSmall,
                          ),
                          child: const Icon(Icons.location_on, color: AppColors.primary, size: 20),
                        ),
                        AppSpacing.gapHorizontalSm,
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                address,
                                style: AppTypography.bodyMedium(AppColors.textPrimary)
                                    .copyWith(fontWeight: FontWeight.w600),
                              ),
                              AppSpacing.gapVerticalXxs,
                              Text(
                                'Verified storefront address',
                                style: AppTypography.caption(AppColors.textSecondary),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const Divider(height: AppSpacing.lg),
                    Row(
                      children: [
                        Expanded(
                          child: GlamOutlinedButton(
                            label: 'Copy Address',
                            icon: const Icon(Icons.copy, size: 16),
                            onPressed: () => _copyAddress(context, address),
                          ),
                        ),
                        AppSpacing.gapHorizontalSm,
                        Expanded(
                          child: GlamPrimaryButton(
                            label: 'Open in Maps',
                            icon: const Icon(Icons.map_outlined, size: 16),
                            onPressed: () => _openMapLocation(context, address),
                          ),
                        ),
                      ],
                    ),
                  ],
                )
              : Padding(
                  padding: AppSpacing.paddingAllSm,
                  child: Row(
                    children: [
                      const Icon(Icons.location_off_outlined, color: AppColors.textDisabled, size: 20),
                      AppSpacing.gapHorizontalSm,
                      Expanded(
                        child: Text(
                          'No physical address currently provided for this shop.',
                          style: AppTypography.bodySmall(AppColors.textSecondary),
                        ),
                      ),
                    ],
                  ),
                ),
        ),
      ],
    );
  }

  Widget _buildAboutSection(BuildContext context, ShopStorefrontDetails storefront) {
    final hasDescription = storefront.description != null && storefront.description!.trim().isNotEmpty;
    final hasAmenities = storefront.amenities.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const GlamSectionHeader(
          title: 'About the Business & Amenities',
          subtitle: 'Storefront narrative, customer environment, and comfort features',
        ),
        AppSpacing.gapVerticalSm,
        GlamCard(
          padding: AppSpacing.paddingAllMd,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (hasDescription)
                Text(
                  storefront.description!,
                  style: AppTypography.bodyMedium(AppColors.textPrimary),
                )
              else
                Text(
                  'No storefront bio has been provided by this partner business yet.',
                  style: AppTypography.bodySmall(AppColors.textSecondary),
                ),
              if (hasAmenities) ...[
                const Divider(height: AppSpacing.lg),
                Text(
                  'Amenities & Facilities',
                  style: AppTypography.titleSmall(AppColors.textPrimary),
                ),
                AppSpacing.gapVerticalXs,
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: storefront.amenities.map((a) {
                    return Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceVariant,
                        borderRadius: AppRadius.borderSmall,
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Text(
                        a,
                        style: AppTypography.labelSmall(AppColors.textPrimary),
                      ),
                    );
                  }).toList(),
                ),
              ] else ...[
                const Divider(height: AppSpacing.lg),
                Text(
                  'Amenities & Facilities',
                  style: AppTypography.titleSmall(AppColors.textPrimary),
                ),
                AppSpacing.gapVerticalXxs,
                Text(
                  'Specific on-site amenities are confirmed directly with the merchant.',
                  style: AppTypography.bodySmall(AppColors.textSecondary),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildWeeklyHoursSection(
    BuildContext context,
    ShopStorefrontDetails storefront,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const GlamSectionHeader(
          title: 'Weekly Operating Hours',
          subtitle: 'Standard recurring operating hours in shop-local time',
        ),
        AppSpacing.gapVerticalSm,
        GlamCard(
          padding: AppSpacing.paddingAllMd,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (!storefront.operatingHoursConfirmed) ...[
                Row(
                  children: [
                    const Icon(Icons.info_outline, color: AppColors.warning, size: 18),
                    AppSpacing.gapHorizontalXs,
                    Expanded(
                      child: Text(
                        'Operating hours not yet confirmed by the business.',
                        style: AppTypography.bodySmall(AppColors.textSecondary)
                            .copyWith(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              ] else if (storefront.weeklySchedule.isNotEmpty) ...[
                ...storefront.weeklySchedule.map((hour) {
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          hour.dayName,
                          style: AppTypography.bodySmall(AppColors.textPrimary)
                              .copyWith(fontWeight: FontWeight.w600),
                        ),
                        Text(
                          hour.formattedHours,
                          style: AppTypography.bodySmall(
                            hour.isClosed ? AppColors.textDisabled : AppColors.primary,
                          ).copyWith(
                            fontWeight: hour.isClosed ? FontWeight.normal : FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  );
                }),
              ] else ...[
                Text(
                  'Detailed daily hours are unavailable.',
                  style: AppTypography.bodySmall(AppColors.textSecondary),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildReviewsSection(
    BuildContext context,
    ShopStorefrontDetails storefront,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const GlamSectionHeader(
          title: 'Customer Reviews',
          subtitle: 'Authentic feedback from verified visits',
        ),
        AppSpacing.gapVerticalSm,
        GlamCard(
          padding: AppSpacing.paddingAllLg,
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.rate_review_outlined,
                  size: 40,
                  color: AppColors.textDisabled,
                ),
                AppSpacing.gapVerticalSm,
                Text(
                  'No Verified Customer Reviews Yet',
                  style: AppTypography.titleMedium(AppColors.textPrimary),
                ),
                AppSpacing.gapVerticalXs,
                Text(
                  'Customer reviews and ratings will appear here once completed appointments are verified for this business. GlamQ only publishes authentic feedback from verified customer visits.',
                  textAlign: TextAlign.center,
                  style: AppTypography.bodySmall(AppColors.textSecondary),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
