/// Canonical identifier utilities for GlamQ shops and services.
///
/// Ensures deterministic mapping between UI catalog strings and database primary keys.
class CatalogIdentifiers {
  CatalogIdentifiers._();

  /// Returns canonical database shop ID from human-readable shop name.
  ///
  /// Example: 'Urban Gents Barber' -> 'urban_gents_barber'
  /// Example: 'Glow & Go Salon' -> 'glow_and_go_salon'
  static String canonicalShopId(String shopName) {
    return shopName
        .toLowerCase()
        .replaceAll('&', 'and')
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
  }

  /// Returns canonical database service ID from shop name and service name.
  ///
  /// Example: ('Speedy Auto Care', 'Oil Change') -> 'srv_speedy_auto_care_oil_change'
  static String canonicalServiceId(String shopName, String serviceName) {
    final shop = canonicalShopId(shopName);
    final svc = serviceName
        .toLowerCase()
        .replaceAll('&', 'and')
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    return 'srv_${shop}_$svc';
  }
}
