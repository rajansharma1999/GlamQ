import '../../../shop_owner/domain/models/shop_booking.dart';
import '../../../shop_owner/domain/models/shop_schedule.dart';

/// Abstract domain contract for booking persistence and query operations.
///
/// Ensures clean separation between domain logic and external infrastructure (Supabase / in-memory).
abstract class BookingRepository {
  /// Atomically create and persist a customer booking with multi-service items.
  ///
  /// Enforces:
  /// - Server price and duration calculation.
  /// - Single shop constraint.
  /// - Idempotency: repeated calls with identical [idempotencyKey] return the existing booking.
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
  });

  /// Retrieve all bookings associated with a customer phone or customer ID.
  Future<List<ShopBooking>> getCustomerBookings({
    required String customerPhone,
    String? customerId,
  });

  /// Retrieve all bookings associated with a shop.
  Future<List<ShopBooking>> getShopBookings({
    required String shopId,
  });

  /// Check in an arrived customer for a confirmed booking into waiting queue.
  Future<ShopBooking> checkInCustomer(String bookingId);

  /// Start service for an arrived customer in queue (waiting -> inService).
  Future<ShopBooking> startService(String bookingId);

  /// Complete service for a customer currently in service (inService -> completed).
  Future<ShopBooking> completeService(String bookingId);

  /// Accept a pending booking request (pending -> confirmed).
  Future<ShopBooking> acceptBooking(String bookingId);

  /// Cancel an existing booking under disclosed policy.
  Future<ShopBooking> cancelBooking({
    required String bookingId,
    required BookingCancellationParty cancelledBy,
    String? reason,
  });

  /// Reschedule an eligible existing booking to a new future date and time.
  ///
  /// Enforces:
  /// - Future appointment time validation.
  /// - Status eligibility (pending or confirmed before queue check-in).
  /// - Strict preservation of original booking ID, token, line items, and pricing.
  Future<ShopBooking> rescheduleBooking({
    required String bookingId,
    required DateTime newScheduledTime,
  });

  /// Register a time slot block by a shop owner.
  Future<void> blockTimeSlot({
    required String shopId,
    required BlockedTimeSlot slot,
  });

  /// Remove a previously registered blocked slot.
  Future<void> unblockTimeSlot({
    required String shopId,
    required String slotId,
    DateTime? startTime,
  });

  /// Retrieve all currently blocked time slots for a shop.
  Future<List<BlockedTimeSlot>> getBlockedTimeSlots({
    required String shopId,
  });

  /// Retrieve date-specific schedule overrides for a shop (closures or special opening hours).
  Future<List<ShopScheduleOverride>> getShopScheduleOverrides({
    required String shopId,
  });
}
