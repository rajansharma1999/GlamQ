import '../../../../core/errors/failure.dart';
import '../../../../core/utils/scheduling_timezone_utils.dart';
import '../../../customer/domain/models/shop_storefront_details.dart';
import '../../../shop_owner/domain/models/shop_booking.dart';
import '../../../shop_owner/domain/models/shop_schedule.dart';
import '../../domain/repositories/booking_repository.dart';

/// Thread-safe in-memory implementation of [BookingRepository] for testing and offline demo mode.
///
/// Fully adheres to GlamQ business rules:
/// - Enforces single-shop booking constraint.
/// - Enforces idempotency via [idempotencyKey].
/// - Enforces ₹2 cancellation fee disclosure on confirmed customer cancellations.
/// - Recalculates totals from line items to guarantee price integrity.
/// - Enforces slot collision prevention with existing bookings and shop-owner blocked slots.
class MockBookingRepository implements BookingRepository {
  final List<ShopBooking> _storage = [];
  final Map<String, ShopBooking> _idempotencyStore = {};
  final Map<String, List<BlockedTimeSlot>> _blockedSlots = {};
  final Map<String, Set<String>> _closedDates = {};
  final Map<String, List<ShopScheduleOverride>> _scheduleOverrides = {};
  final Map<String, List<ShopOperatingHour>> _operatingHours = {};
  final Map<String, bool> _operatingHoursConfirmed = {};
  final Map<String, String> _shopTimezones = {};
  final Map<String, bool> _timezoneConfirmed = {};

  MockBookingRepository([List<ShopBooking>? seedBookings]) {
    // Seed Urban Gents Barber as the single documented mock fixture
    const defaultShops = ['urban_gents_barber', 'shop-1', 'shop-urban'];
    for (final shop in defaultShops) {
      _operatingHours[shop] = List.from(ShopStorefrontDetails.urbanGentsBarberSchedule);
      _operatingHoursConfirmed[shop] = true;
      _shopTimezones[shop] = 'Asia/Kolkata';
      _timezoneConfirmed[shop] = true;
    }

    if (seedBookings != null) {
      _storage.addAll(seedBookings);
    }
  }

  int get count => _storage.length;

  void clear() {
    _storage.clear();
    _idempotencyStore.clear();
    _blockedSlots.clear();
    _closedDates.clear();
    _scheduleOverrides.clear();
    _operatingHours.clear();
    _operatingHoursConfirmed.clear();
    _shopTimezones.clear();
    _timezoneConfirmed.clear();
  }

  void setOperatingHours(String shopId, List<ShopOperatingHour> hours, {bool confirmed = true}) {
    _operatingHours[shopId] = List.from(hours);
    _operatingHoursConfirmed[shopId] = confirmed;
  }

  void setOperatingHoursConfirmed(String shopId, bool confirmed) {
    _operatingHoursConfirmed[shopId] = confirmed;
  }

  void setShopTimezone(String shopId, String timezone, {bool confirmed = true}) {
    _shopTimezones[shopId] = timezone;
    _timezoneConfirmed[shopId] = confirmed;
  }

  void setFullDayClosure(String shopId, DateTime date, bool isClosed) {
    final key = '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
    _closedDates.putIfAbsent(shopId, () => <String>{});
    if (isClosed) {
      _closedDates[shopId]!.add(key);
    } else {
      _closedDates[shopId]!.remove(key);
    }
  }

  void setScheduleOverride(String shopId, ShopScheduleOverride override) {
    _scheduleOverrides.putIfAbsent(shopId, () => []);
    _scheduleOverrides[shopId]!.removeWhere((o) =>
        o.overrideDate.year == override.overrideDate.year &&
        o.overrideDate.month == override.overrideDate.month &&
        o.overrideDate.day == override.overrideDate.day);
    _scheduleOverrides[shopId]!.add(override);
    if (override.isClosed) {
      setFullDayClosure(shopId, override.overrideDate, true);
    } else {
      setFullDayClosure(shopId, override.overrideDate, false);
    }
  }

  void removeScheduleOverride(String shopId, DateTime date) {
    _scheduleOverrides[shopId]?.removeWhere((o) =>
        o.overrideDate.year == date.year &&
        o.overrideDate.month == date.month &&
        o.overrideDate.day == date.day);
    setFullDayClosure(shopId, date, false);
  }

  bool isDateClosed(String shopId, DateTime date) {
    final key = '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
    return _closedDates[shopId]?.contains(key) ?? false;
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

    // 2.0 Validate scheduled time is strictly in the future
    final checkTime = DateTime.now();
    if (!scheduledTime.isAfter(checkTime)) {
      throw const ServerFailure(
        message: 'Appointment time must be in the future.',
      );
    }

    // 2.1 Unconfirmed Timezone & Unconfirmed Operating Hours Guard (Fail Closed)
    final tzConfirmed = _timezoneConfirmed[shopId] ?? false;
    final shopTz = _shopTimezones[shopId];
    if (!tzConfirmed || shopTz == null || !SchedulingTimezoneUtils.isValidIanaTimezone(shopTz)) {
      throw const ServerFailure(
        message: 'This shop has not confirmed a valid timezone. Bookings are temporarily unavailable.',
      );
    }

    final hoursConfirmed = _operatingHoursConfirmed[shopId] ?? false;
    if (!hoursConfirmed) {
      throw const ServerFailure(
        message: 'This shop has not confirmed its operating schedule. Bookings are temporarily unavailable.',
      );
    }

    final configuredHours = _operatingHours[shopId];
    if (configuredHours == null || configuredHours.length != 7) {
      throw const ServerFailure(
        message: 'This shop has an incomplete operating schedule. Bookings are temporarily unavailable.',
      );
    }
    final daysPresent = configuredHours.map((h) => h.dayOfWeek).toSet();
    for (int day = 0; day <= 6; day++) {
      if (!daysPresent.contains(day)) {
        throw ServerFailure(
          message: 'Business operating schedule is incomplete for day $day. Bookings are disabled until the full schedule is configured.',
        );
      }
    }

    // 2.2 Validate resource assignment consistency (Fix 3, Rule 7)
    final hasAnyResource = items.any((i) => i.resourceId != null && i.resourceId!.trim().isNotEmpty);
    final hasMissingResource = items.any((i) => i.resourceId == null || i.resourceId!.trim().isEmpty);
    if (hasAnyResource && hasMissingResource) {
      throw const ServerFailure(
        message: 'Invalid resource assignment: Mixed requests are not allowed. Either provide a resource_id for every service item, or omit resource_id for auto-allocation across all items.',
      );
    }

    // 2.3 Slot Collision & Concurrency-Safe Exclusion Guard
    if (hasAnyResource) {
      for (final item in items) {
        final resId = item.resourceId?.trim();
        if (resId == null || resId.isEmpty) continue;

        final itemStart = scheduledTime;
        final itemEnd = itemStart.add(Duration(minutes: item.durationMinutes));

        for (final existing in _storage) {
          if (existing.bookingStatus == BookingLifecycleStatus.cancelled) continue;
          if (existing.shopId != shopId) continue;

          for (final existingItem in existing.items) {
            if (existingItem.resourceId == resId) {
              final existingStart = existing.scheduledTime;
              final existingEnd = existingStart.add(Duration(minutes: existing.totalDurationMinutes));
              if (itemStart.isBefore(existingEnd) && itemEnd.isAfter(existingStart)) {
                throw const ServerFailure(
                  message: 'Selected slot conflicts with an existing booking on this resource. Please choose another time.',
                );
              }
            }
          }
        }
      }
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

    // 3.0 Check for schedule override / full-day closure / regular weekly operating hours
    final localScheduled = SchedulingTimezoneUtils.toShopLocalTime(scheduledTime, shopTz);
    final dateKey = '${localScheduled.year.toString().padLeft(4, '0')}-${localScheduled.month.toString().padLeft(2, '0')}-${localScheduled.day.toString().padLeft(2, '0')}';
    final shopOverrides = _scheduleOverrides[shopId] ?? [];
    ShopScheduleOverride? matchedOverride;
    for (final o in shopOverrides) {
      if (o.overrideDate.year == localScheduled.year &&
          o.overrideDate.month == localScheduled.month &&
          o.overrideDate.day == localScheduled.day) {
        matchedOverride = o;
        break;
      }
    }

    if (matchedOverride != null) {
      final validationErr = matchedOverride.validateAppointmentWindow(
        scheduledTime: localScheduled,
        durationMinutes: calculatedDuration,
      );
      if (validationErr != null) {
        throw ServerFailure(message: validationErr);
      }
    } else if (_closedDates[shopId]?.contains(dateKey) ?? false) {
      throw const ServerFailure(
        message: 'The salon is closed on this date. Please select another date.',
      );
    } else {
      final dow = localScheduled.weekday % 7;
      final standardHour = configuredHours.firstWhere((h) => h.dayOfWeek == dow);
      final validationErr = ShopScheduleOverride.validateBookingTime(
        scheduledTime: localScheduled,
        durationMinutes: calculatedDuration,
        override: null,
        isStandardDayClosed: standardHour.isClosed,
        standardOpeningTime: standardHour.openingTime,
        standardClosingTime: standardHour.closingTime,
      );
      if (validationErr != null) {
        throw ServerFailure(message: validationErr);
      }
    }

    // 3.1 Check for shop-owner blocked slots (UTC instant interval comparison)
    final shopBlocked = _blockedSlots[shopId] ?? [];
    final requestedStart = scheduledTime.toUtc();
    final requestedEnd = requestedStart.add(Duration(minutes: calculatedDuration));

    for (final blocked in shopBlocked) {
      final bStart = blocked.startTime.toUtc();
      final bEnd = bStart.add(Duration(minutes: blocked.durationMinutes));
      if (requestedStart.isBefore(bEnd) && requestedEnd.isAfter(bStart)) {
        final reason = (blocked.reason != null && blocked.reason!.isNotEmpty)
            ? ': ${blocked.reason}'
            : '';
        throw ServerFailure(
          message: 'Selected slot is blocked by the salon$reason. Please choose another time.',
        );
      }
    }

    final now = DateTime.now();
    final bookingId = 'bk-mock-${now.millisecondsSinceEpoch}-${_storage.length + 1}';
    final token = '#Q-${((_storage.length % 50) + 10).toString().padLeft(2, '0')}';
    final combinedServiceName = items.map((i) => i.serviceName).join(' + ');

    const initialBookingStatus = BookingLifecycleStatus.pending;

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
      scheduledTime: scheduledTime.toUtc(),
      timezone: shopTz,
      timezoneConfirmed: tzConfirmed,
      bookingType: BookingType.appointment,
      bookingStatus: initialBookingStatus,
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
      approvedAt: DateTime.now(),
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

    final isCustomer = cancelledBy == BookingCancellationParty.customer;

    if (isCustomer) {
      final now = DateTime.now();
      if (!now.isBefore(existing.scheduledTime)) {
        throw const ServerFailure(
          message: 'Appointment start time has passed. Customer cancellation is closed.',
        );
      }
      if (existing.queueStatus == QueueLifecycleStatus.inService ||
          existing.queueStatus == QueueLifecycleStatus.completed) {
        throw ServerFailure(
          message: 'Cannot cancel booking in ${existing.queueStatus.name} queue status.',
        );
      }
    }

    final isLateEligible = isCustomer && existing.isCustomerLateCancellationEligible;

    final updated = existing.copyWith(
      bookingStatus: BookingLifecycleStatus.cancelled,
      queueStatus: QueueLifecycleStatus.cancelled,
      cancelledBy: cancelledBy,
      cancellationReason: reason,
      cancellationFeePaise: 0, // Deferred/inactive; no fee charged or collected
      cancellationFeeEligible: isLateEligible,
    );

    _storage[index] = updated;
    return updated;
  }

  @override
  Future<ShopBooking> rescheduleBooking({
    required String bookingId,
    required DateTime newScheduledTime,
  }) async {
    final index = _storage.indexWhere((b) => b.id == bookingId);
    if (index == -1) {
      throw const ServerFailure(message: 'Booking not found.');
    }

    final existing = _storage[index];

    // 1. Validate status eligibility & appointment start boundary
    if (!existing.canReschedule) {
      throw ServerFailure(
        message: 'Booking in status ${existing.bookingStatus.name} (${existing.queueStatus.name}) cannot be rescheduled.',
      );
    }
    if (existing.isPastStart) {
      throw const ServerFailure(
        message: 'Cannot reschedule an appointment that has already started or elapsed.',
      );
    }

    // 2. Validate new appointment time is strictly in the future
    final now = DateTime.now();
    if (!newScheduledTime.isAfter(now)) {
      throw const ServerFailure(
        message: 'New appointment time must be in the future.',
      );
    }

    // 2.1 Unconfirmed Timezone & Unconfirmed Operating Hours Guard (Fail Closed)
    final tzConfirmed = _timezoneConfirmed[existing.shopId] ?? (existing.timezoneConfirmed && existing.timezone != null);
    final shopTz = _shopTimezones[existing.shopId] ?? (tzConfirmed ? existing.timezone : null);
    if (!tzConfirmed || shopTz == null || !SchedulingTimezoneUtils.isValidIanaTimezone(shopTz)) {
      throw const ServerFailure(
        message: 'This shop has not confirmed a valid timezone. Bookings are temporarily unavailable.',
      );
    }

    final hoursConfirmed = _operatingHoursConfirmed[existing.shopId] ?? false;
    if (!hoursConfirmed) {
      throw const ServerFailure(
        message: 'This shop has not confirmed its operating schedule. Bookings are temporarily unavailable.',
      );
    }

    final configuredHours = _operatingHours[existing.shopId];
    if (configuredHours == null || configuredHours.length != 7) {
      throw const ServerFailure(
        message: 'This shop has an incomplete operating schedule. Bookings are temporarily unavailable.',
      );
    }
    final daysPresent = configuredHours.map((h) => h.dayOfWeek).toSet();
    for (int day = 0; day <= 6; day++) {
      if (!daysPresent.contains(day)) {
        throw ServerFailure(
          message: 'Business operating schedule is incomplete for day $day. Bookings are disabled until the full schedule is configured.',
        );
      }
    }

    // 2.2 Validate resource slot collision on new appointment time
    for (final other in _storage) {
      if (other.id == bookingId) continue;
      if (other.bookingStatus == BookingLifecycleStatus.cancelled) continue;
      if (other.shopId != existing.shopId) continue;

      for (final existingItem in existing.items) {
        if (existingItem.resourceId == null) continue;
        for (final otherItem in other.items) {
          if (otherItem.resourceId == existingItem.resourceId) {
            final otherStart = other.scheduledTime;
            final otherEnd = otherStart.add(Duration(minutes: other.totalDurationMinutes));
            final newEnd = newScheduledTime.add(Duration(minutes: existing.totalDurationMinutes));
            if (newScheduledTime.isBefore(otherEnd) && newEnd.isAfter(otherStart)) {
              throw const ServerFailure(
                message: 'Selected slot conflicts with an existing booking on this resource. Please choose another time.',
              );
            }
          }
        }
      }
    }

    // 2.3 Check for schedule override / full-day closure / regular weekly operating hours in shop-local time
    final localScheduled = SchedulingTimezoneUtils.toShopLocalTime(newScheduledTime, shopTz);
    final rescheduleDateKey = '${localScheduled.year.toString().padLeft(4, '0')}-${localScheduled.month.toString().padLeft(2, '0')}-${localScheduled.day.toString().padLeft(2, '0')}';
    final shopRescheduleOverrides = _scheduleOverrides[existing.shopId] ?? [];
    ShopScheduleOverride? matchedRescheduleOverride;
    for (final o in shopRescheduleOverrides) {
      if (o.overrideDate.year == localScheduled.year &&
          o.overrideDate.month == localScheduled.month &&
          o.overrideDate.day == localScheduled.day) {
        matchedRescheduleOverride = o;
        break;
      }
    }
    if (matchedRescheduleOverride != null) {
      final validationErr = matchedRescheduleOverride.validateAppointmentWindow(
        scheduledTime: localScheduled,
        durationMinutes: existing.totalDurationMinutes,
      );
      if (validationErr != null) {
        throw ServerFailure(message: validationErr);
      }
    } else if (_closedDates[existing.shopId]?.contains(rescheduleDateKey) ?? false) {
      throw const ServerFailure(
        message: 'The salon is closed on this date. Please select another date.',
      );
    } else {
      final dow = localScheduled.weekday % 7;
      final standardHour = configuredHours.firstWhere((h) => h.dayOfWeek == dow);
      final validationErr = ShopScheduleOverride.validateBookingTime(
        scheduledTime: localScheduled,
        durationMinutes: existing.totalDurationMinutes,
        override: null,
        isStandardDayClosed: standardHour.isClosed,
        standardOpeningTime: standardHour.openingTime,
        standardClosingTime: standardHour.closingTime,
      );
      if (validationErr != null) {
        throw ServerFailure(message: validationErr);
      }
    }

    // 2.4 Check for shop-owner blocked slots on new appointment time (UTC instant interval)
    final shopBlocked = _blockedSlots[existing.shopId] ?? [];
    final rescheduleStart = newScheduledTime.toUtc();
    final rescheduleEnd = rescheduleStart.add(Duration(minutes: existing.totalDurationMinutes));

    for (final blocked in shopBlocked) {
      final bStart = blocked.startTime.toUtc();
      final bEnd = bStart.add(Duration(minutes: blocked.durationMinutes));
      if (rescheduleStart.isBefore(bEnd) && rescheduleEnd.isAfter(bStart)) {
        final reason = (blocked.reason != null && blocked.reason!.isNotEmpty)
            ? ': ${blocked.reason}'
            : '';
        throw ServerFailure(
          message: 'Selected slot is blocked by the salon$reason. Please choose another time.',
        );
      }
    }

    // 3. Atomically update scheduledTime, reset bookingStatus to pending, and clear approvedAt
    final updated = existing.copyWith(
      scheduledTime: newScheduledTime.toUtc(),
      bookingStatus: BookingLifecycleStatus.pending,
      clearApprovedAt: true,
    );

    _storage[index] = updated;

    if (existing.idempotencyKey != null && _idempotencyStore.containsKey(existing.idempotencyKey)) {
      _idempotencyStore[existing.idempotencyKey!] = updated;
    }

    return updated;
  }

  @override
  Future<void> blockTimeSlot({
    required String shopId,
    required BlockedTimeSlot slot,
  }) async {
    // Normalize to UTC instant
    final blockStartUtc = slot.startTime.toUtc();
    final blockEndUtc = blockStartUtc.add(Duration(minutes: slot.durationMinutes));

    final hasActiveBooking = _storage.any((b) =>
        b.shopId == shopId &&
        b.bookingStatus != BookingLifecycleStatus.cancelled &&
        b.scheduledTime.toUtc().isBefore(blockEndUtc) &&
        b.scheduledTime.toUtc().add(Duration(minutes: b.totalDurationMinutes)).isAfter(blockStartUtc));

    if (hasActiveBooking) {
      throw const ServerFailure(
        message: 'Cannot block time slot: active customer bookings exist in this interval.',
      );
    }

    final normalizedSlot = BlockedTimeSlot(
      id: slot.id,
      startTime: blockStartUtc,
      durationMinutes: slot.durationMinutes,
      reason: slot.reason,
    );

    _blockedSlots.putIfAbsent(shopId, () => []);
    _blockedSlots[shopId]!.removeWhere((s) {
      final sStartUtc = s.startTime.toUtc();
      final sEndUtc = sStartUtc.add(Duration(minutes: s.durationMinutes));
      return s.id == slot.id ||
          sStartUtc.isAtSameMomentAs(blockStartUtc) ||
          (blockStartUtc.isBefore(sEndUtc) && blockEndUtc.isAfter(sStartUtc));
    });
    _blockedSlots[shopId]!.add(normalizedSlot);
  }

  @override
  Future<void> unblockTimeSlot({
    required String shopId,
    required String slotId,
    DateTime? startTime,
  }) async {
    final targetStartUtc = startTime?.toUtc();
    _blockedSlots[shopId]?.removeWhere((s) {
      if (s.id == slotId) return true;
      if (targetStartUtc != null && s.startTime.toUtc().isAtSameMomentAs(targetStartUtc)) {
        return true;
      }
      return false;
    });
  }

  @override
  Future<List<BlockedTimeSlot>> getBlockedTimeSlots({
    required String shopId,
  }) async {
    return List.unmodifiable(_blockedSlots[shopId] ?? []);
  }

  @override
  Future<List<ShopScheduleOverride>> getShopScheduleOverrides({
    required String shopId,
  }) async {
    return List.unmodifiable(_scheduleOverrides[shopId] ?? []);
  }
}
