import 'dart:async';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../../core/errors/failure.dart';
import '../../../../core/utils/logger.dart';
import '../../domain/models/customer_notification_preferences.dart';
import '../../domain/repositories/customer_notification_preferences_repository.dart';

/// Supabase-backed implementation of [CustomerNotificationPreferencesRepository].
class SupabaseCustomerNotificationPreferencesRepository
    implements CustomerNotificationPreferencesRepository {
  final SupabaseClient _client;
  final Duration requestTimeout;

  SupabaseCustomerNotificationPreferencesRepository(
    this._client, {
    this.requestTimeout = const Duration(seconds: 8),
  });

  @override
  Future<CustomerNotificationPreferences> getPreferences(String customerId) async {
    try {
      final res = await _client
          .from('customer_notification_preferences')
          .select()
          .eq('customer_id', customerId)
          .maybeSingle()
          .timeout(requestTimeout);

      if (res != null) {
        return CustomerNotificationPreferences.fromMap(res);
      }
      return const CustomerNotificationPreferences();
    } catch (e, stackTrace) {
      AppLogger.error(
        'Failed to fetch customer notification preferences: $e',
        e,
        stackTrace,
        'SupabaseCustomerNotificationPreferencesRepository',
      );
      if (e is TimeoutException) {
        throw const ServerFailure(
          message: 'Connection timed out while loading notification preferences.',
        );
      }
      if (e is Failure) rethrow;
      throw ServerFailure(
        message: 'Failed to load notification preferences: ${e.toString().split('\n').first}',
      );
    }
  }

  @override
  Future<void> savePreferences({
    required String customerId,
    required CustomerNotificationPreferences preferences,
  }) async {
    try {
      await _client
          .from('customer_notification_preferences')
          .upsert(
            preferences.toMap(customerId: customerId),
            onConflict: 'customer_id',
          )
          .timeout(requestTimeout);
    } catch (e, stackTrace) {
      AppLogger.error(
        'Failed to save customer notification preferences: $e',
        e,
        stackTrace,
        'SupabaseCustomerNotificationPreferencesRepository',
      );
      if (e is TimeoutException) {
        throw const ServerFailure(
          message: 'Connection timed out while saving notification preferences.',
        );
      }
      if (e is Failure) rethrow;
      throw ServerFailure(
        message: 'Failed to save notification preferences: ${e.toString().split('\n').first}',
      );
    }
  }
}
