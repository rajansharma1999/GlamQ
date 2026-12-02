import 'package:flutter/foundation.dart';
import '../../../../core/utils/catalog_identifiers.dart';
import '../../../../core/utils/scheduling_timezone_utils.dart';

/// Lifecycle status of an appointment/booking.
enum BookingLifecycleStatus {
  pending,
  confirmed,
  completed,
  cancelled;

  String get displayName {
    switch (this) {
      case BookingLifecycleStatus.pending:
        return 'Pending Approval';
      case BookingLifecycleStatus.confirmed:
        return 'Confirmed';
      case BookingLifecycleStatus.completed:
        return 'Completed';
      case BookingLifecycleStatus.cancelled:
        return 'Cancelled';
    }
  }
}

/// Lifecycle status of customer's queue/service turn.
enum QueueLifecycleStatus {
  notCheckedIn,
  waiting,
  inService,
  completed,
  cancelled;

  String get displayName {
    switch (this) {
      case QueueLifecycleStatus.notCheckedIn:
        return 'Not Checked In';
      case QueueLifecycleStatus.waiting:
        return 'Arrived / Waiting';
      case QueueLifecycleStatus.inService:
        return 'In Service';
      case QueueLifecycleStatus.completed:
        return 'Service Completed';
      case QueueLifecycleStatus.cancelled:
        return 'Turn Cancelled';
    }
  }
}

/// Booking type: scheduled appointment vs walk-in arrival.
enum BookingType {
  appointment,
  walkIn;

  String get displayName {
    switch (this) {
      case BookingType.appointment:
        return 'Appointment';
      case BookingType.walkIn:
        return 'Walk-In';
    }
  }
}

/// Payment collection method: direct-to-shop vs GlamQ-collected online.
enum PaymentCollectionMethod {
  directToShop,
  glamQCollected;

  String get displayName {
    switch (this) {
      case PaymentCollectionMethod.directToShop:
        return 'Direct to Shop (Cash/UPI)';
      case PaymentCollectionMethod.glamQCollected:
        return 'GlamQ Prepaid Online';
    }
  }
}

/// Payment settlement status.
enum PaymentSettlementStatus {
  pending,
  collected,
  settled,
  refunded,
  partiallyRefunded;

  String get displayName {
    switch (this) {
      case PaymentSettlementStatus.pending:
        return 'Payment Pending';
      case PaymentSettlementStatus.collected:
        return 'Collected';
      case PaymentSettlementStatus.settled:
        return 'Settled';
      case PaymentSettlementStatus.refunded:
        return 'Refunded';
      case PaymentSettlementStatus.partiallyRefunded:
        return 'Partially Refunded';
    }
  }
}

/// Discount funding source.
enum DiscountFundingSource {
  none,
  shop,
  glamQ;

  String get displayName {
    switch (this) {
      case DiscountFundingSource.none:
        return 'None';
      case DiscountFundingSource.shop:
        return 'Shop Funded';
      case DiscountFundingSource.glamQ:
        return 'GlamQ Promotional';
    }
  }
}

/// Initiator of a cancellation.
enum BookingCancellationParty {
  none,
  customer,
  shopOwner;

  String get displayName {
    switch (this) {
      case BookingCancellationParty.none:
        return 'N/A';
      case BookingCancellationParty.customer:
        return 'Customer';
      case BookingCancellationParty.shopOwner:
        return 'Shop Owner';
    }
  }
}

/// Represents an individual service item within a multi-service booking.
///
/// Keeps an immutable price snapshot at the moment of booking so that
/// future shop catalog price updates do not retroactively rewrite historical records.
@immutable
class BookingServiceItem {
  final String serviceId;
  final String serviceName;
  final int pricePaise;
  final int durationMinutes;
  final String? category;
  final String? stylistName;
  final String? resourceId;

  const BookingServiceItem({
    required this.serviceId,
    required this.serviceName,
    required this.pricePaise,
    required this.durationMinutes,
    this.category,
    this.stylistName,
    this.resourceId,
  });

  String get priceFormatted => ShopBooking.formatPaise(pricePaise);

  Map<String, dynamic> toMap([String? bookingId]) {
    final map = <String, dynamic>{
      'service_id': serviceId,
      'service_name': serviceName,
      'price_paise': pricePaise,
      'duration_minutes': durationMinutes,
      'category': category,
      'stylist_name': stylistName,
    };
    if (bookingId != null) {
      map['booking_id'] = bookingId;
    }
    if (resourceId != null && resourceId!.trim().isNotEmpty) {
      map['resource_id'] = resourceId!.trim();
    }
    return map;
  }

  factory BookingServiceItem.fromMap(Map<String, dynamic> map) {
    return BookingServiceItem(
      serviceId: (map['service_id'] as String?) ?? '',
      serviceName: (map['service_name'] as String?) ?? '',
      pricePaise: (map['price_paise'] as num?)?.toInt() ?? 0,
      durationMinutes: (map['duration_minutes'] as num?)?.toInt() ?? 0,
      category: map['category'] as String?,
      stylistName: map['stylist_name'] as String?,
      resourceId: map['resource_id'] as String?,
    );
  }
}

/// Model representing a Shop Owner booking and associated queue/financial record.
///
/// Supports multi-service bookings (1 logical booking with multiple [BookingServiceItem]s).
/// All monetary values are maintained in integer paise (1 INR = 100 paise)
/// for exact arithmetic without floating point rounding errors.
@immutable
class ShopBooking {
  final String id;
  final String token;
  final String shopId;
  final String shopName;
  final String? shopAddress;
  final String? idempotencyKey;
  final String customerName;
  final String customerPhone;
  final String serviceName;
  final int serviceDurationMinutes;
  final String stylistName;
  final DateTime scheduledTime;
  final BookingType bookingType;
  final BookingLifecycleStatus bookingStatus;
  final QueueLifecycleStatus queueStatus;
  final DateTime? checkInTime;
  final DateTime? serviceStartTime;
  final DateTime? serviceEndTime;

  /// Individual services included in this logical booking.
  final List<BookingServiceItem> items;

  // Financial fields in integer paise
  final int originalPricePaise;
  final int discountPaise;
  final DiscountFundingSource discountFunding;
  final int taxBasisPaise;
  final int applicableTaxPaise;
  final int finalPricePaise;
  final PaymentCollectionMethod paymentMethod;
  final PaymentSettlementStatus paymentStatus;
  final int collectedPaise;
  final int refundPaise;
  final int platformFeePaise;

  // Cancellation details and fee policy
  final String? cancellationReason;
  final BookingCancellationParty cancelledBy;
  final int cancellationFeePaise;
  final bool cancellationFeeEligible;
  final String? timezone;
  final bool timezoneConfirmed;
  final bool isMockData;
  final DateTime? approvedAt;

  ShopBooking({
    required this.id,
    required this.token,
    this.shopId = 'shop-1',
    String? shopName,
    this.shopAddress,
    this.timezone,
    this.timezoneConfirmed = false,
    this.idempotencyKey,
    required this.customerName,
    required this.customerPhone,
    required this.serviceName,
    required this.serviceDurationMinutes,
    required this.stylistName,
    required this.scheduledTime,
    this.bookingType = BookingType.appointment,
    required this.bookingStatus,
    required this.queueStatus,
    this.checkInTime,
    this.serviceStartTime,
    this.serviceEndTime,
    List<BookingServiceItem>? items,
    required this.originalPricePaise,
    this.discountPaise = 0,
    this.discountFunding = DiscountFundingSource.none,
    this.taxBasisPaise = 0,
    this.applicableTaxPaise = 0,
    required this.finalPricePaise,
    this.paymentMethod = PaymentCollectionMethod.directToShop,
    this.paymentStatus = PaymentSettlementStatus.pending,
    this.collectedPaise = 0,
    this.refundPaise = 0,
    int? platformFeePaise,
    this.cancellationReason,
    this.cancelledBy = BookingCancellationParty.none,
    this.cancellationFeePaise = 0,
    this.cancellationFeeEligible = false,
    this.isMockData = true,
    this.approvedAt,
  })  : platformFeePaise = platformFeePaise ??
            (isMockData && bookingStatus == BookingLifecycleStatus.completed
                ? 800
                : 0),
        shopName = (shopName != null && shopName.trim().isNotEmpty)
            ? shopName.trim()
            : ((shopId == 'shop_6885ada9ddab' ||
                    CatalogIdentifiers.canonicalShopId(shopId).contains('laxmi'))
                ? 'Laxmi beauty parlour'
                : (shopId == 'urban_gents_barber' || shopId == 'shop-1'
                    ? 'Urban Gents Barber'
                    : 'Partner Shop')),
        items = items ??
            [
              BookingServiceItem(
                serviceId: 'srv-$id',
                serviceName: serviceName,
                pricePaise: finalPricePaise,
                durationMinutes: serviceDurationMinutes,
                stylistName: stylistName,
              ),
            ];

  /// Combined duration of all selected services in minutes.
  int get totalDurationMinutes {
    if (items.isEmpty) return serviceDurationMinutes;
    return items.fold<int>(0, (sum, item) => sum + item.durationMinutes);
  }

  /// Number of individual services included in this logical booking.
  int get serviceItemCount => items.length;

  /// Combined summary of all service titles (e.g. "Haircut + Beard Trim").
  String get itemsSummary => items.map((e) => e.serviceName).join(' + ');

  /// Check whether customer can be checked in to queue.
  bool get canCheckIn =>
      bookingStatus == BookingLifecycleStatus.confirmed &&
      queueStatus == QueueLifecycleStatus.notCheckedIn;

  /// Check whether service can be started.
  bool get canStartService =>
      bookingStatus == BookingLifecycleStatus.confirmed &&
      queueStatus == QueueLifecycleStatus.waiting;

  /// Check whether service can be completed.
  bool get canCompleteService =>
      bookingStatus == BookingLifecycleStatus.confirmed &&
      queueStatus == QueueLifecycleStatus.inService;

  /// Check whether booking can be accepted.
  bool get canAccept => bookingStatus == BookingLifecycleStatus.pending;

  /// Check whether booking can be cancelled by shop owner or internal logic.
  bool get canCancel =>
      bookingStatus != BookingLifecycleStatus.completed &&
      bookingStatus != BookingLifecycleStatus.cancelled;

  /// Whether the appointment scheduled start time has arrived or passed.
  bool get isPastStart => !DateTime.now().isBefore(scheduledTime);

  /// Check whether customer can initiate cancellation for this booking.
  ///
  /// Enforces GlamQ Rule 4:
  /// - Booking cannot be in completed or cancelled state.
  /// - Queue status cannot be inService or completed.
  /// - Customer cancellation is strictly blocked once scheduled start has arrived or passed.
  bool get canCustomerCancel =>
      canCancel &&
      queueStatus != QueueLifecycleStatus.inService &&
      queueStatus != QueueLifecycleStatus.completed &&
      !isPastStart;

  /// Whether customer cancellation would be eligible for late-cancellation fee policy (₹2).
  ///
  /// Criteria:
  /// - Must be explicitly approved (bookingStatus == confirmed && approvedAt != null).
  /// - Remaining time until scheduled start is less than or equal to 1 hour (<= 60 minutes).
  /// - Start time has not yet arrived (remaining > Duration.zero).
  bool get isCustomerLateCancellationEligible {
    if (bookingStatus != BookingLifecycleStatus.confirmed || approvedAt == null) {
      return false;
    }
    final remaining = scheduledTime.difference(DateTime.now());
    return remaining > Duration.zero && remaining <= const Duration(hours: 1);
  }

  /// Check whether booking can be rescheduled by customer.
  ///
  /// Rescheduling is permitted only for upcoming appointments that have not yet started:
  /// - Appointment start time has not arrived or passed (!isPastStart)
  /// - Pending bookings (awaiting shop confirmation)
  /// - Confirmed bookings that have not yet checked into the waiting queue
  bool get canReschedule =>
      !isPastStart &&
      (bookingStatus == BookingLifecycleStatus.pending ||
          (bookingStatus == BookingLifecycleStatus.confirmed &&
              queueStatus == QueueLifecycleStatus.notCheckedIn));

  /// Formats integer paise to INR string with Indian thousands separators (e.g. ₹4,200).
  static String formatPaise(int paise) {
    final rupees = paise ~/ 100;
    final paiseRemainder = paise.abs() % 100;
    final s = rupees.abs().toString();
    final buffer = StringBuffer();
    int count = 0;
    for (int i = s.length - 1; i >= 0; i--) {
      buffer.write(s[i]);
      count++;
      if (i > 0) {
        if (count == 3 || (count > 3 && (count - 3) % 2 == 0)) {
          buffer.write(',');
        }
      }
    }
    final formattedRupees = buffer.toString().split('').reversed.join('');
    final prefix = paise < 0 ? '-₹' : '₹';
    if (paiseRemainder == 0) {
      return '$prefix$formattedRupees';
    } else {
      return '$prefix$formattedRupees.${paiseRemainder.toString().padLeft(2, '0')}';
    }
  }

  /// Original price formatted in INR string (e.g. ₹500).
  String get originalPriceFormatted => formatPaise(originalPricePaise);

  /// Final price formatted in INR string (e.g. ₹500).
  String get finalPriceFormatted => formatPaise(finalPricePaise);

  /// Discount formatted in INR string.
  String get discountFormatted => formatPaise(discountPaise);

  /// Refund formatted in INR string.
  String get refundFormatted => formatPaise(refundPaise);

  /// Cancellation fee formatted in INR string (e.g. ₹2).
  String get cancellationFeeFormatted => formatPaise(cancellationFeePaise);

  /// Platform fee formatted in INR string (e.g. ₹8 or ₹0).
  String get platformFeeFormatted => formatPaise(platformFeePaise);

  /// Formatted scheduled appointment date and time in the shop's configured timezone (e.g. "23/10/2026 • 2:30 PM").
  /// If the shop timezone is missing or unconfirmed, formats local time with an explicit disclosure suffix.
  String get scheduledDateTimeFormatted {
    if (timezone != null &&
        timezoneConfirmed &&
        SchedulingTimezoneUtils.isValidIanaTimezone(timezone)) {
      final local = SchedulingTimezoneUtils.toShopLocalTime(scheduledTime, timezone!);
      final h = local.hour > 12
          ? local.hour - 12
          : (local.hour == 0 ? 12 : local.hour);
      final m = local.minute.toString().padLeft(2, '0');
      final amPm = local.hour >= 12 ? 'PM' : 'AM';
      final d = local.day.toString().padLeft(2, '0');
      final mo = local.month.toString().padLeft(2, '0');
      return '$d/$mo/${local.year} • $h:$m $amPm';
    }

    final fallback = scheduledTime.toLocal();
    final h = fallback.hour > 12
        ? fallback.hour - 12
        : (fallback.hour == 0 ? 12 : fallback.hour);
    final m = fallback.minute.toString().padLeft(2, '0');
    final amPm = fallback.hour >= 12 ? 'PM' : 'AM';
    final d = fallback.day.toString().padLeft(2, '0');
    final mo = fallback.month.toString().padLeft(2, '0');
    return '$d/$mo/${fallback.year} • $h:$m $amPm (Timezone unconfirmed)';
  }

  /// Copies this instance with updated fields.
  ShopBooking copyWith({
    String? id,
    String? token,
    String? shopId,
    String? shopName,
    String? shopAddress,
    String? idempotencyKey,
    String? customerName,
    String? customerPhone,
    String? serviceName,
    int? serviceDurationMinutes,
    String? stylistName,
    DateTime? scheduledTime,
    BookingType? bookingType,
    BookingLifecycleStatus? bookingStatus,
    QueueLifecycleStatus? queueStatus,
    DateTime? checkInTime,
    DateTime? serviceStartTime,
    DateTime? serviceEndTime,
    List<BookingServiceItem>? items,
    int? originalPricePaise,
    int? discountPaise,
    DiscountFundingSource? discountFunding,
    int? taxBasisPaise,
    int? applicableTaxPaise,
    int? finalPricePaise,
    PaymentCollectionMethod? paymentMethod,
    PaymentSettlementStatus? paymentStatus,
    int? collectedPaise,
    int? refundPaise,
    String? cancellationReason,
    BookingCancellationParty? cancelledBy,
    int? cancellationFeePaise,
    bool? cancellationFeeEligible,
    int? platformFeePaise,
    String? timezone,
    bool? timezoneConfirmed,
    bool? isMockData,
    DateTime? approvedAt,
    bool clearApprovedAt = false,
  }) {
    return ShopBooking(
      id: id ?? this.id,
      token: token ?? this.token,
      shopId: shopId ?? this.shopId,
      shopName: shopName ?? this.shopName,
      shopAddress: shopAddress ?? this.shopAddress,
      timezone: timezone ?? this.timezone,
      timezoneConfirmed: timezoneConfirmed ?? this.timezoneConfirmed,
      idempotencyKey: idempotencyKey ?? this.idempotencyKey,
      customerName: customerName ?? this.customerName,
      customerPhone: customerPhone ?? this.customerPhone,
      serviceName: serviceName ?? this.serviceName,
      serviceDurationMinutes: serviceDurationMinutes ?? this.serviceDurationMinutes,
      stylistName: stylistName ?? this.stylistName,
      scheduledTime: scheduledTime ?? this.scheduledTime,
      bookingType: bookingType ?? this.bookingType,
      bookingStatus: bookingStatus ?? this.bookingStatus,
      queueStatus: queueStatus ?? this.queueStatus,
      checkInTime: checkInTime ?? this.checkInTime,
      serviceStartTime: serviceStartTime ?? this.serviceStartTime,
      serviceEndTime: serviceEndTime ?? this.serviceEndTime,
      items: items ?? this.items,
      originalPricePaise: originalPricePaise ?? this.originalPricePaise,
      discountPaise: discountPaise ?? this.discountPaise,
      discountFunding: discountFunding ?? this.discountFunding,
      taxBasisPaise: taxBasisPaise ?? this.taxBasisPaise,
      applicableTaxPaise: applicableTaxPaise ?? this.applicableTaxPaise,
      finalPricePaise: finalPricePaise ?? this.finalPricePaise,
      paymentMethod: paymentMethod ?? this.paymentMethod,
      paymentStatus: paymentStatus ?? this.paymentStatus,
      collectedPaise: collectedPaise ?? this.collectedPaise,
      refundPaise: refundPaise ?? this.refundPaise,
      cancellationReason: cancellationReason ?? this.cancellationReason,
      cancelledBy: cancelledBy ?? this.cancelledBy,
      cancellationFeePaise: cancellationFeePaise ?? this.cancellationFeePaise,
      cancellationFeeEligible: cancellationFeeEligible ?? this.cancellationFeeEligible,
      platformFeePaise: platformFeePaise ?? this.platformFeePaise,
      isMockData: isMockData ?? this.isMockData,
      approvedAt: clearApprovedAt ? null : (approvedAt ?? this.approvedAt),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'token': token,
      'shop_id': shopId,
      'shop_name': shopName,
      'shop_address': shopAddress,
      'timezone': timezone,
      'timezone_confirmed': timezoneConfirmed,
      'idempotency_key': idempotencyKey,
      'customer_name': customerName,
      'customer_phone': customerPhone,
      'service_name': serviceName,
      'service_duration_minutes': serviceDurationMinutes,
      'stylist_name': stylistName,
      'scheduled_time': scheduledTime.toIso8601String(),
      'booking_type': bookingType.name,
      'booking_status': bookingStatus.name,
      'queue_status': queueStatus.name,
      'check_in_time': checkInTime?.toIso8601String(),
      'service_start_time': serviceStartTime?.toIso8601String(),
      'service_end_time': serviceEndTime?.toIso8601String(),
      'original_price_paise': originalPricePaise,
      'discount_paise': discountPaise,
      'discount_funding': discountFunding.name,
      'tax_basis_paise': taxBasisPaise,
      'applicable_tax_paise': applicableTaxPaise,
      'final_price_paise': finalPricePaise,
      'payment_method': paymentMethod.name,
      'payment_status': paymentStatus.name,
      'collected_paise': collectedPaise,
      'refund_paise': refundPaise,
      'cancellation_reason': cancellationReason,
      'cancelled_by': cancelledBy.name,
      'cancellation_fee_paise': cancellationFeePaise,
      'cancellation_fee_eligible': cancellationFeeEligible,
      'platform_fee_paise': platformFeePaise,
      'is_mock_data': isMockData,
      'approved_at': approvedAt?.toIso8601String(),
    };
  }

  factory ShopBooking.fromMap(
    Map<String, dynamic> map, {
    List<BookingServiceItem>? items,
  }) {
    BookingLifecycleStatus parseBookingStatus(String? val) {
      return BookingLifecycleStatus.values.firstWhere(
        (e) => e.name == val,
        orElse: () => BookingLifecycleStatus.confirmed,
      );
    }

    QueueLifecycleStatus parseQueueStatus(String? val) {
      return QueueLifecycleStatus.values.firstWhere(
        (e) => e.name == val,
        orElse: () => QueueLifecycleStatus.notCheckedIn,
      );
    }

    BookingType parseBookingType(String? val) {
      return BookingType.values.firstWhere(
        (e) => e.name == val,
        orElse: () => BookingType.appointment,
      );
    }

    PaymentCollectionMethod parsePaymentMethod(String? val) {
      return PaymentCollectionMethod.values.firstWhere(
        (e) => e.name == val,
        orElse: () => PaymentCollectionMethod.directToShop,
      );
    }

    PaymentSettlementStatus parsePaymentStatus(String? val) {
      return PaymentSettlementStatus.values.firstWhere(
        (e) => e.name == val,
        orElse: () => PaymentSettlementStatus.pending,
      );
    }

    DiscountFundingSource parseDiscountFunding(String? val) {
      return DiscountFundingSource.values.firstWhere(
        (e) => e.name == val,
        orElse: () => DiscountFundingSource.none,
      );
    }

    BookingCancellationParty parseCancelledBy(String? val) {
      return BookingCancellationParty.values.firstWhere(
        (e) => e.name == val,
        orElse: () => BookingCancellationParty.none,
      );
    }

    DateTime parseDateTime(dynamic val) {
      if (val is DateTime) return val;
      if (val is String) {
        final parsed = DateTime.tryParse(val);
        if (parsed != null) return parsed;
      }
      return DateTime.now();
    }

    DateTime? parseNullableDateTime(dynamic val) {
      if (val == null) return null;
      if (val is DateTime) return val;
      if (val is String) return DateTime.tryParse(val);
      return null;
    }

    List<BookingServiceItem>? resolvedItems = items;
    if (resolvedItems == null && map['items'] is List) {
      resolvedItems = (map['items'] as List)
          .whereType<Map<String, dynamic>>()
          .map((itemMap) => BookingServiceItem.fromMap(itemMap))
          .toList();
    }

    final rawShopId = (map['shop_id'] as String?) ?? 'shop-1';
    final rawShopName = (map['shop_name'] as String?)?.trim();
    String resolvedShopName;
    if (rawShopName != null && rawShopName.isNotEmpty) {
      resolvedShopName = rawShopName;
    } else if (rawShopId == 'shop_6885ada9ddab' ||
        CatalogIdentifiers.canonicalShopId(rawShopId).contains('laxmi')) {
      resolvedShopName = 'Laxmi beauty parlour';
    } else if (rawShopId == 'urban_gents_barber' || rawShopId == 'shop-1') {
      resolvedShopName = 'Urban Gents Barber';
    } else {
      resolvedShopName = 'Partner Shop';
    }

    final rawTimezone = map['timezone'] as String?;
    final String? validTz = (rawTimezone != null && SchedulingTimezoneUtils.isValidIanaTimezone(rawTimezone))
        ? rawTimezone.trim()
        : null;
    final bool rawTzConfirmed = (map['timezone_confirmed'] as bool?) ?? false;
    final bool isMock = (map['is_mock_data'] as bool?) ?? false;
    final bool isUrbanGents = rawShopId == 'urban_gents_barber' || rawShopId == 'shop-1';

    final String? effectiveTz = validTz ?? (isMock && isUrbanGents ? 'Asia/Kolkata' : null);
    final bool effectiveTzConfirmed = effectiveTz != null && (rawTzConfirmed || (isMock && isUrbanGents));

    return ShopBooking(
      id: (map['id'] as String?) ?? '',
      token: (map['token'] as String?) ?? '#Q-01',
      shopId: rawShopId,
      shopName: resolvedShopName,
      shopAddress: map['shop_address'] as String?,
      idempotencyKey: map['idempotency_key'] as String?,
      customerName: (map['customer_name'] as String?) ?? 'Customer',
      customerPhone: (map['customer_phone'] as String?) ?? '',
      serviceName: (map['service_name'] as String?) ?? '',
      serviceDurationMinutes: (map['service_duration_minutes'] as num?)?.toInt() ?? 30,
      stylistName: (map['stylist_name'] as String?) ?? 'Assigned Stylist',
      scheduledTime: parseDateTime(map['scheduled_time']),
      bookingType: parseBookingType(map['booking_type'] as String?),
      bookingStatus: parseBookingStatus(map['booking_status'] as String?),
      queueStatus: parseQueueStatus(map['queue_status'] as String?),
      checkInTime: parseNullableDateTime(map['check_in_time']),
      serviceStartTime: parseNullableDateTime(map['service_start_time']),
      serviceEndTime: parseNullableDateTime(map['service_end_time']),
      items: resolvedItems,
      originalPricePaise: (map['original_price_paise'] as num?)?.toInt() ?? 0,
      discountPaise: (map['discount_paise'] as num?)?.toInt() ?? 0,
      discountFunding: parseDiscountFunding(map['discount_funding'] as String?),
      taxBasisPaise: (map['tax_basis_paise'] as num?)?.toInt() ?? 0,
      applicableTaxPaise: (map['applicable_tax_paise'] as num?)?.toInt() ?? 0,
      finalPricePaise: (map['final_price_paise'] as num?)?.toInt() ?? 0,
      paymentMethod: parsePaymentMethod(map['payment_method'] as String?),
      paymentStatus: parsePaymentStatus(map['payment_status'] as String?),
      collectedPaise: (map['collected_paise'] as num?)?.toInt() ?? 0,
      refundPaise: (map['refund_paise'] as num?)?.toInt() ?? 0,
      cancellationReason: map['cancellation_reason'] as String?,
      cancelledBy: parseCancelledBy(map['cancelled_by'] as String?),
      cancellationFeePaise: (map['cancellation_fee_paise'] as num?)?.toInt() ?? 0,
      cancellationFeeEligible: (map['cancellation_fee_eligible'] as bool?) ?? false,
      platformFeePaise: (map['platform_fee_paise'] as num?)?.toInt() ?? 0,
      timezone: effectiveTz,
      timezoneConfirmed: effectiveTzConfirmed,
      isMockData: isMock,
      approvedAt: parseNullableDateTime(map['approved_at']),
    );
  }
}
