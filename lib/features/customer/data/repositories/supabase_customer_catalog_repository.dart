import 'dart:async';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../../core/errors/failure.dart';
import '../../../../core/utils/logger.dart';
import '../../domain/models/customer_catalog.dart';
import '../../domain/models/shop_storefront_details.dart';
import '../../domain/repositories/customer_catalog_repository.dart';

/// Supabase-backed live implementation of [CustomerCatalogRepository].
///
/// Queries `public.shops` and `public.services` directly using the configured [SupabaseClient].
/// Preserves real database primary keys for shops and services.
class SupabaseCustomerCatalogRepository implements CustomerCatalogRepository {
  final SupabaseClient _client;
  final Duration requestTimeout;

  SupabaseCustomerCatalogRepository(
    this._client, {
    this.requestTimeout = const Duration(seconds: 8),
  });

  @override
  Future<CustomerCatalog> getCatalog() async {
    try {
      // 1. Fetch shops and active services concurrently with strict timeout
      final shopsFuture = _client
          .from('shops')
          .select('id, name, address, rating, interaction_model')
          .order('created_at', ascending: false);

      final servicesFuture = _client
          .from('services')
          .select('id, shop_id, name, category, price_paise, duration_minutes, description, is_active')
          .eq('is_active', true)
          .order('created_at', ascending: true);

      final results = await Future.wait([shopsFuture, servicesFuture])
          .timeout(requestTimeout);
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
      if (e is TimeoutException) {
        throw const ServerFailure(
          message: 'Connection timed out while loading shop catalog. Please check your network and retry.',
        );
      }
      if (e is Failure) {
        rethrow;
      }
      throw ServerFailure(
        message: 'Failed to load shop catalog from server: ${e.toString().split('\n').first}',
      );
    }
  }

  @override
  Future<ShopStorefrontDetails> getShopStorefrontDetails(String shopId) async {
    try {
      final cleanId = shopId.trim();
      if (cleanId.isEmpty) {
        throw NotFoundFailure(message: 'Shop ID cannot be empty.');
      }

      // 1. Prefer an exact shop primary-key lookup first
      Map<String, dynamic>? shopRow = await _client
          .from('shops')
          .select('id, name, address, rating, interaction_model, description, amenities, operating_hours_confirmed, timezone, timezone_confirmed')
          .eq('id', cleanId)
          .maybeSingle()
          .timeout(requestTimeout) as Map<String, dynamic>?;

      // 2. If no exact ID match, perform a separate shop-name lookup
      if (shopRow == null) {
        // Pattern metacharacters (%, _, \) in ILIKE cannot be guaranteed literal-safe
        // across PostgREST filter encoding. Reject metacharacters in name lookup.
        if (cleanId.contains('%') || cleanId.contains('_') || cleanId.contains('\\')) {
          throw ServerFailure(
            message: 'Shop name lookup cannot contain pattern metacharacters ("%", "_", or "\\"). Please use the exact shop ID.',
            code: 'INVALID_SHOP_LOOKUP',
          );
        }

        final nameMatches = await _client
            .from('shops')
            .select('id, name, address, rating, interaction_model, description, amenities, operating_hours_confirmed, timezone, timezone_confirmed')
            .ilike('name', cleanId)
            .limit(2)
            .timeout(requestTimeout) as List;

        if (nameMatches.isEmpty) {
          throw NotFoundFailure(message: 'Shop $shopId not found.');
        }

        if (nameMatches.length > 1) {
          throw ServerFailure(
            message: 'Multiple shops found matching name "$cleanId". Please use the specific shop ID.',
            code: 'AMBIGUOUS_SHOP_NAME',
          );
        }

        final firstMatch = nameMatches.first;
        if (firstMatch is Map<String, dynamic>) {
          shopRow = firstMatch;
        } else {
          throw NotFoundFailure(message: 'Shop $shopId not found.');
        }
      }

      // 3. Validate resolved shop primary key strictly before dependent queries
      final rawId = shopRow['id'];
      if (rawId == null || rawId is! String) {
        throw const ServerFailure(
          message: 'Shop record is invalid: missing or invalid primary key.',
          code: 'INVALID_SHOP_DATA',
        );
      }

      final resolvedShopId = rawId.trim();
      if (resolvedShopId.isEmpty) {
        throw const ServerFailure(
          message: 'Shop record is invalid: blank primary key.',
          code: 'INVALID_SHOP_DATA',
        );
      }

      // 4. Query active services and weekly operating hours concurrently using the validated primary key
      final servicesFuture = _client
          .from('services')
          .select('id, shop_id, name, category, price_paise, duration_minutes, description, is_active')
          .eq('shop_id', resolvedShopId)
          .eq('is_active', true)
          .order('created_at', ascending: true);

      final hoursFuture = _client
          .from('shop_operating_hours')
          .select('shop_id, day_of_week, opening_time, closing_time, is_closed')
          .eq('shop_id', resolvedShopId)
          .order('day_of_week', ascending: true);

      final relatedResults = await Future.wait([servicesFuture, hoursFuture])
          .timeout(requestTimeout);

      final serviceRows = (relatedResults[0] as List).cast<Map<String, dynamic>>();
      final hoursRows = (relatedResults[1] as List).cast<Map<String, dynamic>>();

      return ShopStorefrontDetails.fromSupabase(
        shopRow: shopRow,
        serviceRows: serviceRows,
        operatingHoursRows: hoursRows,
      );
    } catch (e, stackTrace) {
      AppLogger.error(
        'Failed to fetch shop storefront details for $shopId: $e',
        e,
        stackTrace,
        'SupabaseCustomerCatalogRepository',
      );
      if (e is TimeoutException) {
        throw const ServerFailure(
          message: 'Connection timed out while loading shop details. Please check your network and retry.',
        );
      }
      if (e is Failure) {
        rethrow;
      }
      throw ServerFailure(
        message: 'Failed to load shop details: ${e.toString().split('\n').first}',
      );
    }
  }
}
