import '../models/customer_catalog.dart';

/// Contract for managing customer saved / favorite shops.
abstract class CustomerSavedShopsRepository {
  /// Fetches saved shops for the specified customer ID.
  Future<List<ExploreShopItem>> getSavedShops(String customerId);

  /// Saves a shop to the customer's favorites.
  Future<void> saveShop({
    required String customerId,
    required String shopId,
  });

  /// Removes a shop from the customer's favorites.
  Future<void> removeShop({
    required String customerId,
    required String shopId,
  });
}
