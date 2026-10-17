import '../../../../core/errors/failure.dart';
import '../../../shop_owner/domain/models/shop_booking.dart';
import '../../domain/repositories/booking_repository.dart';

/// Thread-safe in-memory implementation of [BookingRepository] for testing and offline demo mode.
///
/// Fully adheres to GlamQ business rules:
/// - Enforces single-shop booking constraint.
/// - Enforces idempotency via [idempotencyKey].
/// - Enforces ₹2 cancellation fee disclosure on confirmed customer cancellations.
/// - Recalculates totals from line items to guarantee price integrity.
class MockBookingRepository implements BookingRepository {
  final List<ShopBooking> _storage = [];
  final Map<String, ShopBooking> _idempotencyStore = {};

  MockBookingRepository([List<ShopBooking>? seedBookings]) {
    if (seedBookings != null) {
      _storage.addAll(seedBookings);
    }
  }

  int get count => _storage.length;

  void clear() {
    _storage.clear();
    _idempotencyStore.clear();
  }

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
    // 1. Idempotency Check: Return existing booking if key matched with identical payload
    if (idempotencyKey != null && _idempotencyStore.containsKey(idempotencyKey)) {
      final existing = _idempotencyStore[idempotencyKey]!;
      if (existing.shopId != shopId || existing.items.length != items.length) {
        throw const ServerFailure(
          message: 'Idempotency conflict: Key was already used with a different booking payload.',
        );
      }
      return existing;
    }

    // 2. Validate non-empty items
    if (items.isEmpty) {
      throw const ServerFailure(message: 'Cannot create a booking with no services.');
    }

    // 3. Compute trusted totals from items
    int calculatedPricePaise = 0;
    int calculatedDuration = 0;
    for (final item in items) {
      if (item.pricePaise < 0) {
        throw const ServerFailure(message: 'Negative service price is invalid.');
      }
      if (item.durationMinutes <= 0) {
        throw const ServerFailure(message: 'Service duration must be greater than zero.');
      }
      calculatedPricePaise += item.pricePaise;
      calculatedDuration += item.durationMinutes;
    }

    final now = DateTime.now();
    final bookingId = 'bk-mock-${now.millisecondsSinceEpoch}-${_storage.length + 1}';
    final token = '#Q-${((_storage.length % 50) + 10).toString().padLeft(2, '0')}';
    final combinedServiceName = items.map((i) => i.serviceName).join(' + ');

    final newBooking = ShopBooking(
      id: bookingId,
      token: token,
      shopId: shopId,
      shopName: shopName,
      shopAddress: shopAddress,
      idempotencyKey: idempotencyKey,
      customerName: customerName,
      customerPhone: customerPhone,
      serviceName: combinedServiceName,
      serviceDurationMinutes: calculatedDuration,
      stylistName: stylistName ?? 'Assigned Stylist',
      scheduledTime: scheduledTime,
      bookingType: BookingType.appointment,
      bookingStatus: BookingLifecycleStatus.confirmed,
      queueStatus: QueueLifecycleStatus.notCheckedIn,
      items: List.unmodifiable(items),
      originalPricePaise: calculatedPricePaise,
      discountPaise: 0,
      discountFunding: DiscountFundingSource.none,
      taxBasisPaise: 0,
      applicableTaxPaise: 0,
      finalPricePaise: calculatedPricePaise,
      paymentMethod: paymentMethod,
      paymentStatus: PaymentSettlementStatus.pending,
      isMockData: true,
    );

    _storage.insert(0, newBooking);

    if (idempotencyKey != null) {
      _idempotencyStore[idempotencyKey] = newBooking;
    }

    return newBooking;
  }

  @override
  Future<List<ShopBooking>> getCustomerBookings({
    required String customerPhone,
    String? customerId,
  }) async {
    return List.unmodifiable(
      _storage.where((b) => b.customerPhone == customerPhone).toList(),
    );
  }

  @override
  Future<List<ShopBooking>> getShopBookings({
    required String shopId,
  }) async {
    return List.unmodifiable(
      _storage.where((b) => b.shopId == shopId).toList(),
    );
  }

  @override
  Future<ShopBooking> checkInCustomer(String bookingId) async {
    final index = _storage.indexWhere((b) => b.id == bookingId);
    if (index == -1) {
      throw const ServerFailure(message: 'Booking not found.');
    }

    final existing = _storage[index];
    if (existing.bookingStatus == BookingLifecycleStatus.confirmed &&
        existing.queueStatus == QueueLifecycleStatus.waiting) {
      return existing;
    }

    if (existing.bookingStatus != BookingLifecycleStatus.confirmed) {
      throw ServerFailure(
        message: 'Booking in status ${existing.bookingStatus.name} cannot be checked in.',
      );
    }

    if (existing.queueStatus != QueueLifecycleStatus.notCheckedIn) {
      throw ServerFailure(
        message: 'Booking with queue status ${existing.queueStatus.name} cannot be checked in.',
      );
    }

    final updated = existing.copyWith(
      queueStatus: QueueLifecycleStatus.waiting,
      checkInTime: existing.checkInTime ?? DateTime.now(),
    );

    _storage[index] = updated;
    return updated;
  }

  @override
  Future<ShopBooking> startService(String bookingId) async {
    final index = _storage.indexWhere((b) => b.id == bookingId);
    if (index == -1) {
      throw const ServerFailure(message: 'Booking not found.');
    }

    final existing = _storage[index];
    if (existing.bookingStatus == BookingLifecycleStatus.confirmed &&
        existing.queueStatus == QueueLifecycleStatus.inService) {
      return existing;
    }

    if (existing.bookingStatus != BookingLifecycleStatus.confirmed) {
      throw ServerFailure(
        message: 'Booking in status ${existing.bookingStatus.name} cannot start service.',
      );
    }

    if (existing.queueStatus != QueueLifecycleStatus.waiting) {
      throw ServerFailure(
        message: 'Booking with queue status ${existing.queueStatus.name} cannot start service (customer must be in waiting queue).',
      );
    }

    final updated = existing.copyWith(
      queueStatus: QueueLifecycleStatus.inService,
      serviceStartTime: existing.serviceStartTime ?? DateTime.now(),
    );

    _storage[index] = updated;
    return updated;
  }

  @override
  Future<ShopBooking> completeService(String bookingId) async {
    final index = _storage.indexWhere((b) => b.id == bookingId);
    if (index == -1) {
      throw const ServerFailure(message: 'Booking not found.');
    }

    final existing = _storage[index];
    if (existing.bookingStatus == BookingLifecycleStatus.completed &&
        existing.queueStatus == QueueLifecycleStatus.completed) {
      return existing;
    }

    if (existing.bookingStatus != BookingLifecycleStatus.confirmed) {
      throw ServerFailure(
        message: 'Booking in status ${existing.bookingStatus.name} cannot be completed.',
      );
    }

    if (existing.queueStatus != QueueLifecycleStatus.inService) {
      throw ServerFailure(
        message: 'Booking with queue status ${existing.queueStatus.name} cannot be completed (service must be in progress).',
      );
    }

    final isDirectPending = existing.paymentMethod == PaymentCollectionMethod.directToShop &&
        existing.paymentStatus == PaymentSettlementStatus.pending;

    final updated = existing.copyWith(
      bookingStatus: BookingLifecycleStatus.completed,
      queueStatus: QueueLifecycleStatus.completed,
      serviceEndTime: existing.serviceEndTime ?? DateTime.now(),
      paymentStatus: isDirectPending ? PaymentSettlementStatus.collected : existing.paymentStatus,
      collectedPaise: isDirectPending ? existing.finalPricePaise : existing.collectedPaise,
    );

    _storage[index] = updated;
    return updated;
  }

  @override
  Future<ShopBooking> acceptBooking(String bookingId) async {
    final index = _storage.indexWhere((b) => b.id == bookingId);
    if (index == -1) {
      throw const ServerFailure(message: 'Booking not found.');
    }

    final existing = _storage[index];
    if (existing.bookingStatus == BookingLifecycleStatus.confirmed) {
      return existing;
    }

    if (existing.bookingStatus != BookingLifecycleStatus.pending) {
      throw ServerFailure(
        message: 'Booking in status ${existing.bookingStatus.name} cannot be accepted.',
      );
    }

    final updated = existing.copyWith(
      bookingStatus: BookingLifecycleStatus.confirmed,
    );

    _storage[index] = updated;
    return updated;
  }

  @override
  Future<ShopBooking> cancelBooking({
    required String bookingId,
    required BookingCancellationParty cancelledBy,
    String? reason,
  }) async {
    final index = _storage.indexWhere((b) => b.id == bookingId);
    if (index == -1) {
      throw const ServerFailure(message: 'Booking not found.');
    }

    final existing = _storage[index];
    if (existing.bookingStatus == BookingLifecycleStatus.cancelled) {
      return existing;
    }

    if (existing.bookingStatus != BookingLifecycleStatus.confirmed &&
        existing.bookingStatus != BookingLifecycleStatus.pending) {
      throw ServerFailure(
        message: 'Booking in status ${existing.bookingStatus.name} cannot be cancelled.',
      );
    }

    final wasConfirmed = existing.bookingStatus == BookingLifecycleStatus.confirmed;
    final isCustomer = cancelledBy == BookingCancellationParty.customer;

    final updated = existing.copyWith(
      bookingStatus: BookingLifecycleStatus.cancelled,
      queueStatus: QueueLifecycleStatus.cancelled,
      cancelledBy: cancelledBy,
      cancellationReason: reason,
      cancellationFeePaise: (isCustomer && wasConfirmed) ? 200 : 0,
      cancellationFeeEligible: (isCustomer && wasConfirmed),
    );

    _storage[index] = updated;
    return updated;
  }
}
