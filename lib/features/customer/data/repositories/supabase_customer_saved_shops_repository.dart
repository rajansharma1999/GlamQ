import 'dart:async';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../../core/errors/failure.dart';
import '../../../../core/utils/logger.dart';
import '../../domain/models/customer_catalog.dart';
import '../../domain/repositories/customer_saved_shops_repository.dart';

/// Supabase-backed implementation of [CustomerSavedShopsRepository].
class SupabaseCustomerSavedShopsRepository implements CustomerSavedShopsRepository {
  final SupabaseClient _client;
  final Duration requestTimeout;

  SupabaseCustomerSavedShopsRepository(
    this._client, {
    this.requestTimeout = const Duration(seconds: 8),
  });

  @override
  Future<List<ExploreShopItem>> getSavedShops(String customerId) async {
    try {
      final res = await _client
          .from('customer_saved_shops')
          .select('shop_id, created_at, shops (id, name, address, rating, interaction_model)')
          .eq('customer_id', customerId)
          .order('created_at', ascending: false)
          .timeout(requestTimeout);

      final list = <ExploreShopItem>[];
      for (final row in res) {
        final shopData = row['shops'];
        if (shopData is Map<String, dynamic>) {
          list.add(ExploreShopItem.fromSupabase(shopData, const []));
        } else {
          final shopId = row['shop_id']?.toString() ?? '';
          if (shopId.isNotEmpty) {
            list.add(
              ExploreShopItem(
                id: shopId,
                name: 'Saved Shop ($shopId)',
                address: 'Partner Location',
                rating: '',
                hasRealRating: false,
                group: 'Hair & Skin',
                categories: const ['Services'],
                availability: 'Open',
                queueInfo: 'Walk-ins Welcome',
                servicesOffered: const [],
              ),
            );
          }
        }
      }
      return list;
    } catch (e, stackTrace) {
      AppLogger.error(
        'Failed to fetch saved shops: $e',
        e,
        stackTrace,
        'SupabaseCustomerSavedShopsRepository',
      );
      if (e is TimeoutException) {
        throw const ServerFailure(message: 'Connection timed out while loading saved shops.');
      }
      if (e is Failure) rethrow;
      throw ServerFailure(message: 'Failed to load saved shops: ${e.toString().split('\n').first}');
    }
  }

  @override
  Future<void> saveShop({
    required String customerId,
    required String shopId,
  }) async {
    try {
      await _client
          .from('customer_saved_shops')
          .upsert(
            {
              'customer_id': customerId,
              'shop_id': shopId,
            },
            onConflict: 'customer_id, shop_id',
            ignoreDuplicates: true,
          )
          .timeout(requestTimeout);
    } catch (e, stackTrace) {
      AppLogger.error(
        'Failed to save shop favorite: $e',
        e,
        stackTrace,
        'SupabaseCustomerSavedShopsRepository',
      );
      if (e is TimeoutException) {
        throw const ServerFailure(message: 'Connection timed out while saving shop favorite.');
      }
      if (e is Failure) rethrow;
      throw ServerFailure(message: 'Failed to save shop favorite: ${e.toString().split('\n').first}');
    }
  }

  @override
  Future<void> removeShop({
    required String customerId,
    required String shopId,
  }) async {
    try {
      await _client
          .from('customer_saved_shops')
          .delete()
          .eq('customer_id', customerId)
          .eq('shop_id', shopId)
          .timeout(requestTimeout);
    } catch (e, stackTrace) {
      AppLogger.error(
        'Failed to remove saved shop: $e',
        e,
        stackTrace,
        'SupabaseCustomerSavedShopsRepository',
      );
      if (e is TimeoutException) {
        throw const ServerFailure(message: 'Connection timed out while removing saved shop.');
      }
      if (e is Failure) rethrow;
      throw ServerFailure(message: 'Failed to remove saved shop: ${e.toString().split('\n').first}');
    }
  }
}
