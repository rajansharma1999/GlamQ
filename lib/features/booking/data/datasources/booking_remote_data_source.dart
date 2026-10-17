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
      final itemsPayload = items.map((i) => i.toMap()).toList();

      final response = await _client.rpc('create_customer_booking', params: {
        'p_idempotency_key': idempotencyKey,
        'p_shop_id': shopId,
        'p_shop_name': shopName,
        'p_shop_address': shopAddress,
        'p_customer_name': customerName,
        'p_customer_phone': customerPhone,
        'p_items': itemsPayload,
        'p_scheduled_time': scheduledTime.toIso8601String(),
        'p_payment_method': paymentMethod.name,
        'p_stylist_name': stylistName ?? 'Assigned Stylist',
      });

      return _parseBookingResponse(response, fallbackItems: items);
    } catch (e) {
      if (e is ServerException) rethrow;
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
          .select('*, booking_service_items(*)');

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
          .select('*, booking_service_items(*)')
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
      throw ServerException(message: 'Failed to update booking status: $e');
    }
  }
}
