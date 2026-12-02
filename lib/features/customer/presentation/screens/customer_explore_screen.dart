import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../app/router.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_radius.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../app/theme/app_typography.dart';
import '../../../../core/errors/failure.dart';
import '../../../../core/utils/catalog_identifiers.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../shared/widgets/glam_button.dart';
import '../../../../shared/widgets/glam_card.dart';
import '../../../../shared/widgets/glam_section_header.dart';
import '../../../../shared/widgets/glam_text_field.dart';
import '../../domain/models/category_group.dart';
import '../../domain/models/customer_cart.dart';
import '../../domain/models/customer_catalog.dart';
import '../providers/customer_catalog_provider.dart';
import '../providers/customer_saved_shops_provider.dart';
import '../widgets/shop_services_modal.dart';

/// Customer Explore & Discovery Screen.
class CustomerExploreScreen extends ConsumerStatefulWidget {
  final String? initialCategory;
  final String? initialService;
  final String? initialShopId;

  const CustomerExploreScreen({
    super.key,
    this.initialCategory,
    this.initialService,
    this.initialShopId,
  });

  @override
  ConsumerState<CustomerExploreScreen> createState() => _CustomerExploreScreenState();
}

class _CustomerExploreScreenState extends ConsumerState<CustomerExploreScreen> {
  // Top-level filters (Hair & Skin, SPA, Clothing, Auto Care)
  static const List<String> _topLevelFilters = [
    'All',
    'Hair & Skin',
    'SPA',
    'Clothing',
    'Auto Care',
  ];

  late String _selectedTopGroup;
  String? _selectedChildCategory;
  String? _selectedServiceName;
  String? _selectedShopId;
  String _searchQuery = '';

  List<ExploreShopItem> _currentShops = const [];
  List<ExploreServiceItem> _currentServices = const [];

  @override
  void initState() {
    super.initState();
    _applyInitialState(widget.initialCategory, widget.initialService, widget.initialShopId);
  }

  @override
  void didUpdateWidget(covariant CustomerExploreScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialCategory != oldWidget.initialCategory ||
        widget.initialService != oldWidget.initialService ||
        widget.initialShopId != oldWidget.initialShopId) {
      setState(() {
        _applyInitialState(widget.initialCategory, widget.initialService, widget.initialShopId);
      });
    }
  }

  void _applyInitialState(String? category, String? service, [String? shopId]) {
    _selectedServiceName = service != null && service.trim().isNotEmpty ? service.trim() : null;
    _selectedShopId = shopId != null && shopId.trim().isNotEmpty ? shopId.trim() : null;

    if (category == null || category.trim().isEmpty || category.trim() == 'All') {
      _selectedTopGroup = 'All';
      _selectedChildCategory = null;
      return;
    }

    final trimmed = category.trim();

    // 1. Check if category passed is a top-level group directly
    final matchedTopGroup = _topLevelFilters.firstWhere(
      (g) => g.toLowerCase() == trimmed.toLowerCase(),
      orElse: () => '',
    );
    if (matchedTopGroup.isNotEmpty && matchedTopGroup != 'All') {
      _selectedTopGroup = matchedTopGroup;
      _selectedChildCategory = null;
      return;
    }

    // 2. Check if category is a child category (e.g. 'Car & Bike Servicing', 'Salon', 'SPA')
    final parentGroup = CategoryGroupData.findGroupByChildCategory(trimmed);
    if (parentGroup != null) {
      _selectedTopGroup = parentGroup.title;
      final matchedChild = parentGroup.categories.firstWhere(
        (c) =>
            c.name.toLowerCase() == trimmed.toLowerCase() ||
            c.id.toLowerCase() == trimmed.toLowerCase(),
        orElse: () => parentGroup.categories.first,
      );
      _selectedChildCategory = matchedChild.name;
      return;
    }

    _selectedTopGroup = 'All';
    _selectedChildCategory = null;
  }

  /// Maps underlying category names to concise filter chip labels.
  /// For Auto Care:
  /// - Car & Bike Washing → Washing
  /// - Car & Bike Servicing → Servicing
  /// - Car & Bike Repairing → Repairing
  /// - Car & Bike Modification → Modification
  String _getChildChipLabel(String group, String categoryName) {
    if (group == 'Auto Care') {
      switch (categoryName) {
        case 'Car & Bike Washing':
          return 'Washing';
        case 'Car & Bike Servicing':
          return 'Servicing';
        case 'Car & Bike Repairing':
          return 'Repairing';
        case 'Car & Bike Modification':
          return 'Modification';
        default:
          return categoryName;
      }
    }
    return categoryName;
  }

  /// Maps SPA service names to concise filter chip labels.
  String _getSpaChipLabel(String serviceName) {
    switch (serviceName) {
      case 'Full Body Massage':
        return 'Full Body';
      case 'Deep Tissue Massage':
        return 'Deep Tissue';
      case 'Aromatherapy Massage':
        return 'Aromatherapy';
      case 'Ayurvedic Massage':
        return 'Ayurvedic';
      case 'Hot Stone Massage':
        return 'Hot Stone';
      case 'Head & Neck Massage':
      case 'Head, Neck & Shoulder Massage':
        return 'Head & Neck';
      case 'Foot Massage':
        return 'Foot';
      case 'Couple Massage':
        return 'Couple';
      default:
        return serviceName;
    }
  }

  @override
  Widget build(BuildContext context) {
    final catalogAsync = ref.watch(customerCatalogProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(
          'Explore Services & Shops',
          style: AppTypography.titleLarge(AppColors.textInverse).copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        leading: (Navigator.of(context).canPop() || _selectedShopId != null)
            ? IconButton(
                icon: const Icon(Icons.arrow_back, color: AppColors.textInverse),
                tooltip: 'Back',
                onPressed: () {
                  if (Navigator.of(context).canPop()) {
                    Navigator.of(context).pop();
                  } else {
                    context.go('/customer/home');
                  }
                },
              )
            : null,
      ),
      body: SafeArea(
        child: ResponsiveContainer(
          maxWidth: 1040,
          child: catalogAsync.when(
            loading: () => const Center(
              child: Padding(
                padding: EdgeInsets.all(AppSpacing.xxl),
                child: CircularProgressIndicator(),
              ),
            ),
            error: (error, stack) => Center(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.xl),
                child: GlamCard(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.cloud_off_outlined, size: 48, color: AppColors.error),
                      AppSpacing.gapVerticalSm,
                      Text(
                        'Failed to load catalogue',
                        style: AppTypography.titleMedium(AppColors.textPrimary).copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      AppSpacing.gapVerticalXs,
                      Text(
                        error is Failure ? error.message : error.toString().split('\n').first,
                        textAlign: TextAlign.center,
                        style: AppTypography.bodySmall(AppColors.textSecondary),
                      ),
                      AppSpacing.gapVerticalMd,
                      GlamPrimaryButton(
                        label: 'Retry',
                        icon: const Icon(Icons.refresh, size: 16),
                        onPressed: () => ref.refresh(customerCatalogProvider),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            data: (catalog) {
              _currentShops = catalog.shops;
              _currentServices = catalog.services;

              final query = _searchQuery.trim().toLowerCase();

              // Helper to check if a service belongs to the selected shop
              bool serviceMatchesShop(ExploreServiceItem s, String shopId) {
                if (s.shopId.isNotEmpty && s.shopId == shopId) return true;
                final shop = catalog.shops.cast<ExploreShopItem?>().firstWhere(
                      (item) =>
                          item != null &&
                          (item.id == shopId ||
                              item.effectiveId == shopId ||
                              item.name.toLowerCase() == shopId.toLowerCase()),
                      orElse: () => null,
                    );
                if (shop != null && s.shopName.toLowerCase() == shop.name.toLowerCase()) {
                  return true;
                }
                return false;
              }

              // Helper to check if a shop matches the selected shop ID
              bool shopMatchesShopId(ExploreShopItem shop, String shopId) {
                return shop.id == shopId ||
                    shop.effectiveId == shopId ||
                    shop.name.toLowerCase() == shopId.toLowerCase();
              }

              final matchingShop = _selectedShopId != null
                  ? catalog.shops.cast<ExploreShopItem?>().firstWhere(
                        (s) => s != null && shopMatchesShopId(s, _selectedShopId!),
                        orElse: () => null,
                      )
                  : null;
              final matchingShopName = matchingShop?.name;

              // 1. Filter services based on group, category, specific service selection, shopId, and search query
              final filteredServices = catalog.services.where((s) {
                if (_selectedShopId != null && !serviceMatchesShop(s, _selectedShopId!)) {
                  return false;
                }
                if (_selectedTopGroup != 'All' && s.group != _selectedTopGroup) {
                  return false;
                }
                if (_selectedChildCategory != null && s.category != _selectedChildCategory) {
                  return false;
                }
                if (_selectedServiceName != null &&
                    !s.name.toLowerCase().contains(_selectedServiceName!.toLowerCase())) {
                  return false;
                }
                if (query.isNotEmpty) {
                  final match = s.name.toLowerCase().contains(query) ||
                      s.shopName.toLowerCase().contains(query) ||
                      s.category.toLowerCase().contains(query);
                  if (!match) return false;
                }
                return true;
              }).toList();

              // 2. Filter shops based on group, category, matching service offerings, shopId, and search query
              final filteredShops = catalog.shops.where((shop) {
                if (_selectedShopId != null && !shopMatchesShopId(shop, _selectedShopId!)) {
                  return false;
                }
                if (_selectedTopGroup != 'All' && shop.group != _selectedTopGroup) {
                  return false;
                }
                if (_selectedChildCategory != null &&
                    !shop.categories.contains(_selectedChildCategory)) {
                  return false;
                }
                if (_selectedServiceName != null) {
                  final offersService = shop.servicesOffered.any(
                    (s) => s.toLowerCase().contains(_selectedServiceName!.toLowerCase()),
                  );
                  if (!offersService) return false;
                }
                if (query.isNotEmpty) {
                  final match = shop.name.toLowerCase().contains(query) ||
                      shop.address.toLowerCase().contains(query) ||
                      shop.categories.any((c) => c.toLowerCase().contains(query)) ||
                      shop.servicesOffered.any((s) => s.toLowerCase().contains(query));
                  if (!match) return false;
                }
                return true;
              }).toList();

              final activeGroupModel = _selectedTopGroup != 'All'
                  ? CategoryGroupData.findByTitle(_selectedTopGroup)
                  : null;

              return SingleChildScrollView(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.md,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // 1. Search Bar
                GlamTextField(
                  hintText: 'Search shops, services, or areas',
                  prefixIcon: const Icon(Icons.search, size: 20),
                  onChanged: (val) {
                    setState(() {
                      _searchQuery = val;
                    });
                  },
                ),
                AppSpacing.gapVerticalSm,

                // 2. Top-Level Category Filter Chips
                ScrollConfiguration(
                  behavior: ScrollConfiguration.of(context).copyWith(
                    dragDevices: {
                      PointerDeviceKind.touch,
                      PointerDeviceKind.mouse,
                      PointerDeviceKind.trackpad,
                      PointerDeviceKind.stylus,
                    },
                  ),
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    clipBehavior: Clip.none,
                    physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
                    child: Row(
                      children: _topLevelFilters.map((group) {
                        final isSelected = _selectedTopGroup == group;
                        return Padding(
                          padding: const EdgeInsets.only(right: AppSpacing.xs),
                          child: FilterChip(
                            label: Text(group),
                            selected: isSelected,
                            onSelected: (selected) {
                              if (selected) {
                                setState(() {
                                  _selectedTopGroup = group;
                                  _selectedChildCategory = null;
                                  _selectedServiceName = null;
                                });
                              }
                            },
                            backgroundColor: AppColors.surface,
                            selectedColor: AppColors.primaryContainer,
                            labelStyle: AppTypography.labelMedium(
                              isSelected ? AppColors.primaryDark : AppColors.textSecondary,
                            ).copyWith(
                              fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                            ),
                            shape: AppRadius.shapePill,
                            side: BorderSide(
                              color: isSelected ? AppColors.primary : AppColors.border,
                              width: 1,
                            ),
                            showCheckmark: false,
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                ),

                // 3. Child Category Filter Sub-Chips (always shown when a group is active)
                if (activeGroupModel != null) ...[
                  AppSpacing.gapVerticalXs,
                  ScrollConfiguration(
                    behavior: ScrollConfiguration.of(context).copyWith(
                      dragDevices: {
                        PointerDeviceKind.touch,
                        PointerDeviceKind.mouse,
                        PointerDeviceKind.trackpad,
                        PointerDeviceKind.stylus,
                      },
                    ),
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      clipBehavior: Clip.none,
                      physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
                      padding: const EdgeInsets.only(right: AppSpacing.md),
                      child: Row(
                        children: [
                          if (_selectedTopGroup == 'SPA') ...[
                            Padding(
                              padding: const EdgeInsets.only(right: AppSpacing.xs),
                              child: FilterChip(
                                label: const Text('All SPA'),
                                selected: _selectedServiceName == null,
                                onSelected: (selected) {
                                  if (selected) {
                                    setState(() {
                                      _selectedServiceName = null;
                                      _selectedChildCategory = null;
                                    });
                                  }
                                },
                                backgroundColor: AppColors.surface,
                                selectedColor: AppColors.secondaryContainer,
                                labelStyle: AppTypography.labelSmall(
                                  _selectedServiceName == null
                                      ? AppColors.secondaryDark
                                      : AppColors.textSecondary,
                                ).copyWith(
                                  fontWeight: _selectedServiceName == null
                                      ? FontWeight.bold
                                      : FontWeight.w500,
                                ),
                                shape: AppRadius.shapePill,
                                side: BorderSide(
                                  color: _selectedServiceName == null
                                      ? AppColors.secondary
                                      : AppColors.border,
                                  width: 1,
                                ),
                                showCheckmark: false,
                              ),
                            ),
                            ...activeGroupModel.categories.first.services.map((service) {
                              final isServiceSelected = _selectedServiceName != null &&
                                  _selectedServiceName!.toLowerCase() == service.name.toLowerCase();
                              final chipLabel = _getSpaChipLabel(service.name);
                              return Padding(
                                padding: const EdgeInsets.only(right: AppSpacing.xs),
                                child: FilterChip(
                                  label: Text(chipLabel),
                                  selected: isServiceSelected,
                                  onSelected: (selected) {
                                    setState(() {
                                      _selectedServiceName = selected ? service.name : null;
                                      _selectedChildCategory = null;
                                    });
                                  },
                                  backgroundColor: AppColors.surface,
                                  selectedColor: AppColors.primaryContainer,
                                  labelStyle: AppTypography.labelSmall(
                                    isServiceSelected
                                        ? AppColors.primaryDark
                                        : AppColors.textSecondary,
                                  ).copyWith(
                                    fontWeight:
                                        isServiceSelected ? FontWeight.bold : FontWeight.w500,
                                  ),
                                  shape: AppRadius.shapePill,
                                  side: BorderSide(
                                    color: isServiceSelected
                                        ? AppColors.primary
                                        : AppColors.border,
                                    width: 1,
                                  ),
                                  showCheckmark: false,
                                ),
                              );
                            }),
                          ] else ...[
                            Padding(
                              padding: const EdgeInsets.only(right: AppSpacing.xs),
                              child: FilterChip(
                                label: Text('All $_selectedTopGroup'),
                                selected: _selectedChildCategory == null,
                                onSelected: (selected) {
                                  if (selected) {
                                    setState(() {
                                      _selectedChildCategory = null;
                                      _selectedServiceName = null;
                                    });
                                  }
                                },
                                backgroundColor: AppColors.surface,
                                selectedColor: AppColors.secondaryContainer,
                                labelStyle: AppTypography.labelSmall(
                                  _selectedChildCategory == null
                                      ? AppColors.secondaryDark
                                      : AppColors.textSecondary,
                                ).copyWith(
                                  fontWeight: _selectedChildCategory == null
                                      ? FontWeight.bold
                                      : FontWeight.w500,
                                ),
                                shape: AppRadius.shapePill,
                                side: BorderSide(
                                  color: _selectedChildCategory == null
                                      ? AppColors.secondary
                                      : AppColors.border,
                                  width: 1,
                                ),
                                showCheckmark: false,
                              ),
                            ),
                            ...activeGroupModel.categories.map((child) {
                              final isChildSelected = _selectedChildCategory == child.name;
                              final chipLabel = _getChildChipLabel(_selectedTopGroup, child.name);
                              return Padding(
                                padding: const EdgeInsets.only(right: AppSpacing.xs),
                                child: FilterChip(
                                  label: Text(chipLabel),
                                  selected: isChildSelected,
                                  onSelected: (selected) {
                                    setState(() {
                                      _selectedChildCategory = selected ? child.name : null;
                                      _selectedServiceName = null;
                                    });
                                  },
                                  backgroundColor: AppColors.surface,
                                  selectedColor: AppColors.primaryContainer,
                                  labelStyle: AppTypography.labelSmall(
                                    isChildSelected
                                        ? AppColors.primaryDark
                                        : AppColors.textSecondary,
                                  ).copyWith(
                                    fontWeight:
                                        isChildSelected ? FontWeight.bold : FontWeight.w500,
                                  ),
                                  shape: AppRadius.shapePill,
                                  side: BorderSide(
                                    color: isChildSelected
                                        ? AppColors.primary
                                        : AppColors.border,
                                    width: 1,
                                  ),
                                  showCheckmark: false,
                                ),
                              );
                            }),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],

                // 4. Active Filter Pill Indicators (Service & Shop)
                if (_selectedShopId != null || _selectedServiceName != null) ...[
                  AppSpacing.gapVerticalSm,
                  Wrap(
                    spacing: AppSpacing.xs,
                    runSpacing: AppSpacing.xs,
                    children: [
                      if (_selectedShopId != null)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: AppColors.primaryContainer,
                            borderRadius: AppRadius.borderPill,
                            border: Border.all(color: AppColors.primary, width: 1),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.storefront_outlined, size: 14, color: AppColors.primaryDark),
                              AppSpacing.gapHorizontalXxs,
                              Text(
                                'Shop: ${matchingShopName ?? _selectedShopId}',
                                style: AppTypography.labelSmall(AppColors.primaryDark).copyWith(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              AppSpacing.gapHorizontalXxs,
                              InkWell(
                                onTap: () {
                                  setState(() => _selectedShopId = null);
                                },
                                child: const Icon(Icons.close, size: 14, color: AppColors.primaryDark),
                              ),
                            ],
                          ),
                        ),
                      if (_selectedServiceName != null)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: AppColors.secondaryContainer,
                            borderRadius: AppRadius.borderPill,
                            border: Border.all(color: AppColors.secondary, width: 1),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.check, size: 14, color: AppColors.secondaryDark),
                              AppSpacing.gapHorizontalXxs,
                              Text(
                                'Service: $_selectedServiceName',
                                style: AppTypography.labelSmall(AppColors.secondaryDark).copyWith(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              AppSpacing.gapHorizontalXxs,
                              InkWell(
                                onTap: () {
                                  setState(() => _selectedServiceName = null);
                                },
                                child: const Icon(Icons.close, size: 14, color: AppColors.secondaryDark),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ],
                AppSpacing.gapVerticalMd,

                // 5. SERVICES DIRECTORY (Compact Cards)
                const GlamSectionHeader(
                  title: 'Services',
                  subtitle: 'Clear price, duration, and availability',
                ),
                AppSpacing.gapVerticalSm,

                if (filteredServices.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
                    child: GlamCard(
                      padding: AppSpacing.paddingAllMd,
                      child: Center(
                        child: Text(
                          _selectedShopId != null
                              ? 'No active services currently available for this shop.'
                              : 'No services found matching this filter.',
                          style: AppTypography.bodySmall(AppColors.textSecondary),
                        ),
                      ),
                    ),
                  )
                else
                  ...filteredServices.map((item) => Padding(
                        padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                        child: _buildServiceCard(context, item),
                      )),
                AppSpacing.gapVerticalLg,

                // 6. NEARBY SHOPS DIRECTORY (Brought higher on page with compact hierarchy)
                const GlamSectionHeader(
                  title: 'Nearby Shops',
                  subtitle: 'Browse shops with live queue updates',
                ),
                AppSpacing.gapVerticalSm,

                if (filteredShops.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
                    child: GlamCard(
                      padding: AppSpacing.paddingAllMd,
                      child: Center(
                        child: Text(
                          'No shops found matching this filter.',
                          style: AppTypography.bodySmall(AppColors.textSecondary),
                        ),
                      ),
                    ),
                  )
                else
                  ...filteredShops.map((shop) {
                    final matchingService = _selectedServiceName != null
                        ? catalog.services.cast<ExploreServiceItem?>().firstWhere(
                            (s) =>
                                s != null &&
                                s.shopName == shop.name &&
                                s.name
                                    .toLowerCase()
                                    .contains(_selectedServiceName!.toLowerCase()),
                            orElse: () => null,
                          )
                        : null;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                      child: _buildShopListing(
                        shop: shop,
                        matchingService: matchingService,
                      ),
                    );
                  }),

                // Bottom safe space
                const SizedBox(height: 64),
              ],
            ),
          );
        },
      ),
    ),
  ),
);
  }

  /// Compact Service Card with balanced desktop/mobile responsiveness.
  /// Desktop hierarchy:
  /// LEFT: icon, service name, shop name
  /// MIDDLE: duration, availability
  /// RIGHT: price, primary CTA
  Widget _buildServiceCard(BuildContext context, ExploreServiceItem item) {
    final isMobile = context.isMobile;

    if (!isMobile) {
      // Desktop / Tablet Compact Layout
      return GlamCard(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            // Icon
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: AppColors.surfaceVariant,
                borderRadius: AppRadius.borderMedium,
              ),
              child: Icon(item.icon, color: AppColors.primary, size: 20),
            ),
            AppSpacing.gapHorizontalMd,

            // Content body
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Row 1: Service Name (Left) + Price (Right)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          item.name,
                          style: AppTypography.titleMedium(AppColors.textPrimary).copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      AppSpacing.gapHorizontalMd,
                      Text(
                        item.price,
                        style: AppTypography.titleMedium(AppColors.primary).copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                  AppSpacing.gapVerticalXxs,

                  // Row 2: Shop name & duration & availability (Left/Middle) + Primary CTA (Right)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Flexible(
                        flex: 2,
                        child: Text(
                          item.shopName,
                          style: AppTypography.bodySmall(AppColors.textSecondary),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      AppSpacing.gapHorizontalSm,
                      const Text(
                        '·',
                        style: TextStyle(color: AppColors.textSecondary, fontWeight: FontWeight.bold),
                      ),
                      AppSpacing.gapHorizontalSm,
                      const Icon(Icons.timer_outlined, size: 12, color: AppColors.textSecondary),
                      AppSpacing.gapHorizontalXxs,
                      Text(
                        item.duration,
                        style: AppTypography.caption(AppColors.textSecondary).copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      AppSpacing.gapHorizontalSm,
                      const Text(
                        '·',
                        style: TextStyle(color: AppColors.textSecondary, fontWeight: FontWeight.bold),
                      ),
                      AppSpacing.gapHorizontalSm,
                      Expanded(
                        flex: 3,
                        child: Text(
                          item.queueState,
                          style: AppTypography.caption(AppColors.secondaryDark).copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      AppSpacing.gapHorizontalMd,
                      GlamPrimaryButton(
                        label: item.serviceMode.actionLabel,
                        icon: Icon(item.serviceMode.actionIcon, size: 14),
                        isFullWidth: false,
                        onPressed: () => _openServiceShopModal(context, item),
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

    // Mobile Stacked Layout (stacks naturally, no horizontal flex squeeze)
    return GlamCard(
      padding: const EdgeInsets.all(AppSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: AppColors.surfaceVariant,
                  borderRadius: AppRadius.borderMedium,
                ),
                child: Icon(item.icon, color: AppColors.primary, size: 18),
              ),
              AppSpacing.gapHorizontalSm,
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.name,
                      style: AppTypography.titleSmall(AppColors.textPrimary).copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    AppSpacing.gapVerticalXxs,
                    Text(
                      item.shopName,
                      style: AppTypography.caption(AppColors.textSecondary),
                    ),
                  ],
                ),
              ),
              AppSpacing.gapHorizontalSm,
              Text(
                item.price,
                style: AppTypography.titleMedium(AppColors.primary).copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          AppSpacing.gapVerticalSm,
          Row(
            children: [
              const Icon(Icons.timer_outlined, size: 12, color: AppColors.textSecondary),
              AppSpacing.gapHorizontalXxs,
              Text(
                item.duration,
                style: AppTypography.caption(AppColors.textSecondary).copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              AppSpacing.gapHorizontalSm,
              const Text(
                '·',
                style: TextStyle(color: AppColors.textSecondary, fontWeight: FontWeight.bold),
              ),
              AppSpacing.gapHorizontalSm,
              Expanded(
                child: Text(
                  item.queueState,
                  style: AppTypography.caption(AppColors.secondaryDark).copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          AppSpacing.gapVerticalSm,
          GlamPrimaryButton(
            label: item.serviceMode.actionLabel,
            icon: Icon(item.serviceMode.actionIcon, size: 16),
            isFullWidth: true,
            onPressed: () => _openServiceShopModal(context, item),
          ),
        ],
      ),
    );
  }

  /// Compact Nearby Shop Listing adhering to the exact visual hierarchy:
  /// 1. Shop name & Rating
  /// 2. Relevant categories / services & Clientele
  /// 3. Location + distance
  /// 4. Service-specific treatment info or starting price
  /// 5. Provider-configured therapist preference (if offered)
  /// 6. Queue / availability & Primary shop action [ Book Appointment / View Shop ]
  Widget _buildShopListing({
    required ExploreShopItem shop,
    required ExploreServiceItem? matchingService,
  }) {
    final isSpa = shop.group == 'SPA';
    final isSaved = ref.watch(customerSavedShopsProvider).any(
          (s) => s.effectiveId == shop.effectiveId || s.id == shop.id,
        );

    return GlamCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. Shop name & Rating
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  shop.name,
                  style: AppTypography.titleMedium(AppColors.textPrimary).copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              AppSpacing.gapHorizontalXs,
              InkWell(
                onTap: () async {
                  final wasSaved = isSaved;
                  final success = await ref.read(customerSavedShopsProvider.notifier).toggleSave(shop);
                  if (!mounted) return;
                  if (success) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          wasSaved
                              ? 'Removed "${shop.name}" from saved shops.'
                              : 'Saved "${shop.name}" to favorites.',
                        ),
                        duration: const Duration(seconds: 1),
                      ),
                    );
                  } else {
                    final err = ref.read(customerSavedShopsProvider.notifier).errorMessage ?? 'Failed to update favorites.';
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(err),
                        backgroundColor: AppColors.error,
                        duration: const Duration(seconds: 2),
                      ),
                    );
                  }
                },
                borderRadius: AppRadius.borderSmall,
                child: Padding(
                  padding: const EdgeInsets.all(2),
                  child: Icon(
                    isSaved ? Icons.favorite : Icons.favorite_border,
                    size: 18,
                    color: isSaved ? AppColors.error : AppColors.textSecondary,
                  ),
                ),
              ),
              if (shop.hasRealRating) ...[
                AppSpacing.gapHorizontalXs,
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
                        style: AppTypography.labelSmall(AppColors.secondaryDark).copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
          AppSpacing.gapVerticalXxs,

          // 2. Relevant categories / services & Clientele badge
          Row(
            children: [
              Expanded(
                child: Text(
                  shop.categories.isNotEmpty ? shop.categories.join(' · ') : 'Service Partner',
                  style: AppTypography.labelSmall(AppColors.secondaryDark).copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (shop.serves != null) ...[
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceVariant,
                    borderRadius: AppRadius.borderSmall,
                  ),
                  child: Text(
                    'Serves: ${shop.serves}',
                    style: AppTypography.caption(AppColors.textSecondary).copyWith(
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ],
          ),
          AppSpacing.gapVerticalXxs,

          // 3. Location + distance
          Row(
            children: [
              const Icon(
                Icons.location_on_outlined,
                size: 13,
                color: AppColors.textSecondary,
              ),
              AppSpacing.gapHorizontalXxs,
              Expanded(
                child: Text(
                  shop.address,
                  style: AppTypography.caption(AppColors.textSecondary),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),

          // 4. Selected Service Offer or Starting Price
          if (isSpa && matchingService != null) ...[
            AppSpacing.gapVerticalXs,
            Container(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: 6),
              decoration: BoxDecoration(
                color: AppColors.primaryContainer.withValues(alpha: 0.35),
                borderRadius: AppRadius.borderSmall,
                border: Border.all(color: AppColors.primary.withValues(alpha: 0.2)),
              ),
              child: Row(
                children: [
                  Icon(
                    isSpa ? Icons.spa_outlined : Icons.check_circle_outline,
                    size: 14,
                    color: AppColors.primary,
                  ),
                  AppSpacing.gapHorizontalXs,
                  Expanded(
                    child: Text(
                      '${matchingService.name} • ${matchingService.price} (${matchingService.duration})',
                      style: AppTypography.caption(AppColors.primaryDark).copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ] else if (shop.startingPrice != null) ...[
            AppSpacing.gapVerticalXxs,
            Text(
              'Starting from ${shop.startingPrice}${shop.duration != null ? ' • ${shop.duration}' : ''}',
              style: AppTypography.caption(AppColors.textSecondary).copyWith(
                fontWeight: FontWeight.w500,
              ),
            ),
          ],

          // 5. Optional Therapist Preference Notice (Provider-configured)
          if (shop.hasTherapistPreference) ...[
            AppSpacing.gapVerticalXxs,
            Row(
              children: [
                const Icon(Icons.person_pin_outlined, size: 12, color: AppColors.textSecondary),
                AppSpacing.gapHorizontalXxs,
                Expanded(
                  child: Text(
                    'Therapist preference available (male/female)',
                    style: AppTypography.caption(AppColors.textSecondary).copyWith(
                      fontSize: 10,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ],
          AppSpacing.gapVerticalSm,

          // 6. Queue / availability & Primary Action
          _buildShopActionRow(
            context: context,
            shop: shop,
            matchingService: matchingService,
            isSpa: isSpa,
          ),
        ],
      ),
    );
  }

  Widget _buildShopActionRow({
    required BuildContext context,
    required ExploreShopItem shop,
    required ExploreServiceItem? matchingService,
    required bool isSpa,
  }) {
    final availabilityInfo =
        (isSpa && matchingService != null) ? matchingService.queueState : shop.queueInfo;
    final isWashing = shop.categories.any((c) => c.contains('Washing'));
    final actionLabel = isSpa ? 'Book Appointment' : (isWashing ? 'Join Queue' : 'View Shop');
    final actionIcon = isSpa
        ? Icons.calendar_month_outlined
        : (isWashing ? Icons.queue : Icons.arrow_forward);

    final statusWidget = Container(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.secondaryContainer.withValues(alpha: 0.35),
        borderRadius: AppRadius.borderMedium,
        border: Border.all(color: AppColors.secondary.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isSpa ? Icons.calendar_today_outlined : Icons.queue,
            color: AppColors.secondaryDark,
            size: 14,
          ),
          AppSpacing.gapHorizontalXs,
          Expanded(
            child: Text(
              availabilityInfo,
              style: AppTypography.caption(AppColors.textPrimary).copyWith(
                fontWeight: FontWeight.w700,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );

    final buttonWidget = GlamPrimaryButton(
      label: actionLabel,
      icon: Icon(actionIcon, size: 14),
      isFullWidth: context.isMobile,
      onPressed: () {
        if (actionLabel == 'View Shop') {
          context.push(
            AppRoutes.customerShopDetailPath(shop.effectiveId),
            extra: shop,
          );
          return;
        }
        _openShopServicesModal(
          context,
          shop,
          preselectedServiceName: matchingService?.name,
        );
      },
    );

    if (context.isMobile) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          statusWidget,
          AppSpacing.gapVerticalSm,
          buttonWidget,
        ],
      );
    } else {
      return Row(
        children: [
          Expanded(child: statusWidget),
          AppSpacing.gapHorizontalMd,
          buttonWidget,
        ],
      );
    }
  }

  void _openServiceShopModal(BuildContext context, ExploreServiceItem item) {
    final matchingShop = _currentShops.firstWhere(
      (s) => (s.id.isNotEmpty && s.id == item.shopId) || s.name.toLowerCase() == item.shopName.toLowerCase(),
      orElse: () => ExploreShopItem(
        id: item.shopId,
        name: item.shopName,
        address: 'Indiranagar, Bangalore',
        rating: '0.0',
        hasRealRating: false,
        group: item.group,
        categories: [item.category],
        availability: item.queueState,
        queueInfo: item.queueState,
        servicesOffered: [item.name],
      ),
    );
    _openShopServicesModal(context, matchingShop, preselectedServiceName: item.name);
  }

  void _openShopServicesModal(
    BuildContext context,
    ExploreShopItem shop, {
    String? preselectedServiceName,
  }) {
    final targetShopRawId = shop.id.trim();
    final targetShopEffectiveId = shop.effectiveId.trim();
    final targetShopName = shop.name.trim().toLowerCase();

    final validServices = _currentServices.where((s) {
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
      final numericString = s.price.replaceAll(RegExp(r'[^0-9]'), '');
      final rupees = int.tryParse(numericString) ?? 350;
      final durationMins =
          int.tryParse(s.duration.replaceAll(RegExp(r'[^0-9]'), '')) ?? 30;
      return CustomerCartItem(
        serviceId: s.effectiveId,
        serviceName: s.name,
        pricePaise: s.pricePaise > 0 ? s.pricePaise : rupees * 100,
        durationMinutes: s.durationMinutes > 0 ? s.durationMinutes : durationMins,
        category: s.category,
        description: s.description ?? ' • ',
      );
    }).toList();

    String? preselectedId;
    if (preselectedServiceName != null) {
      final match = shopServices.firstWhere(
        (s) => s.serviceName
            .toLowerCase()
            .contains(preselectedServiceName.toLowerCase()),
        orElse: () => shopServices.first,
      );
      preselectedId = match.serviceId;
    }

    ShopServicesModal.show(
      context,
      shopId: shop.effectiveId,
      shopName: shop.name,
      shopAddress: shop.address,
      shopRating: '',
      availableServices: shopServices,
      preselectedServiceId: preselectedId,
    );
  }
}
