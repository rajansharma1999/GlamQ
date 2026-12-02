import '../../../../core/errors/failure.dart';
import '../models/customer_catalog.dart';
import '../models/shop_storefront_details.dart';

/// Abstract repository defining the Customer Catalog data contract.
abstract class CustomerCatalogRepository {
  const CustomerCatalogRepository();

  /// Fetches available shops and active services.
  Future<CustomerCatalog> getCatalog();

  /// Fetches authoritative live storefront details for a specific shop.
  Future<ShopStorefrontDetails> getShopStorefrontDetails(String shopId) async {
    final catalog = await getCatalog();
    final trimmed = shopId.trim().toLowerCase();
    final shop = catalog.shops.firstWhere(
      (s) =>
          s.id.toLowerCase() == trimmed ||
          s.effectiveId.toLowerCase() == trimmed ||
          s.name.toLowerCase() == trimmed,
      orElse: () => throw NotFoundFailure(message: 'Shop $shopId not found.'),
    );
    final services = catalog.services
        .where(
          (s) =>
              (s.shopId.isNotEmpty && s.shopId.toLowerCase() == shop.id.toLowerCase()) ||
              (s.shopId.isNotEmpty && s.shopId.toLowerCase() == shop.effectiveId.toLowerCase()) ||
              (s.shopName.toLowerCase() == shop.name.toLowerCase()),
        )
        .toList();
    return ShopStorefrontDetails.fromExploreShopItem(
      shop,
      services,
      isMockData: catalog.isMockData,
    );
  }
}
