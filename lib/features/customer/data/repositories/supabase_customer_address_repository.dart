import 'dart:async';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../../core/errors/failure.dart';
import '../../../../core/utils/logger.dart';
import '../../domain/models/customer_address.dart';
import '../../domain/repositories/customer_address_repository.dart';

/// Supabase-backed implementation of [CustomerAddressRepository].
class SupabaseCustomerAddressRepository implements CustomerAddressRepository {
  final SupabaseClient _client;
  final Duration requestTimeout;

  SupabaseCustomerAddressRepository(
    this._client, {
    this.requestTimeout = const Duration(seconds: 8),
  });

  @override
  Future<List<CustomerAddress>> getAddresses(String customerId) async {
    try {
      final res = await _client
          .from('customer_addresses')
          .select()
          .eq('customer_id', customerId)
          .order('created_at', ascending: false)
          .timeout(requestTimeout);

      return res.map(CustomerAddress.fromMap).toList();
    } catch (e, stackTrace) {
      AppLogger.error(
        'Failed to fetch customer addresses: $e',
        e,
        stackTrace,
        'SupabaseCustomerAddressRepository',
      );
      if (e is TimeoutException) {
        throw const ServerFailure(message: 'Connection timed out while loading addresses.');
      }
      if (e is Failure) rethrow;
      throw ServerFailure(message: 'Failed to load addresses: ${e.toString().split('\n').first}');
    }
  }

  @override
  Future<CustomerAddress> saveAddress({
    required String customerId,
    required CustomerAddress address,
  }) async {
    try {
      final payload = address.toMap(customerId: customerId);
      final isNew = address.id.isEmpty ||
          address.id.startsWith('addr-mock-') ||
          address.id.startsWith('addr-temp-') ||
          address.id.startsWith('addr-');

      Map<String, dynamic> row;
      if (isNew) {
        row = await _client
            .from('customer_addresses')
            .insert(payload)
            .select()
            .single()
            .timeout(requestTimeout);
      } else {
        row = await _client
            .from('customer_addresses')
            .update(payload)
            .eq('id', address.id)
            .eq('customer_id', customerId)
            .select()
            .single()
            .timeout(requestTimeout);
      }

      return CustomerAddress.fromMap(row);
    } catch (e, stackTrace) {
      AppLogger.error(
        'Failed to save customer address: $e',
        e,
        stackTrace,
        'SupabaseCustomerAddressRepository',
      );
      if (e is TimeoutException) {
        throw const ServerFailure(message: 'Connection timed out while saving address.');
      }
      if (e is Failure) rethrow;
      throw ServerFailure(message: 'Failed to save address: ${e.toString().split('\n').first}');
    }
  }

  @override
  Future<void> deleteAddress({
    required String customerId,
    required String addressId,
  }) async {
    try {
      await _client
          .from('customer_addresses')
          .delete()
          .eq('id', addressId)
          .eq('customer_id', customerId)
          .timeout(requestTimeout);
    } catch (e, stackTrace) {
      AppLogger.error(
        'Failed to delete customer address: $e',
        e,
        stackTrace,
        'SupabaseCustomerAddressRepository',
      );
      if (e is TimeoutException) {
        throw const ServerFailure(message: 'Connection timed out while deleting address.');
      }
      if (e is Failure) rethrow;
      throw ServerFailure(message: 'Failed to delete address: ${e.toString().split('\n').first}');
    }
  }

  @override
  Future<void> setDefaultAddress({
    required String customerId,
    required String addressId,
  }) async {
    try {
      await _client
          .rpc('set_customer_default_address', params: {'p_address_id': addressId})
          .timeout(requestTimeout);
    } catch (e, stackTrace) {
      AppLogger.error(
        'Failed to set default customer address: $e',
        e,
        stackTrace,
        'SupabaseCustomerAddressRepository',
      );
      if (e is TimeoutException) {
        throw const ServerFailure(message: 'Connection timed out while setting default address.');
      }
      if (e is Failure) rethrow;
      throw ServerFailure(message: 'Failed to set default address: ${e.toString().split('\n').first}');
    }
  }
}
