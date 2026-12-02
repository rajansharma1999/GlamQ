// ==============================================================================
// TEST SUITE: Cancellation Policy and Booking Approval Lifecycle
// LAYER: Dart Domain, Presentation Provider, and Mock Repository Unit Tests
//
// NOTE:
// These tests execute strictly against Dart unit and mock repository layers.
// They validate domain model invariants (ShopBooking), mock repository lifecycle
// transitions, and in-memory provider state.
// They DO NOT execute or claim coverage for database-level SQL RPC row locks,
// database authorization (auth.uid()), or Postgres trigger/constraint execution,
// which require a live Supabase environment and dedicated integration test harness.
// ==============================================================================

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glamq/core/errors/failure.dart';
import 'package:glamq/features/booking/data/repositories/mock_booking_repository.dart';
import 'package:glamq/features/booking/domain/repositories/booking_repository.dart';
import 'package:glamq/features/customer/domain/models/customer_cart.dart';
import 'package:glamq/features/shop_owner/domain/models/shop_booking.dart';
import 'package:glamq/features/shop_owner/presentation/providers/shop_owner_provider.dart';

void main() {
  group('GlamQ — Cancellation Policy and Booking Approval Lifecycle Tests (Unit & Mock)', () {
    late MockBookingRepository repo;

    setUp(() {
      repo = MockBookingRepository();
    });

    // 1. Pay Online booking creation starts in pending approval
    test('1. Pay Online (glamQCollected) booking creation starts in pending approval', () async {
      final booking = await repo.createBooking(
        shopId: 'shop-1',
        shopName: 'Urban Gents Barber',
        customerName: 'Priya',
        customerPhone: '+91 98765 00001',
        items: const [
          BookingServiceItem(serviceId: 's1', serviceName: 'Haircut', pricePaise: 35000, durationMinutes: 30),
        ],
        scheduledTime: DateTime.now().add(const Duration(hours: 3)),
        paymentMethod: PaymentCollectionMethod.glamQCollected,
      );

      expect(booking.bookingStatus, equals(BookingLifecycleStatus.pending));
      expect(booking.queueStatus, equals(QueueLifecycleStatus.notCheckedIn));
      expect(booking.approvedAt, isNull);
      expect(booking.canAccept, isTrue);
    });

    // 2. Pay at Counter booking creation also starts in pending approval
    test('2. Pay at Counter (directToShop) booking creation starts in pending approval', () async {
      final booking = await repo.createBooking(
        shopId: 'shop-1',
        shopName: 'Urban Gents Barber',
        customerName: 'Rahul',
        customerPhone: '+91 98765 00002',
        items: const [
          BookingServiceItem(serviceId: 's1', serviceName: 'Haircut', pricePaise: 35000, durationMinutes: 30),
        ],
        scheduledTime: DateTime.now().add(const Duration(hours: 3)),
        paymentMethod: PaymentCollectionMethod.directToShop,
      );

      expect(booking.bookingStatus, equals(BookingLifecycleStatus.pending));
      expect(booking.queueStatus, equals(QueueLifecycleStatus.notCheckedIn));
      expect(booking.approvedAt, isNull);
      expect(booking.canAccept, isTrue);
    });

    // 3. Pending booking cancellation is Free even inside one hour (approvedAt == null)
    test('3. Pending booking cancellation inside one hour remains free (approvedAt is null)', () async {
      final booking = await repo.createBooking(
        shopId: 'shop-1',
        shopName: 'Urban Gents Barber',
        customerName: 'Aman',
        customerPhone: '+91 98765 00003',
        items: const [
          BookingServiceItem(serviceId: 's1', serviceName: 'Shave', pricePaise: 20000, durationMinutes: 20),
        ],
        scheduledTime: DateTime.now().add(const Duration(minutes: 30)),
        paymentMethod: PaymentCollectionMethod.directToShop,
      );

      expect(booking.bookingStatus, equals(BookingLifecycleStatus.pending));
      expect(booking.approvedAt, isNull);
      expect(booking.isCustomerLateCancellationEligible, isFalse);

      final cancelled = await repo.cancelBooking(
        bookingId: booking.id,
        cancelledBy: BookingCancellationParty.customer,
      );

      expect(cancelled.bookingStatus, equals(BookingLifecycleStatus.cancelled));
      expect(cancelled.cancellationFeeEligible, isFalse);
      expect(cancelled.cancellationFeePaise, equals(0));
    });

    // 4. Confirmed legacy booking with approvedAt == null is not late-cancellation eligible
    test('4. Confirmed legacy booking with approvedAt == null is not late-cancellation eligible', () async {
      final legacyBooking = ShopBooking(
        id: 'legacy-conf-1',
        token: '#Q-LEGACY',
        shopId: 'shop-1',
        shopName: 'Urban Gents Barber',
        customerName: 'Legacy Customer',
        customerPhone: '+91 98765 00099',
        serviceName: 'Haircut',
        serviceDurationMinutes: 30,
        stylistName: 'Amit',
        scheduledTime: DateTime.now().add(const Duration(minutes: 30)), // inside 1 hour window
        bookingStatus: BookingLifecycleStatus.confirmed, // confirmed status without explicit approval
        queueStatus: QueueLifecycleStatus.notCheckedIn,
        originalPricePaise: 35000,
        finalPricePaise: 35000,
        approvedAt: null, // Legacy: no explicit approval event recorded
        isMockData: true,
      );

      // Model invariant: missing approvedAt strictly precludes late fee eligibility
      expect(legacyBooking.approvedAt, isNull);
      expect(legacyBooking.isCustomerLateCancellationEligible, isFalse);

      final testRepo = MockBookingRepository([legacyBooking]);
      final cancelled = await testRepo.cancelBooking(
        bookingId: legacyBooking.id,
        cancelledBy: BookingCancellationParty.customer,
      );

      expect(cancelled.bookingStatus, equals(BookingLifecycleStatus.cancelled));
      expect(cancelled.cancellationFeeEligible, isFalse);
      expect(cancelled.cancellationFeePaise, equals(0));
    });

    // 5. Confirmed booking with approvedAt != null inside one hour is eligible
    test('5. Confirmed booking with approvedAt != null inside one hour is eligible', () async {
      final approvedBooking = ShopBooking(
        id: 'explicitly-approved-1',
        token: '#Q-APP',
        shopId: 'shop-1',
        shopName: 'Urban Gents Barber',
        customerName: 'Approved Customer',
        customerPhone: '+91 98765 00098',
        serviceName: 'Haircut',
        serviceDurationMinutes: 30,
        stylistName: 'Amit',
        scheduledTime: DateTime.now().add(const Duration(minutes: 30)),
        bookingStatus: BookingLifecycleStatus.confirmed,
        queueStatus: QueueLifecycleStatus.notCheckedIn,
        originalPricePaise: 35000,
        finalPricePaise: 35000,
        approvedAt: DateTime.now().subtract(const Duration(hours: 1)), // Explicit approval event exists
        isMockData: true,
      );

      expect(approvedBooking.approvedAt, isNotNull);
      expect(approvedBooking.isCustomerLateCancellationEligible, isTrue);

      final testRepo = MockBookingRepository([approvedBooking]);
      final cancelled = await testRepo.cancelBooking(
        bookingId: approvedBooking.id,
        cancelledBy: BookingCancellationParty.customer,
      );

      expect(cancelled.bookingStatus, equals(BookingLifecycleStatus.cancelled));
      expect(cancelled.cancellationFeeEligible, isTrue);
      // Fee recording is deferred (0 paise)
      expect(cancelled.cancellationFeePaise, equals(0));
    });

    // 6. Approved booking cancellation is Free when more than 1 hour remains
    test('6. Approved booking cancellation is free when more than 1 hour remains', () async {
      final booking = await repo.createBooking(
        shopId: 'shop-1',
        shopName: 'Urban Gents Barber',
        customerName: 'Vikram',
        customerPhone: '+91 98765 00004',
        items: const [
          BookingServiceItem(serviceId: 's1', serviceName: 'Haircut', pricePaise: 35000, durationMinutes: 30),
        ],
        scheduledTime: DateTime.now().add(const Duration(hours: 2)),
        paymentMethod: PaymentCollectionMethod.glamQCollected,
      );

      // Shop owner explicitly approves booking
      final approvedBooking = await repo.acceptBooking(booking.id);
      expect(approvedBooking.approvedAt, isNotNull);

      final approved = (await repo.getCustomerBookings(customerPhone: '+91 98765 00004'))
          .firstWhere((b) => b.id == booking.id);
      expect(approved.bookingStatus, equals(BookingLifecycleStatus.confirmed));
      expect(approved.isCustomerLateCancellationEligible, isFalse);

      final cancelled = await repo.cancelBooking(
        bookingId: booking.id,
        cancelledBy: BookingCancellationParty.customer,
      );

      expect(cancelled.bookingStatus, equals(BookingLifecycleStatus.cancelled));
      expect(cancelled.cancellationFeeEligible, isFalse);
      expect(cancelled.cancellationFeePaise, equals(0));
    });

    // 7. Approved booking cancellation is eligible at exactly one hour
    test('7. Approved booking cancellation is eligible at exactly one hour', () async {
      final scheduled = DateTime.now().add(const Duration(hours: 1));
      final booking = await repo.createBooking(
        shopId: 'shop-1',
        shopName: 'Urban Gents Barber',
        customerName: 'Kunal',
        customerPhone: '+91 98765 00005',
        items: const [
          BookingServiceItem(serviceId: 's1', serviceName: 'Trim', pricePaise: 25000, durationMinutes: 20),
        ],
        scheduledTime: scheduled,
        paymentMethod: PaymentCollectionMethod.directToShop,
      );

      await repo.acceptBooking(booking.id);

      final cancelled = await repo.cancelBooking(
        bookingId: booking.id,
        cancelledBy: BookingCancellationParty.customer,
      );

      expect(cancelled.bookingStatus, equals(BookingLifecycleStatus.cancelled));
      expect(cancelled.cancellationFeeEligible, isTrue);
      expect(cancelled.cancellationFeePaise, equals(0));
    });

    // 8. Late approval inside one hour receives no extra grace period
    test('8. Late approval inside one hour receives no extra grace period', () async {
      final scheduled = DateTime.now().add(const Duration(minutes: 35));
      final booking = await repo.createBooking(
        shopId: 'shop-1',
        shopName: 'Urban Gents Barber',
        customerName: 'Dev',
        customerPhone: '+91 98765 00007',
        items: const [
          BookingServiceItem(serviceId: 's1', serviceName: 'Facial', pricePaise: 60000, durationMinutes: 30),
        ],
        scheduledTime: scheduled,
        paymentMethod: PaymentCollectionMethod.directToShop,
      );

      // Shop approves inside the 1-hour window
      await repo.acceptBooking(booking.id);

      // Customer cancels immediately: policy applies immediately with no grace period
      final cancelled = await repo.cancelBooking(
        bookingId: booking.id,
        cancelledBy: BookingCancellationParty.customer,
      );

      expect(cancelled.cancellationFeeEligible, isTrue);
      expect(cancelled.cancellationFeePaise, equals(0));
    });

    // 9. Customer cancellation is blocked at or after scheduled start
    test('9. Customer cancellation is blocked at or after scheduled start', () async {
      final pastBooking = ShopBooking(
        id: 'bk-past-start',
        token: '#Q-99',
        shopId: 'shop-1',
        shopName: 'Urban Gents Barber',
        customerName: 'Late Arrival',
        customerPhone: '+91 98765 00008',
        serviceName: 'Haircut',
        serviceDurationMinutes: 30,
        stylistName: 'Amit',
        scheduledTime: DateTime.now().subtract(const Duration(minutes: 5)),
        bookingStatus: BookingLifecycleStatus.confirmed,
        queueStatus: QueueLifecycleStatus.notCheckedIn,
        originalPricePaise: 35000,
        finalPricePaise: 35000,
        approvedAt: DateTime.now().subtract(const Duration(hours: 2)),
        isMockData: true,
      );

      expect(pastBooking.canCustomerCancel, isFalse);
      expect(pastBooking.isPastStart, isTrue);

      final testRepo = MockBookingRepository([pastBooking]);

      expect(
        () => testRepo.cancelBooking(
          bookingId: pastBooking.id,
          cancelledBy: BookingCancellationParty.customer,
        ),
        throwsA(isA<ServerFailure>().having(
          (e) => e.message,
          'message',
          contains('Appointment start time has passed. Customer cancellation is closed.'),
        )),
      );
    });

    // 10. Shop cancellation is strictly Free
    test('10. Shop cancellation is always strictly Free', () async {
      final scheduled = DateTime.now().add(const Duration(minutes: 15));
      final booking = await repo.createBooking(
        shopId: 'shop-1',
        shopName: 'Urban Gents Barber',
        customerName: 'Anita',
        customerPhone: '+91 98765 00009',
        items: const [
          BookingServiceItem(serviceId: 's1', serviceName: 'Cut', pricePaise: 30000, durationMinutes: 30),
        ],
        scheduledTime: scheduled,
        paymentMethod: PaymentCollectionMethod.directToShop,
      );

      await repo.acceptBooking(booking.id);

      final cancelled = await repo.cancelBooking(
        bookingId: booking.id,
        cancelledBy: BookingCancellationParty.shopOwner,
        reason: 'Stylist emergency',
      );

      expect(cancelled.bookingStatus, equals(BookingLifecycleStatus.cancelled));
      expect(cancelled.cancelledBy, equals(BookingCancellationParty.shopOwner));
      expect(cancelled.cancellationFeeEligible, isFalse);
      expect(cancelled.cancellationFeePaise, equals(0));
    });

    // 11. Repeated approval does not overwrite original timestamp
    test('11. Repeated approval does not overwrite original timestamp', () async {
      final booking = await repo.createBooking(
        shopId: 'shop-1',
        shopName: 'Urban Gents Barber',
        customerName: 'Tanvi',
        customerPhone: '+91 98765 00010',
        items: const [
          BookingServiceItem(serviceId: 's1', serviceName: 'Cut', pricePaise: 30000, durationMinutes: 30),
        ],
        scheduledTime: DateTime.now().add(const Duration(hours: 2)),
        paymentMethod: PaymentCollectionMethod.directToShop,
      );

      final firstApproval = await repo.acceptBooking(booking.id);
      expect(firstApproval.bookingStatus, equals(BookingLifecycleStatus.confirmed));
      final originalTimestamp = firstApproval.approvedAt;
      expect(originalTimestamp, isNotNull);

      // Attempt repeated approval
      final secondApproval = await repo.acceptBooking(booking.id);
      expect(secondApproval.bookingStatus, equals(BookingLifecycleStatus.confirmed));
      expect(secondApproval.approvedAt, equals(originalTimestamp));
    });

    // 12. Repeated cancellation requests remain idempotent
    test('12. Repeated cancellation requests remain idempotent', () async {
      final booking = await repo.createBooking(
        shopId: 'shop-1',
        shopName: 'Urban Gents Barber',
        customerName: 'Sam',
        customerPhone: '+91 98765 00011',
        items: const [
          BookingServiceItem(serviceId: 's1', serviceName: 'Cut', pricePaise: 30000, durationMinutes: 30),
        ],
        scheduledTime: DateTime.now().add(const Duration(minutes: 20)),
        paymentMethod: PaymentCollectionMethod.directToShop,
      );
      await repo.acceptBooking(booking.id);

      final first = await repo.cancelBooking(
        bookingId: booking.id,
        cancelledBy: BookingCancellationParty.customer,
      );
      final second = await repo.cancelBooking(
        bookingId: booking.id,
        cancelledBy: BookingCancellationParty.customer,
      );

      expect(first.cancellationFeeEligible, equals(second.cancellationFeeEligible));
      expect(first.cancellationFeePaise, equals(second.cancellationFeePaise));
      expect(second.bookingStatus, equals(BookingLifecycleStatus.cancelled));
    });

    // 13. Confirmed mock seed bookings have valid approval timestamps
    test('13. Confirmed mock seed bookings have valid approval timestamps and pending have null', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final state = container.read(shopOwnerProvider);
      final now = DateTime.now();

      // Confirmed upcoming and in-service bookings must have approvedAt < now
      final confirmedBookings = state.bookings.where(
        (b) => b.bookingStatus == BookingLifecycleStatus.confirmed,
      ).toList();

      expect(confirmedBookings, isNotEmpty);
      for (final booking in confirmedBookings) {
        expect(
          booking.approvedAt,
          isNotNull,
          reason: 'Confirmed mock booking ${booking.id} must have a valid approval timestamp',
        );
        expect(
          booking.approvedAt!.isBefore(now),
          isTrue,
          reason: 'Confirmed mock booking ${booking.id} approval timestamp must be in the past',
        );
      }

      // Pending bookings must not have approvedAt
      final pendingBookings = state.bookings.where(
        (b) => b.bookingStatus == BookingLifecycleStatus.pending,
      ).toList();

      expect(pendingBookings, isNotEmpty);
      for (final booking in pendingBookings) {
        expect(
          booking.approvedAt,
          isNull,
          reason: 'Pending mock booking ${booking.id} must not have an approval timestamp',
        );
      }
    });
  });
}
