import '../../../../core/errors/app_exceptions.dart';
import '../../../../core/errors/failure.dart';
import '../../../shop_owner/domain/models/shop_booking.dart';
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
    } on ServerException catch (e) {
      throw ServerFailure(message: e.message, code: e.code);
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
}
