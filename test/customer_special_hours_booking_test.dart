import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glamq/app/theme/app_theme.dart';
import 'package:glamq/core/errors/failure.dart';
import 'package:glamq/features/booking/data/repositories/mock_booking_repository.dart';
import 'package:glamq/features/booking/presentation/providers/booking_repository_provider.dart';
import 'package:glamq/features/customer/domain/models/customer_cart.dart';
import 'package:glamq/features/customer/presentation/providers/customer_cart_provider.dart';
import 'package:glamq/features/customer/presentation/widgets/glam_reschedule_dialog.dart';
import 'package:glamq/features/shop_owner/domain/models/shop_booking.dart';
import 'package:glamq/features/shop_owner/domain/models/shop_schedule.dart';

void main() {
  group('Customer Special-Hours Booking Enforcement Tests', () {
    const testShopId = 'shop_test_special_hours';
    const testShopName = 'GlamQ Test Salon';

    const testItem30m = BookingServiceItem(
      serviceId: 'srv-haircut',
      serviceName: 'Haircut',
      pricePaise: 40000,
      durationMinutes: 30,
      category: 'Hair',
    );

    const testItem45m = BookingServiceItem(
      serviceId: 'srv-color',
      serviceName: 'Hair Coloring',
      pricePaise: 120000,
      durationMinutes: 45,
      category: 'Color',
    );

    const testCartItem45m = CustomerCartItem(
      serviceId: 'srv-color',
      serviceName: 'Hair Coloring',
      pricePaise: 120000,
      durationMinutes: 45,
      category: 'Color',
    );

    final futureNormalDate = DateTime.now().add(const Duration(days: 3));
    final futureSpecialDate = DateTime.now().add(const Duration(days: 5));
    final futureClosedDate = DateTime.now().add(const Duration(days: 7));

    late MockBookingRepository mockRepo;
    late ProviderContainer container;

    setUp(() {
      mockRepo = MockBookingRepository();

      // Configure a special-hours override: 10:00 to 14:00 (short morning shift)
      mockRepo.setScheduleOverride(
        testShopId,
        ShopScheduleOverride(
          overrideDate: DateTime(futureSpecialDate.year, futureSpecialDate.month, futureSpecialDate.day),
          isClosed: false,
          openingTime: '10:00',
          closingTime: '14:00',
          reason: 'Staff Training Half-Day',
        ),
      );

      // Configure a full-day closure override
      mockRepo.setScheduleOverride(
        testShopId,
        ShopScheduleOverride(
          overrideDate: DateTime(futureClosedDate.year, futureClosedDate.month, futureClosedDate.day),
          isClosed: true,
          reason: 'National Holiday Closure',
        ),
      );

      container = ProviderContainer(
        overrides: [
          bookingRepositoryProvider.overrideWithValue(mockRepo),
        ],
      );
    });

    tearDown(() {
      container.dispose();
      mockRepo.clear();
    });

    // -------------------------------------------------------------------------
    // 1. Normal working dates
    // -------------------------------------------------------------------------
    test('1. Normal working dates: bookings succeed without override interference', () async {
      final normalTime = DateTime(
        futureNormalDate.year,
        futureNormalDate.month,
        futureNormalDate.day,
        15,
        30,
      );

      final booking = await mockRepo.createBooking(
        shopId: testShopId,
        shopName: testShopName,
        customerName: 'Aarav Mehta',
        customerPhone: '+91 98765 11111',
        items: [testItem30m],
        scheduledTime: normalTime,
        paymentMethod: PaymentCollectionMethod.directToShop,
        idempotencyKey: 'idem-normal-1',
      );

      expect(booking, isNotNull);
      expect(booking.scheduledTime, normalTime);
      expect(booking.shopId, testShopId);
      expect(booking.serviceDurationMinutes, 30);
    });

    // -------------------------------------------------------------------------
    // 2. Special-hours opening boundary
    // -------------------------------------------------------------------------
    test('2. Special-hours opening boundary: rejects time before opening, permits opening time', () async {
      // 09:30 is before special opening at 10:00
      final tooEarlyTime = DateTime(
        futureSpecialDate.year,
        futureSpecialDate.month,
        futureSpecialDate.day,
        9,
        30,
      );

      expect(
        () => mockRepo.createBooking(
          shopId: testShopId,
          shopName: testShopName,
          customerName: 'Priya Sharma',
          customerPhone: '+91 98765 22222',
          items: [testItem30m],
          scheduledTime: tooEarlyTime,
          paymentMethod: PaymentCollectionMethod.directToShop,
        ),
        throwsA(
          isA<ServerFailure>().having(
            (f) => f.message,
            'message',
            contains('opens at 10:00 on this date'),
          ),
        ),
      );

      // Exactly at opening time (10:00) with 30m duration (finishes at 10:30 <= 14:00)
      final validOpeningTime = DateTime(
        futureSpecialDate.year,
        futureSpecialDate.month,
        futureSpecialDate.day,
        10,
        0,
      );

      final validBooking = await mockRepo.createBooking(
        shopId: testShopId,
        shopName: testShopName,
        customerName: 'Priya Sharma',
        customerPhone: '+91 98765 22222',
        items: [testItem30m],
        scheduledTime: validOpeningTime,
        paymentMethod: PaymentCollectionMethod.directToShop,
      );

      expect(validBooking.scheduledTime, validOpeningTime);
    });

    // -------------------------------------------------------------------------
    // 3. Special-hours closing boundary & duration calculation
    // -------------------------------------------------------------------------
    test('3. Special-hours closing boundary: rejects when duration extends beyond closing time', () async {
      // 13:30 with 45m duration ends at 14:15, exceeding 14:00 closing time
      final lateTime45m = DateTime(
        futureSpecialDate.year,
        futureSpecialDate.month,
        futureSpecialDate.day,
        13,
        30,
      );

      expect(
        () => mockRepo.createBooking(
          shopId: testShopId,
          shopName: testShopName,
          customerName: 'Vikram Joshi',
          customerPhone: '+91 98765 33333',
          items: [testItem45m],
          scheduledTime: lateTime45m,
          paymentMethod: PaymentCollectionMethod.directToShop,
        ),
        throwsA(
          isA<ServerFailure>().having(
            (f) => f.message,
            'message',
            allOf(
              contains('extends past salon closing time (14:00)'),
              contains('45m'),
            ),
          ),
        ),
      );

      // 13:30 with 30m duration ends at 14:00 (exact boundary) -> succeeds
      final exactBoundaryBooking = await mockRepo.createBooking(
        shopId: testShopId,
        shopName: testShopName,
        customerName: 'Vikram Joshi',
        customerPhone: '+91 98765 33333',
        items: [testItem30m],
        scheduledTime: lateTime45m,
        paymentMethod: PaymentCollectionMethod.directToShop,
      );

      expect(exactBoundaryBooking.scheduledTime, lateTime45m);
      expect(exactBoundaryBooking.serviceDurationMinutes, 30);
    });

    // -------------------------------------------------------------------------
    // 4. Full-day closure
    // -------------------------------------------------------------------------
    test('4. Full-day closure: rejects bookings with descriptive closure reason', () async {
      final closedDateBookingTime = DateTime(
        futureClosedDate.year,
        futureClosedDate.month,
        futureClosedDate.day,
        11,
        0,
      );

      expect(
        () => mockRepo.createBooking(
          shopId: testShopId,
          shopName: testShopName,
          customerName: 'Rohan Gupta',
          customerPhone: '+91 98765 44444',
          items: [testItem30m],
          scheduledTime: closedDateBookingTime,
          paymentMethod: PaymentCollectionMethod.directToShop,
        ),
        throwsA(
          isA<ServerFailure>().having(
            (f) => f.message,
            'message',
            allOf(
              contains('closed on this date'),
              contains('National Holiday Closure'),
            ),
          ),
        ),
      );
    });

    // -------------------------------------------------------------------------
    // 5. Customer Cart checkoutAsync enforcement
    // -------------------------------------------------------------------------
    test('5. CustomerCartNotifier.checkoutAsync pre-validates against schedule overrides', () async {
      final cartNotifier = container.read(customerCartProvider.notifier);

      cartNotifier.addService(
        shopId: testShopId,
        shopName: testShopName,
        item: testCartItem45m,
      );

      // Attempt checkout on special date outside hours (13:30 for 45m => 14:15 > 14:00)
      final outsideHoursTime = DateTime(
        futureSpecialDate.year,
        futureSpecialDate.month,
        futureSpecialDate.day,
        13,
        30,
      );

      cartNotifier.setScheduledTime(outsideHoursTime);

      expect(
        () async => await cartNotifier.checkoutAsync(
          customerName: 'Ananya Roy',
          customerPhone: '+91 98765 55555',
        ),
        throwsA(
          isA<ServerFailure>().having(
            (f) => f.message,
            'message',
            contains('extends past salon closing time (14:00)'),
          ),
        ),
      );

      // Cart items remain preserved upon validation failure
      expect(container.read(customerCartProvider).items.length, 1);

      // Adjust to valid time (11:00 => finishes at 11:45 < 14:00)
      final validSpecialTime = DateTime(
        futureSpecialDate.year,
        futureSpecialDate.month,
        futureSpecialDate.day,
        11,
        0,
      );

      cartNotifier.setScheduledTime(validSpecialTime);

      final confirmedBooking = await cartNotifier.checkoutAsync(
        customerName: 'Ananya Roy',
        customerPhone: '+91 98765 55555',
      );

      expect(confirmedBooking, isNotNull);
      expect(confirmedBooking!.scheduledTime, validSpecialTime);
      expect(container.read(customerCartProvider).isEmpty, true);
    });

    // -------------------------------------------------------------------------
    // 6. Rescheduling enforcement
    // -------------------------------------------------------------------------
    test('6. Rescheduling respects special hours, closures, and boundary limits', () async {
      // Create initial valid booking on a normal day
      final initialNormalTime = DateTime(
        futureNormalDate.year,
        futureNormalDate.month,
        futureNormalDate.day,
        12,
        0,
      );

      final initialBooking = await mockRepo.createBooking(
        shopId: testShopId,
        shopName: testShopName,
        customerName: 'Deepak Patel',
        customerPhone: '+91 98765 66666',
        items: [testItem45m],
        scheduledTime: initialNormalTime,
        paymentMethod: PaymentCollectionMethod.directToShop,
      );

      expect(initialBooking.canReschedule, isTrue);

      // Attempt reschedule into closed date -> Rejected
      final closedDateReschedule = DateTime(
        futureClosedDate.year,
        futureClosedDate.month,
        futureClosedDate.day,
        12,
        0,
      );

      expect(
        () => mockRepo.rescheduleBooking(
          bookingId: initialBooking.id,
          newScheduledTime: closedDateReschedule,
        ),
        throwsA(
          isA<ServerFailure>().having(
            (f) => f.message,
            'message',
            contains('closed on this date'),
          ),
        ),
      );

      // Attempt reschedule into special-hours date before opening -> Rejected
      final beforeOpenReschedule = DateTime(
        futureSpecialDate.year,
        futureSpecialDate.month,
        futureSpecialDate.day,
        9,
        15,
      );

      expect(
        () => mockRepo.rescheduleBooking(
          bookingId: initialBooking.id,
          newScheduledTime: beforeOpenReschedule,
        ),
        throwsA(
          isA<ServerFailure>().having(
            (f) => f.message,
            'message',
            contains('opens at 10:00 on this date'),
          ),
        ),
      );

      // Attempt reschedule into special-hours date extending past closing -> Rejected (13:30 + 45m = 14:15 > 14:00)
      final pastCloseReschedule = DateTime(
        futureSpecialDate.year,
        futureSpecialDate.month,
        futureSpecialDate.day,
        13,
        30,
      );

      expect(
        () => mockRepo.rescheduleBooking(
          bookingId: initialBooking.id,
          newScheduledTime: pastCloseReschedule,
        ),
        throwsA(
          isA<ServerFailure>().having(
            (f) => f.message,
            'message',
            contains('extends past salon closing time (14:00)'),
          ),
        ),
      );

      // Reschedule into valid special hours interval (11:00 + 45m = 11:45 <= 14:00) -> Succeeds
      final validRescheduleTime = DateTime(
        futureSpecialDate.year,
        futureSpecialDate.month,
        futureSpecialDate.day,
        11,
        0,
      );

      final rescheduledBooking = await mockRepo.rescheduleBooking(
        bookingId: initialBooking.id,
        newScheduledTime: validRescheduleTime,
      );

      expect(rescheduledBooking.id, initialBooking.id);
      expect(rescheduledBooking.token, initialBooking.token);
      expect(rescheduledBooking.finalPricePaise, initialBooking.finalPricePaise);
      expect(rescheduledBooking.scheduledTime, validRescheduleTime);
    });

    // -------------------------------------------------------------------------
    // 7. Timezone correctness & date-only parsing
    // -------------------------------------------------------------------------
    test('7. Timezone date-only parsing avoids calendar shifts', () {
      final overrideDate = DateTime(2026, 11, 15);
      final override = ShopScheduleOverride(
        overrideDate: overrideDate,
        isClosed: false,
        openingTime: '10:00',
        closingTime: '16:00',
        reason: 'Festive Half Day',
      );

      expect(override.formattedDateStr, '2026-11-15');
      expect(override.displayHours, '10:00 – 16:00');

      // Parsing from ISO string avoids UTC offset date regression
      final parsed = ShopScheduleOverride.parseDateOnly('2026-11-15T00:00:00.000Z');
      expect(parsed.year, 2026);
      expect(parsed.month, 11);
      expect(parsed.day, 15);

      final parsedFromDateString = ShopScheduleOverride.parseDateOnly('2026-11-15');
      expect(parsedFromDateString.year, 2026);
      expect(parsedFromDateString.month, 11);
      expect(parsedFromDateString.day, 15);
    });

    // -------------------------------------------------------------------------
    // 8. Booking idempotency and concurrency preservation
    // -------------------------------------------------------------------------
    test('8. Idempotency is preserved with special-hours bookings', () async {
      const stableKey = 'idem-special-hours-888';
      final appointmentTime = DateTime(
        futureSpecialDate.year,
        futureSpecialDate.month,
        futureSpecialDate.day,
        10,
        30,
      );

      final firstCall = await mockRepo.createBooking(
        shopId: testShopId,
        shopName: testShopName,
        customerName: 'Sanjay Verma',
        customerPhone: '+91 98765 77777',
        items: [testItem30m],
        scheduledTime: appointmentTime,
        paymentMethod: PaymentCollectionMethod.directToShop,
        idempotencyKey: stableKey,
      );

      final secondCall = await mockRepo.createBooking(
        shopId: testShopId,
        shopName: testShopName,
        customerName: 'Sanjay Verma',
        customerPhone: '+91 98765 77777',
        items: [testItem30m],
        scheduledTime: appointmentTime,
        paymentMethod: PaymentCollectionMethod.directToShop,
        idempotencyKey: stableKey,
      );

      expect(firstCall.id, secondCall.id);
      expect(firstCall.token, secondCall.token);
      expect(mockRepo.count, 1);
    });

    // -------------------------------------------------------------------------
    // 9. UI Clarity: Reschedule dialog displays special hours and closed state
    // -------------------------------------------------------------------------
    testWidgets('9. GlamRescheduleDialog renders special hours chip and validates selection', (tester) async {
      final initialBooking = ShopBooking(
        id: 'bk-ui-1',
        token: '#Q-10',
        shopId: testShopId,
        shopName: testShopName,
        customerName: 'Kavita Singh',
        customerPhone: '+91 98765 88888',
        serviceName: 'Haircut',
        serviceDurationMinutes: 30,
        stylistName: 'Stylist A',
        scheduledTime: DateTime.now().add(const Duration(days: 2)),
        bookingStatus: BookingLifecycleStatus.confirmed,
        queueStatus: QueueLifecycleStatus.notCheckedIn,
        originalPricePaise: 40000,
        finalPricePaise: 40000,
        paymentMethod: PaymentCollectionMethod.directToShop,
        paymentStatus: PaymentSettlementStatus.pending,
        items: const [testItem30m],
      );

      // Set initial proposed time to special hours date
      final proposedSpecialTime = DateTime(
        futureSpecialDate.year,
        futureSpecialDate.month,
        futureSpecialDate.day,
        11,
        0,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            bookingRepositoryProvider.overrideWithValue(mockRepo),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: Scaffold(
              body: GlamRescheduleDialog(
                booking: initialBooking,
                shopName: testShopName,
                initialProposedDateTime: proposedSpecialTime,
              ),
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Verify the dialog displays Proposed New Appointment and Special Hours chip
      expect(find.byKey(const Key('dialog_reschedule')), findsOneWidget);
      expect(find.text('Proposed New Appointment'), findsOneWidget);
      expect(find.text('Special Hours'), findsOneWidget);

      // Confirm button is present and enabled
      expect(find.byKey(const Key('btn_confirm_reschedule')), findsOneWidget);
    });
  });
}
