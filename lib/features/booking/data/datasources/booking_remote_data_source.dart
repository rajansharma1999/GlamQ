import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../../core/errors/app_exceptions.dart';
import '../../../shop_owner/domain/models/shop_booking.dart';

/// Contract for remote booking data source via Supabase.
abstract class BookingRemoteDataSource {
  Future<ShopBooking> createCustomerBooking({
    required String shopId,
    required String shopName,
    String? shopAddress,
    required String customerName,
    required String customerPhone,
    required List<BookingServiceItem> items,
    required DateTime scheduledTime,
    required PaymentCollectionMethod paymentMethod,
    String? stylistName,
    String? idempotencyKey,
  });

  Future<List<ShopBooking>> fetchCustomerBookings({
    required String customerPhone,
    String? customerId,
  });

  Future<List<ShopBooking>> fetchShopBookings({
    required String shopId,
  });

  Future<ShopBooking> checkInBooking({
    required String bookingId,
  });

  Future<ShopBooking> startService({
    required String bookingId,
  });

  Future<ShopBooking> completeService({
    required String bookingId,
  });

  Future<ShopBooking> acceptBooking({
    required String bookingId,
  });

  Future<ShopBooking> updateBookingStatus({
    required String bookingId,
    required BookingLifecycleStatus status,
    required BookingCancellationParty cancelledBy,
    String? cancellationReason,
    int? cancellationFeePaise,
  });

  Future<ShopBooking> rescheduleBooking({
    required String bookingId,
    required DateTime newScheduledTime,
  });

  Future<void> setShopScheduleOverride({
    required String shopId,
    required DateTime overrideDate,
    required bool isClosed,
    String? openingTime,
    String? closingTime,
    String? reason,
  }) async {}

  Future<void> deleteShopScheduleOverride({
    required String shopId,
    required DateTime overrideDate,
  }) async {}

  Future<List<Map<String, dynamic>>> fetchShopScheduleOverrides({
    required String shopId,
  }) async => [];

  Future<Map<String, dynamic>> blockShopTimeSlot({
    required String shopId,
    required DateTime startTime,
    required DateTime endTime,
    required String reason,
    String? resourceId,
  }) async => {};

  Future<void> unblockShopTimeSlot({
    required String shopId,
    required String slotId,
    DateTime? startTime,
  }) async {}

  Future<List<Map<String, dynamic>>> fetchShopBlockedIntervals({
    required String shopId,
  }) async => [];
}

/// Supabase implementation of [BookingRemoteDataSource].
class SupabaseBookingRemoteDataSource implements BookingRemoteDataSource {
  final SupabaseClient _client;

  SupabaseBookingRemoteDataSource(this._client);

  ShopBooking _parseBookingResponse(dynamic response, {List<BookingServiceItem>? fallbackItems}) {
    if (response == null || response is! Map) {
      throw const ServerException(message: 'Invalid response from booking RPC.');
    }

    final bookingMap = Map<String, dynamic>.from(response['booking'] as Map);
    final rawItems = response['items'];
    final List<BookingServiceItem> returnedItems = [];
    if (rawItems is List) {
      for (final itemMap in rawItems) {
        if (itemMap is Map) {
          returnedItems.add(BookingServiceItem.fromMap(Map<String, dynamic>.from(itemMap)));
        }
      }
    }

    return ShopBooking.fromMap(
      bookingMap,
      items: returnedItems.isNotEmpty ? returnedItems : fallbackItems,
    );
  }

  @override
  Future<ShopBooking> createCustomerBooking({
    required String shopId,
    required String shopName,
    String? shopAddress,
    required String customerName,
    required String customerPhone,
    required List<BookingServiceItem> items,
    required DateTime scheduledTime,
    required PaymentCollectionMethod paymentMethod,
    String? stylistName,
    String? idempotencyKey,
  }) async {
    try {
      final hasAnyResource = items.any((i) => i.resourceId != null && i.resourceId!.trim().isNotEmpty);
      final hasMissingResource = items.any((i) => i.resourceId == null || i.resourceId!.trim().isEmpty);
      if (hasAnyResource && hasMissingResource) {
        throw const ServerException(
          message: 'Invalid resource assignment: Mixed requests are not allowed. Either provide a resource_id for every service item, or omit resource_id for auto-allocation across all items.',
        );
      }

      final itemsPayload = items.map((i) => i.toMap()).toList();

      final response = await _client.rpc('create_customer_booking', params: {
        'p_idempotency_key': idempotencyKey,
        'p_shop_id': shopId,
        'p_shop_name': shopName,
        'p_shop_address': shopAddress,
        'p_customer_name': customerName,
        'p_customer_phone': customerPhone,
        'p_items': itemsPayload,
        'p_scheduled_time': scheduledTime.toUtc().toIso8601String(),
        'p_payment_method': paymentMethod.name,
        'p_stylist_name': stylistName ?? 'Assigned Stylist',
      });

      return _parseBookingResponse(response, fallbackItems: items);
    } catch (e) {
      if (e is ServerException) rethrow;
      if (e is PostgrestException) {
        throw ServerException(message: e.message, code: e.code);
      }
      throw ServerException(message: 'Failed to persist booking: $e');
    }
  }

  @override
  Future<List<ShopBooking>> fetchCustomerBookings({
    required String customerPhone,
    String? customerId,
  }) async {
    try {
      var query = _client
          .from('bookings')
          .select('*, booking_service_items(*), shops(timezone, timezone_confirmed)');

      if (customerId != null) {
        query = query.eq('customer_id', customerId);
      } else {
        query = query.eq('customer_phone', customerPhone);
      }

      final response = await query.order('scheduled_time', ascending: false);

      final List<ShopBooking> bookings = [];
      for (final row in response as List) {
        final rowMap = Map<String, dynamic>.from(row as Map);
        final rawItems = rowMap['booking_service_items'];
        final List<BookingServiceItem> items = [];
        if (rawItems is List) {
          for (final item in rawItems) {
            if (item is Map) {
              items.add(BookingServiceItem.fromMap(Map<String, dynamic>.from(item)));
            }
          }
        }
        if (rowMap['shops'] is Map) {
          final shopMap = Map<String, dynamic>.from(rowMap['shops'] as Map);
          rowMap['timezone'] = shopMap['timezone'];
          rowMap['timezone_confirmed'] = shopMap['timezone_confirmed'];
        }
        bookings.add(ShopBooking.fromMap(rowMap, items: items));
      }
      return bookings;
    } catch (e) {
      throw ServerException(message: 'Failed to fetch customer bookings: $e');
    }
  }

  @override
  Future<List<ShopBooking>> fetchShopBookings({
    required String shopId,
  }) async {
    try {
      final response = await _client
          .from('bookings')
          .select('*, booking_service_items(*), shops(timezone, timezone_confirmed)')
          .eq('shop_id', shopId)
          .order('scheduled_time', ascending: false);

      final List<ShopBooking> bookings = [];
      for (final row in response as List) {
        final rowMap = Map<String, dynamic>.from(row as Map);
        final rawItems = rowMap['booking_service_items'];
        final List<BookingServiceItem> items = [];
        if (rawItems is List) {
          for (final item in rawItems) {
            if (item is Map) {
              items.add(BookingServiceItem.fromMap(Map<String, dynamic>.from(item)));
            }
          }
        }
        if (rowMap['shops'] is Map) {
          final shopMap = Map<String, dynamic>.from(rowMap['shops'] as Map);
          rowMap['timezone'] = shopMap['timezone'];
          rowMap['timezone_confirmed'] = shopMap['timezone_confirmed'];
        }
        bookings.add(ShopBooking.fromMap(rowMap, items: items));
      }
      return bookings;
    } catch (e) {
      throw ServerException(message: 'Failed to fetch shop bookings: $e');
    }
  }

  @override
  Future<ShopBooking> checkInBooking({
    required String bookingId,
  }) async {
    try {
      final response = await _client.rpc('check_in_queue_booking', params: {
        'p_booking_id': bookingId,
      });
      return _parseBookingResponse(response);
    } catch (e) {
      if (e is ServerException) rethrow;
      throw ServerException(message: 'Failed to check in booking: $e');
    }
  }

  @override
  Future<ShopBooking> startService({
    required String bookingId,
  }) async {
    try {
      final response = await _client.rpc('start_queue_service', params: {
        'p_booking_id': bookingId,
      });
      return _parseBookingResponse(response);
    } catch (e) {
      if (e is ServerException) rethrow;
      throw ServerException(message: 'Failed to start service: $e');
    }
  }

  @override
  Future<ShopBooking> completeService({
    required String bookingId,
  }) async {
    try {
      final response = await _client.rpc('complete_queue_service', params: {
        'p_booking_id': bookingId,
      });
      return _parseBookingResponse(response);
    } catch (e) {
      if (e is ServerException) rethrow;
      throw ServerException(message: 'Failed to complete service: $e');
    }
  }

  @override
  Future<ShopBooking> acceptBooking({
    required String bookingId,
  }) async {
    try {
      final response = await _client.rpc('accept_shop_booking', params: {
        'p_booking_id': bookingId,
      });
      return _parseBookingResponse(response);
    } catch (e) {
      if (e is ServerException) rethrow;
      if (e is PostgrestException) {
        throw ServerException(message: e.message, code: e.code);
      }
      throw ServerException(message: 'Failed to accept booking: $e');
    }
  }

  @override
  Future<ShopBooking> updateBookingStatus({
    required String bookingId,
    required BookingLifecycleStatus status,
    required BookingCancellationParty cancelledBy,
    String? cancellationReason,
    int? cancellationFeePaise,
  }) async {
    try {
      if (status == BookingLifecycleStatus.cancelled) {
        final rpcName = cancelledBy == BookingCancellationParty.customer
            ? 'cancel_customer_booking'
            : 'cancel_shop_booking';

        final response = await _client.rpc(rpcName, params: {
          'p_booking_id': bookingId,
          'p_reason': cancellationReason ??
              (cancelledBy == BookingCancellationParty.customer
                  ? 'Customer requested cancellation'
                  : 'Shop owner cancelled slot'),
        });

        return _parseBookingResponse(response);
      }

      throw const ServerException(
        message: 'Status transitions other than cancellation must be performed via dedicated workflows.',
      );
    } catch (e) {
      if (e is ServerException) rethrow;
      if (e is PostgrestException) {
        throw ServerException(message: e.message, code: e.code);
      }
      throw ServerException(message: 'Failed to update booking status: $e');
    }
  }

  @override
  Future<ShopBooking> rescheduleBooking({
    required String bookingId,
    required DateTime newScheduledTime,
  }) async {
    try {
      final response = await _client.rpc('reschedule_customer_booking', params: {
        'p_booking_id': bookingId,
        'p_new_scheduled_time': newScheduledTime.toUtc().toIso8601String(),
      });
      return _parseBookingResponse(response);
    } catch (e) {
      if (e is ServerException) rethrow;
      if (e is PostgrestException) {
        throw ServerException(message: e.message, code: e.code);
      }
      throw ServerException(
        message: 'Failed to reschedule booking on server: $e',
      );
    }
  }

  @override
  Future<void> setShopScheduleOverride({
    required String shopId,
    required DateTime overrideDate,
    required bool isClosed,
    String? openingTime,
    String? closingTime,
    String? reason,
  }) async {
    try {
      final dateStr = '${overrideDate.year.toString().padLeft(4, '0')}-${overrideDate.month.toString().padLeft(2, '0')}-${overrideDate.day.toString().padLeft(2, '0')}';
      await _client.rpc('set_shop_schedule_override', params: {
        'p_shop_id': shopId,
        'p_override_date': dateStr,
        'p_is_closed': isClosed,
        'p_opening_time': openingTime,
        'p_closing_time': closingTime,
        'p_reason': reason,
      });
    } catch (e) {
      if (e is ServerException) rethrow;
      if (e is PostgrestException) {
        throw ServerException(message: e.message, code: e.code);
      }
      throw ServerException(message: 'Failed to set schedule override on server: $e');
    }
  }

  @override
  Future<void> deleteShopScheduleOverride({
    required String shopId,
    required DateTime overrideDate,
  }) async {
    try {
      final dateStr = '${overrideDate.year.toString().padLeft(4, '0')}-${overrideDate.month.toString().padLeft(2, '0')}-${overrideDate.day.toString().padLeft(2, '0')}';
      await _client.rpc('delete_shop_schedule_override', params: {
        'p_shop_id': shopId,
        'p_override_date': dateStr,
      });
    } catch (e) {
      if (e is ServerException) rethrow;
      if (e is PostgrestException) {
        throw ServerException(message: e.message, code: e.code);
      }
      throw ServerException(message: 'Failed to delete schedule override on server: $e');
    }
  }

  @override
  Future<List<Map<String, dynamic>>> fetchShopScheduleOverrides({
    required String shopId,
  }) async {
    try {
      final response = await _client
          .from('shop_schedule_overrides')
          .select('*')
          .eq('shop_id', shopId);
      final list = response as List;
      return List<Map<String, dynamic>>.from(
        list.map((e) => Map<String, dynamic>.from(e as Map)),
      );
    } catch (e) {
      if (e is PostgrestException) {
        throw ServerException(message: e.message, code: e.code);
      }
      throw ServerException(message: 'Failed to fetch schedule overrides from server: $e');
    }
  }

  @override
  Future<Map<String, dynamic>> blockShopTimeSlot({
    required String shopId,
    required DateTime startTime,
    required DateTime endTime,
    required String reason,
    String? resourceId,
  }) async {
    try {
      final response = await _client.rpc('block_shop_time_slot', params: {
        'p_shop_id': shopId,
        'p_start_time': startTime.toUtc().toIso8601String(),
        'p_end_time': endTime.toUtc().toIso8601String(),
        'p_reason': reason,
        'p_resource_id': resourceId,
      });
      if (response == null || response is! Map) {
        throw const ServerException(message: 'Invalid response from block_shop_time_slot RPC.');
      }
      return Map<String, dynamic>.from(response);
    } catch (e) {
      if (e is ServerException) rethrow;
      if (e is PostgrestException) {
        throw ServerException(message: e.message, code: e.code);
      }
      throw ServerException(message: 'Failed to block time slot on server: $e');
    }
  }

  @override
  Future<void> unblockShopTimeSlot({
    required String shopId,
    required String slotId,
    DateTime? startTime,
  }) async {
    try {
      await _client.rpc('unblock_shop_time_slot', params: {
        'p_block_id': slotId,
        'p_shop_id': shopId,
        'p_start_time': startTime?.toUtc().toIso8601String(),
      });
    } catch (e) {
      if (e is ServerException) rethrow;
      if (e is PostgrestException) {
        throw ServerException(message: e.message, code: e.code);
      }
      throw ServerException(message: 'Failed to unblock time slot on server: $e');
    }
  }

  @override
  Future<List<Map<String, dynamic>>> fetchShopBlockedIntervals({
    required String shopId,
  }) async {
    try {
      final response = await _client
          .from('shop_blocked_intervals')
          .select('*')
          .eq('shop_id', shopId)
          .order('start_time', ascending: true);
      final list = response as List;
      return List<Map<String, dynamic>>.from(
        list.map((e) => Map<String, dynamic>.from(e as Map)),
      );
    } catch (e) {
      if (e is PostgrestException) {
        throw ServerException(message: e.message, code: e.code);
      }
      throw ServerException(message: 'Failed to fetch blocked intervals from server: $e');
    }
  }
}
