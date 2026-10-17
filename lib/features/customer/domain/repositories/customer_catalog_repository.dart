import '../models/customer_catalog.dart';

/// Abstract repository defining the Customer Catalog data contract.
abstract class CustomerCatalogRepository {
  /// Fetches available shops and active services.
  Future<CustomerCatalog> getCatalog();
}
