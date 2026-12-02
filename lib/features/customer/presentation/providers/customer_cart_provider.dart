import 'dart:math' as math;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/errors/failure.dart';
import '../../../../core/services/supabase_service.dart';
import '../../../../core/utils/scheduling_timezone_utils.dart';
import '../../../booking/presentation/providers/booking_repository_provider.dart';
import '../../../shop_owner/domain/models/shop_booking.dart';
import '../../../shop_owner/domain/models/shop_schedule.dart';
import '../../../shop_owner/presentation/providers/shop_owner_provider.dart';
import '../../domain/models/customer_cart.dart';
import '../../domain/models/shop_storefront_details.dart';
import 'customer_shop_storefront_provider.dart';

/// Result status when attempting to add a service to the cart.
enum CartAddResult {
  success,
  duplicate,
  shopMismatch,
}

/// Riverpod Notifier for managing the customer's multi-service booking cart.
class CustomerCartNotifier extends Notifier<CustomerCart> {
  @override
  CustomerCart build() {
    return const CustomerCart();
  }

  /// Add a service to the customer's cart.
  ///
  /// Enforces single-shop constraint: Cart cannot contain services from multiple shops.
  /// Enforces duplicate prevention: The same service cannot be added multiple times.
  CartAddResult addService({
    required String shopId,
    required String shopName,
    String? shopAddress,
    required CustomerCartItem item,
  }) {
    // 1. Check shop mismatch
    if (state.isNotEmpty && state.shopName != null && state.shopName != shopName) {
      return CartAddResult.shopMismatch;
    }

    // 2. Check duplicate
    if (state.containsService(item.serviceId)) {
      return CartAddResult.duplicate;
    }

    // 3. Add service (resets previous checkout token for fresh payload)
    final updatedItems = [...state.items, item];
    state = state.copyWith(
      shopId: shopId,
      shopName: shopName,
      shopAddress: shopAddress ?? state.shopAddress,
      items: updatedItems,
      resetCheckoutToken: true,
    );
    return CartAddResult.success;
  }

  /// Remove a service from the cart.
  void removeService(String serviceId) {
    final updatedItems = state.items.where((i) => i.serviceId != serviceId).toList();
    if (updatedItems.isEmpty) {
      state = const CustomerCart();
    } else {
      state = state.copyWith(
        items: updatedItems,
        resetCheckoutToken: true,
      );
    }
  }

  /// Switch or clear cart to start with a new shop.
  void clearAndAddService({
    required String shopId,
    required String shopName,
    String? shopAddress,
    required CustomerCartItem item,
  }) {
    state = CustomerCart(
      shopId: shopId,
      shopName: shopName,
      shopAddress: shopAddress,
      items: [item],
    );
  }

  /// Update selected payment method (Direct-to-Shop counter or GlamQ Online).
  void setPaymentMethod(PaymentCollectionMethod method) {
    state = state.copyWith(paymentMethod: method);
  }

  /// Update preferred stylist.
  void setStylist(String? stylist) {
    state = state.copyWith(selectedStylist: stylist);
  }

  /// Update scheduled appointment time.
  void setScheduledTime(DateTime? time) {
    if (time == null) {
      state = state.copyWith(clearScheduledTime: true);
    } else {
      state = state.copyWith(scheduledTime: time);
    }
  }

  /// Clear the entire cart.
  void clearCart() {
    state = const CustomerCart();
  }

  /// Ensures a stable, cryptographically random idempotency token is attached to the current checkout.
  ///
  /// Retained across transient retries and cleared only after confirmed success or cart mutation.
  String ensureCheckoutToken() {
    if (state.checkoutToken != null && state.checkoutToken!.isNotEmpty) {
      return state.checkoutToken!;
    }

    // Standard RFC 4122 v4 UUID with shop prefix
    final rand = math.Random.secure();
    final values = List<int>.generate(16, (i) => rand.nextInt(256));
    values[6] = (values[6] & 0x0f) | 0x40; // version 4
    values[8] = (values[8] & 0x3f) | 0x80; // variant
    final hex = values.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    final token =
        'idemp_${state.shopId ?? "shop"}_${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';

    state = state.copyWith(checkoutToken: token);
    return token;
  }

  /// Asynchronously confirm, validate, and persist the customer cart using [BookingRepository].
  ///
  /// Guarantees:
  /// - Atomically persists booking and multi-service line items into Supabase.
  /// - Enforces server-authoritative calculations and single-shop constraint.
  /// - Requires a valid, non-past appointment time (no silent defaults).
  /// - Stable idempotency key prevents duplicate booking creation on repeated submissions or retries.
  /// - Updates live shop-owner operational state and customer bookings cache.
  /// - Preserves cart and stable key without clearing if database write fails.
  Future<ShopBooking?> checkoutAsync({
    required String customerName,
    required String customerPhone,
    String? idempotencyKey,
    DateTime? scheduledTime,
  }) async {
    if (state.isEmpty || state.shopName == null) return null;

    final bookingItems = state.items.map((item) {
      return item.toBookingServiceItem(stylist: state.selectedStylist);
    }).toList();

    final scheduled = scheduledTime ?? state.scheduledTime;
    if (scheduled == null) {
      throw const ServerFailure(
        message: 'Please select an appointment date and time before confirming your booking.',
      );
    }
    if (scheduled.isBefore(DateTime.now())) {
      throw const ServerFailure(
        message: 'Selected appointment time is in the past. Please select an upcoming time.',
      );
    }

    final client = ref.read(supabaseClientProvider);
    final isInitialized = ref.read(isSupabaseInitializedProvider);
    if (isInitialized && client != null && client.auth.currentUser == null) {
      throw const ServerFailure(
        message: 'Authentication required: Please sign in to confirm your booking.',
      );
    }

    final currentUser = (isInitialized && client != null) ? client.auth.currentUser : null;
    final effectiveName = currentUser?.userMetadata?['name']?.toString() ?? customerName;
    final effectivePhone = currentUser?.phone ??
        currentUser?.userMetadata?['phone']?.toString() ??
        customerPhone;

    final stableKey = idempotencyKey ?? ensureCheckoutToken();

    final repository = ref.read(bookingRepositoryProvider);
    final targetShopId = state.shopId ?? 'shop-1';

    // 1. Validate shop storefront, operating hours confirmation, and timezone confirmation
    ShopStorefrontDetails? storefront;
    try {
      storefront = await ref.read(customerShopStorefrontProvider(targetShopId).future);
    } catch (_) {
      // In case storefront provider cannot load details (e.g. offline fallback)
    }

    if (storefront != null) {
      if (!storefront.operatingHoursConfirmed) {
        throw const ServerFailure(
          message: 'This shop has not confirmed its operating schedule. Bookings are temporarily unavailable.',
        );
      }
      if (!storefront.timezoneConfirmed ||
          storefront.timezone == null ||
          !SchedulingTimezoneUtils.isValidIanaTimezone(storefront.timezone)) {
        throw const ServerFailure(
          message: 'This shop has not confirmed a valid timezone. Bookings are temporarily unavailable.',
        );
      }
      if (storefront.weeklySchedule.length != 7) {
        throw const ServerFailure(
          message: 'This shop has an incomplete operating schedule. Bookings are temporarily unavailable.',
        );
      }
      final daysPresent = storefront.weeklySchedule.map((h) => h.dayOfWeek).toSet();
      for (int day = 0; day <= 6; day++) {
        if (!daysPresent.contains(day)) {
          throw const ServerFailure(
            message: 'This shop has an incomplete operating schedule. Bookings are temporarily unavailable.',
          );
        }
      }
    }

    final shopTimezone = SchedulingTimezoneUtils.resolveShopTimezone(storefront?.timezone);

    // 2. Pre-validate schedule overrides (special hours and closures) & regular weekly schedule
    try {
      final overrides = await repository.getShopScheduleOverrides(shopId: targetShopId);
      final overrideForDate = overrides.where((o) =>
          o.overrideDate.year == scheduled.year &&
          o.overrideDate.month == scheduled.month &&
          o.overrideDate.day == scheduled.day).firstOrNull;

      if (storefront != null && storefront.weeklySchedule.isNotEmpty) {
        final dow = scheduled.weekday % 7; // Sunday = 0, Monday = 1, ..., Saturday = 6
        final standardHour = storefront.weeklySchedule.where((h) => h.dayOfWeek == dow).firstOrNull;

        if (overrideForDate == null && standardHour == null) {
          throw ServerFailure(
            message: 'Business operating schedule is incomplete for day $dow. Bookings are disabled until the full schedule is configured.',
          );
        }

        final validationErr = ShopScheduleOverride.validateBookingTime(
          scheduledTime: scheduled,
          durationMinutes: state.combinedDurationMinutes,
          override: overrideForDate,
          isStandardDayClosed: standardHour?.isClosed ?? false,
          standardOpeningTime: standardHour?.openingTime,
          standardClosingTime: standardHour?.closingTime,
        );
        if (validationErr != null) {
          throw ServerFailure(message: validationErr);
        }
      } else if (overrideForDate != null) {
        final validationErr = overrideForDate.validateAppointmentWindow(
          scheduledTime: scheduled,
          durationMinutes: state.combinedDurationMinutes,
        );
        if (validationErr != null) {
          throw ServerFailure(message: validationErr);
        }
      }
    } catch (e) {
      if (e is Failure) rethrow;
      // If fetching overrides fails for network or offline reasons, defer to repository.createBooking
    }

    // 3. Convert shop-local wall-clock time to unambiguous UTC instant exactly once
    final utcScheduled = SchedulingTimezoneUtils.toUtcInstant(scheduled, shopTimezone);

    final createdBooking = await repository.createBooking(
      shopId: targetShopId,
      shopName: state.shopName!,
      shopAddress: state.shopAddress,
      customerName: effectiveName,
      customerPhone: effectivePhone,
      items: bookingItems,
      scheduledTime: utcScheduled,
      paymentMethod: state.paymentMethod,
      stylistName: state.selectedStylist,
      idempotencyKey: stableKey,
    );

    // Synchronize live operational states
    ref.read(shopOwnerProvider.notifier).addCustomerBooking(createdBooking);
    ref.read(customerBookingsProvider.notifier).addBooking(createdBooking);

    // Clear cart only after successful persistence
    clearCart();

    return createdBooking;
  }

  /// Confirm and checkout the cart into a single logical [ShopBooking] (synchronous convenience path).
  ShopBooking? checkout({
    required String customerName,
    required String customerPhone,
    String? idempotencyKey,
    DateTime? scheduledTime,
  }) {
    if (state.isEmpty || state.shopName == null) return null;

    final scheduled = scheduledTime ?? state.scheduledTime;
    if (scheduled == null || scheduled.isBefore(DateTime.now())) {
      return null;
    }

    final now = DateTime.now();
    final bookingItems = state.items.map((item) {
      return item.toBookingServiceItem(stylist: state.selectedStylist);
    }).toList();

    final bookingId = 'bk-${now.millisecondsSinceEpoch}';
    final token = '#Q-${(now.minute % 30 + 10).toString().padLeft(2, '0')}';
    final utcScheduled = SchedulingTimezoneUtils.toUtcInstant(scheduled, 'Asia/Kolkata');

    final createdBooking = ShopBooking(
      id: bookingId,
      token: token,
      shopId: state.shopId ?? 'shop-1',
      shopName: state.shopName!,
      shopAddress: state.shopAddress,
      idempotencyKey: idempotencyKey,
      customerName: customerName,
      customerPhone: customerPhone,
      serviceName: bookingItems.map((i) => i.serviceName).join(' + '),
      serviceDurationMinutes: state.combinedDurationMinutes,
      stylistName: state.selectedStylist ?? 'Assigned Stylist',
      scheduledTime: utcScheduled,
      timezone: 'Asia/Kolkata',
      timezoneConfirmed: true,
      bookingStatus: BookingLifecycleStatus.pending,
      queueStatus: QueueLifecycleStatus.notCheckedIn,
      checkInTime: null,
      originalPricePaise: state.grossServiceValuePaise,
      discountPaise: state.discountPaise,
      discountFunding: state.discountSource,
      applicableTaxPaise: state.applicableTaxPaise,
      finalPricePaise: state.totalPayablePaise,
      paymentMethod: state.paymentMethod,
      paymentStatus: PaymentSettlementStatus.pending,
      items: bookingItems,
      cancellationFeePaise: 0,
      cancellationFeeEligible: false,
      cancelledBy: BookingCancellationParty.none,
    );

    // Register booking directly into the shop owner operational state
    ref.read(shopOwnerProvider.notifier).addCustomerBooking(createdBooking);
    ref.read(customerBookingsProvider.notifier).addBooking(createdBooking);

    // Clear cart after checkout
    clearCart();

    return createdBooking;
  }
}

/// Central Riverpod provider for the Customer Cart.
final customerCartProvider =
    NotifierProvider<CustomerCartNotifier, CustomerCart>(
  CustomerCartNotifier.new,
);
