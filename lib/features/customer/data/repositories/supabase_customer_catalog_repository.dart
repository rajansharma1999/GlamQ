import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../../core/errors/failure.dart';
import '../../../../core/utils/logger.dart';
import '../../domain/models/customer_catalog.dart';
import '../../domain/repositories/customer_catalog_repository.dart';

/// Supabase-backed live implementation of [CustomerCatalogRepository].
///
/// Queries `public.shops` and `public.services` directly using the configured [SupabaseClient].
/// Preserves real database primary keys for shops and services.
class SupabaseCustomerCatalogRepository implements CustomerCatalogRepository {
  final SupabaseClient _client;

  SupabaseCustomerCatalogRepository(this._client);

  @override
  Future<CustomerCatalog> getCatalog() async {
    try {
      // 1. Fetch shops and active services concurrently
      final shopsFuture = _client
          .from('shops')
          .select('id, name, address, rating, interaction_model')
          .order('created_at', ascending: false);

      final servicesFuture = _client
          .from('services')
          .select('id, shop_id, name, category, price_paise, duration_minutes, description, is_active')
          .eq('is_active', true)
          .order('created_at', ascending: true);

      final results = await Future.wait([shopsFuture, servicesFuture]);
      final shopsRows = results[0] as List;
      final servicesRows = results[1] as List;

      // 2. Build map of shopId -> shopName for service label decoration
      final shopNameById = <String, String>{};
      for (final rawShop in shopsRows) {
        if (rawShop is Map<String, dynamic>) {
          final id = rawShop['id']?.toString() ?? '';
          final name = rawShop['name']?.toString() ?? '';
          if (id.isNotEmpty) shopNameById[id] = name;
        }
      }

      // 3. Map services and group by shop_id
      final servicesByShopId = <String, List<ExploreServiceItem>>{};
      final allServices = <ExploreServiceItem>[];

      for (final rawService in servicesRows) {
        if (rawService is Map<String, dynamic>) {
          final shopId = rawService['shop_id']?.toString() ?? '';
          final shopName = shopNameById[shopId] ?? 'Partner Shop';
          final service = ExploreServiceItem.fromSupabase(rawService, shopName: shopName);
          allServices.add(service);
          servicesByShopId.putIfAbsent(shopId, () => []).add(service);
        }
      }

      // 4. Map shops with their associated services
      final allShops = <ExploreShopItem>[];
      for (final rawShop in shopsRows) {
        if (rawShop is Map<String, dynamic>) {
          final shopId = rawShop['id']?.toString() ?? '';
          final shopServices = servicesByShopId[shopId] ?? [];
          final shop = ExploreShopItem.fromSupabase(rawShop, shopServices);
          allShops.add(shop);
        }
      }

      return CustomerCatalog(
        shops: allShops,
        services: allServices,
        isMockData: false,
      );
    } catch (e, stackTrace) {
      AppLogger.error(
        'Failed to fetch catalogue from Supabase: $e',
        e,
        stackTrace,
        'SupabaseCustomerCatalogRepository',
      );
      throw ServerFailure(message: 'Failed to load shop catalog from server: $e');
    }
  }
}
