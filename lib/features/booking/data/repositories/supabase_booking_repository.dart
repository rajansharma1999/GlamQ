import '../../../../core/errors/app_exceptions.dart';
import '../../../../core/errors/failure.dart';
import '../../../shop_owner/domain/models/shop_booking.dart';
import '../../../shop_owner/domain/models/shop_schedule.dart';
import '../../domain/repositories/booking_repository.dart';
import '../datasources/booking_remote_data_source.dart';

/// Concrete implementation of [BookingRepository] that interacts with Supabase.
class SupabaseBookingRepository implements BookingRepository {
  final BookingRemoteDataSource _remoteDataSource;

  SupabaseBookingRepository(this._remoteDataSource);

  @override
  Future<ShopBooking> createBooking({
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
      if (items.isEmpty) {
        throw const ServerFailure(message: 'Cannot create a booking with no services.');
      }

      return await _remoteDataSource.createCustomerBooking(
        shopId: shopId,
        shopName: shopName,
        shopAddress: shopAddress,
        customerName: customerName,
        customerPhone: customerPhone,
        items: items,
        scheduledTime: scheduledTime,
        paymentMethod: paymentMethod,
        stylistName: stylistName,
        idempotencyKey: idempotencyKey,
      );
    } on ServerFailure {
      rethrow;
    } on ServerException catch (e) {
      throw _mapServerExceptionToFailure(e);
    } catch (e) {
      throw ServerFailure(message: 'Unexpected booking error: $e');
    }
  }

  @override
  Future<List<ShopBooking>> getCustomerBookings({
    required String customerPhone,
    String? customerId,
  }) async {
    try {
      return await _remoteDataSource.fetchCustomerBookings(
        customerPhone: customerPhone,
        customerId: customerId,
      );
    } on ServerException catch (e) {
      throw ServerFailure(message: e.message, code: e.code);
    } catch (e) {
      throw ServerFailure(message: 'Failed to retrieve bookings: $e');
    }
  }

  @override
  Future<List<ShopBooking>> getShopBookings({
    required String shopId,
  }) async {
    try {
      return await _remoteDataSource.fetchShopBookings(shopId: shopId);
    } on ServerException catch (e) {
      throw ServerFailure(message: e.message, code: e.code);
    } catch (e) {
      throw ServerFailure(message: 'Failed to retrieve shop bookings: $e');
    }
  }

  @override
  Future<ShopBooking> checkInCustomer(String bookingId) async {
    try {
      return await _remoteDataSource.checkInBooking(bookingId: bookingId);
    } on ServerException catch (e) {
      throw ServerFailure(message: e.message, code: e.code);
    } catch (e) {
      throw ServerFailure(message: 'Failed to check in customer: $e');
    }
  }

  @override
  Future<ShopBooking> startService(String bookingId) async {
    try {
      return await _remoteDataSource.startService(bookingId: bookingId);
    } on ServerException catch (e) {
      throw ServerFailure(message: e.message, code: e.code);
    } catch (e) {
      throw ServerFailure(message: 'Failed to start service: $e');
    }
  }

  @override
  Future<ShopBooking> completeService(String bookingId) async {
    try {
      return await _remoteDataSource.completeService(bookingId: bookingId);
    } on ServerException catch (e) {
      throw ServerFailure(message: e.message, code: e.code);
    } catch (e) {
      throw ServerFailure(message: 'Failed to complete service: $e');
    }
  }

  @override
  Future<ShopBooking> acceptBooking(String bookingId) async {
    try {
      return await _remoteDataSource.acceptBooking(bookingId: bookingId);
    } on ServerException catch (e) {
      throw ServerFailure(message: e.message, code: e.code);
    } catch (e) {
      throw ServerFailure(message: 'Failed to accept booking: $e');
    }
  }

  @override
  Future<ShopBooking> cancelBooking({
    required String bookingId,
    required BookingCancellationParty cancelledBy,
    String? reason,
  }) async {
    try {
      return await _remoteDataSource.updateBookingStatus(
        bookingId: bookingId,
        status: BookingLifecycleStatus.cancelled,
        cancelledBy: cancelledBy,
        cancellationReason: reason,
      );
    } on ServerException catch (e) {
      throw ServerFailure(message: e.message, code: e.code);
    } catch (e) {
      throw ServerFailure(message: 'Failed to cancel booking: $e');
    }
  }

  @override
  Future<ShopBooking> rescheduleBooking({
    required String bookingId,
    required DateTime newScheduledTime,
  }) async {
    try {
      return await _remoteDataSource.rescheduleBooking(
        bookingId: bookingId,
        newScheduledTime: newScheduledTime,
      );
    } on ServerFailure {
      rethrow;
    } on ServerException catch (e) {
      throw _mapServerExceptionToFailure(e);
    } catch (e) {
      throw ServerFailure(message: 'Failed to reschedule booking: $e');
    }
  }

  @override
  Future<void> blockTimeSlot({
    required String shopId,
    required BlockedTimeSlot slot,
  }) async {
    try {
      final endTime = slot.startTime.add(Duration(minutes: slot.durationMinutes));
      await _remoteDataSource.blockShopTimeSlot(
        shopId: shopId,
        startTime: slot.startTime,
        endTime: endTime,
        reason: slot.reason ?? 'Blocked by salon owner',
      );
    } on ServerException catch (e) {
      throw ServerFailure(message: e.message, code: e.code);
    } catch (e) {
      throw ServerFailure(message: 'Failed to block slot on server: $e');
    }
  }

  @override
  Future<void> unblockTimeSlot({
    required String shopId,
    required String slotId,
    DateTime? startTime,
  }) async {
    try {
      await _remoteDataSource.unblockShopTimeSlot(
        shopId: shopId,
        slotId: slotId,
        startTime: startTime,
      );
    } on ServerException catch (e) {
      throw ServerFailure(message: e.message, code: e.code);
    } catch (e) {
      throw ServerFailure(message: 'Failed to unblock slot on server: $e');
    }
  }

  @override
  Future<List<BlockedTimeSlot>> getBlockedTimeSlots({
    required String shopId,
  }) async {
    try {
      final rows = await _remoteDataSource.fetchShopBlockedIntervals(shopId: shopId);
      return rows.map((r) {
        final startStr = r['start_time']?.toString() ?? '';
        final endStr = r['end_time']?.toString() ?? '';
        final parsedStart = DateTime.tryParse(startStr) ?? DateTime.now();
        final parsedEnd = DateTime.tryParse(endStr) ?? parsedStart.add(const Duration(minutes: 60));
        final durationMinutes = parsedEnd.difference(parsedStart).inMinutes;

        return BlockedTimeSlot(
          id: r['id']?.toString() ?? 'block-${parsedStart.millisecondsSinceEpoch}',
          startTime: parsedStart,
          durationMinutes: durationMinutes > 0 ? durationMinutes : 60,
          reason: r['reason']?.toString() ?? 'Salon closed / blocked',
        );
      }).toList();
    } catch (_) {
      return [];
    }
  }

  @override
  Future<List<ShopScheduleOverride>> getShopScheduleOverrides({
    required String shopId,
  }) async {
    try {
      final rows = await _remoteDataSource.fetchShopScheduleOverrides(shopId: shopId);
      return rows.map((r) => ShopScheduleOverride.fromMap(r)).toList();
    } catch (_) {
      return [];
    }
  }

  /// Translates known backend exceptions into customer-safe [ServerFailure] messages,
  /// preserving technical error codes for diagnostics.
  ServerFailure _mapServerExceptionToFailure(ServerException e) {
    final code = e.code;
    final message = e.message;

    if (code == 'PGRST202') {
      return ServerFailure(
        message:
            'Scheduling is temporarily unavailable or not configured. Please try again later or contact support.',
        code: code,
      );
    }
    if (code == '23P01') {
      return ServerFailure(
        message:
            'The selected time slot was just booked by another customer. Please select another time.',
        code: code,
      );
    }
    if (code == '42501') {
      return ServerFailure(
        message:
            'You cannot perform this action. Please sign in or verify your permissions.',
        code: code,
      );
    }
    if (message.contains('Shop timezone has not been confirmed')) {
      return ServerFailure(
        message:
            'This shop has not completed its scheduling configuration. Please contact the shop directly or choose another shop.',
        code: code,
      );
    }
    return ServerFailure(message: message, code: code);
  }
}
