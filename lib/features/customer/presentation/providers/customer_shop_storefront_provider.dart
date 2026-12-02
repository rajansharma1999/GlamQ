import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../domain/models/shop_storefront_details.dart';
import 'customer_catalog_provider.dart';

/// Dedicated auto-dispose Riverpod provider for fetching authoritative live storefront details by shop ID.
///
/// Keeps the general Explore/Home customer catalog query lightweight while loading
/// full details (description, amenities, confirmed 7-day schedule, active services) on demand.
final customerShopStorefrontProvider =
    FutureProvider.autoDispose.family<ShopStorefrontDetails, String>((ref, shopId) async {
  final repository = ref.watch(customerCatalogRepositoryProvider);
  return repository.getShopStorefrontDetails(shopId);
});

