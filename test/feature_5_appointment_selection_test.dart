import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glamq/app/theme/app_theme.dart';
import 'package:glamq/core/errors/failure.dart';
import 'package:glamq/features/booking/data/repositories/mock_booking_repository.dart';
import 'package:glamq/features/booking/presentation/providers/booking_repository_provider.dart';
import 'package:glamq/features/customer/domain/models/customer_cart.dart';
import 'package:glamq/features/customer/presentation/providers/customer_cart_provider.dart';
import 'package:glamq/features/customer/presentation/widgets/shop_services_modal.dart';
import 'package:glamq/features/shop_owner/domain/models/shop_booking.dart';
import 'package:glamq/features/shop_owner/presentation/providers/shop_owner_provider.dart';
import 'package:glamq/features/shop_owner/presentation/screens/shop_owner_bookings_screen.dart';

class _CustomShopOwnerNotifier extends ShopOwnerNotifier {
  final List<ShopBooking> customBookings;
  _CustomShopOwnerNotifier(this.customBookings);

  @override
  ShopOwnerState build() {
    final base = super.build();
    return base.copyWith(bookings: customBookings);
  }
}

void main() {
  group('Feature 5: Customer Appointment Date & Time Selection', () {
    const sampleService1 = CustomerCartItem(
      serviceId: 'srv-1',
      serviceName: 'Haircut & Styling',
      pricePaise: 45000,
      durationMinutes: 30,
      category: 'Hair',
    );

    const sampleService2 = CustomerCartItem(
      serviceId: 'srv-2',
      serviceName: 'Beard Trim & Shape',
      pricePaise: 25000,
      durationMinutes: 20,
      category: 'Beard',
    );

    test('1. Selecting date and time updates CustomerCart state and formatting', () {
      final container = ProviderContainer(
        overrides: [
          bookingRepositoryProvider.overrideWithValue(MockBookingRepository([])),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(customerCartProvider.notifier);
      expect(container.read(customerCartProvider).scheduledTime, isNull);
      expect(container.read(customerCartProvider).scheduledDateTimeFormatted, isNull);

      final chosenTime = DateTime(2026, 11, 15, 14, 45);
      notifier.setScheduledTime(chosenTime);

      final state = container.read(customerCartProvider);
      expect(state.scheduledTime, equals(chosenTime));
      expect(state.scheduledDateTimeFormatted, equals('15/11/2026 • 2:45 PM'));

      // Clearing scheduled time resets it to null cleanly
      notifier.setScheduledTime(null);
      final resetState = container.read(customerCartProvider);
      expect(resetState.scheduledTime, isNull);
      expect(resetState.scheduledDateTimeFormatted, isNull);
    });

    test('2. Confirmation without a selected date/time is rejected', () async {
      final container = ProviderContainer(
        overrides: [
          bookingRepositoryProvider.overrideWithValue(MockBookingRepository([])),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(customerCartProvider.notifier);
      notifier.addService(
        shopId: 'shop-abc',
        shopName: 'Super Salon',
        shopAddress: '123 Market St',
        item: sampleService1,
      );

      // Attempting checkout without scheduled time throws a descriptive ServerFailure
      expect(
        () async => await notifier.checkoutAsync(
          customerName: 'Aarav Patel',
          customerPhone: '+91 98765 43210',
        ),
        throwsA(
          isA<ServerFailure>().having(
            (ServerFailure f) => f.message,
            'message',
            contains('Please select an appointment date and time before confirming your booking.'),
          ),
        ),
      );
    });

    test('3. Past appointment times are rejected with validation error', () async {
      final container = ProviderContainer(
        overrides: [
          bookingRepositoryProvider.overrideWithValue(MockBookingRepository([])),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(customerCartProvider.notifier);
      notifier.addService(
        shopId: 'shop-abc',
        shopName: 'Super Salon',
        shopAddress: '123 Market St',
        item: sampleService1,
      );

      // Set past time (1 hour ago)
      final pastTime = DateTime.now().subtract(const Duration(hours: 1));
      notifier.setScheduledTime(pastTime);

      expect(
        () async => await notifier.checkoutAsync(
          customerName: 'Aarav Patel',
          customerPhone: '+91 98765 43210',
        ),
        throwsA(
          isA<ServerFailure>().having(
            (ServerFailure f) => f.message,
            'message',
            contains('Selected appointment time is in the past. Please select an upcoming time.'),
          ),
        ),
      );
    });

    test('4. Selected appointment time survives booking creation and persistence flow', () async {
      final mockRepo = MockBookingRepository([]);
      final container = ProviderContainer(
        overrides: [
          bookingRepositoryProvider.overrideWithValue(mockRepo),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(customerCartProvider.notifier);
      notifier.addService(
        shopId: 'shop-abc',
        shopName: 'Super Salon',
        shopAddress: '123 Market St',
        item: sampleService1,
      );
      notifier.addService(
        shopId: 'shop-abc',
        shopName: 'Super Salon',
        shopAddress: '123 Market St',
        item: sampleService2,
      );

      final scheduledTarget = DateTime(2026, 12, 10, 11, 0);
      notifier.setScheduledTime(scheduledTarget);

      final booking = await notifier.checkoutAsync(
        customerName: 'Pooja Sharma',
        customerPhone: '+91 99887 76655',
      );

      expect(booking, isNotNull);
      expect(booking!.scheduledTime, equals(scheduledTarget));
      expect(booking.scheduledDateTimeFormatted, equals('10/12/2026 • 11:00 AM'));

      // Check persistence in repository
      final persisted = await mockRepo.getCustomerBookings(customerPhone: '+91 99887 76655');
      expect(persisted.length, equals(1));
      expect(persisted.first.scheduledTime, equals(scheduledTarget));
      expect(persisted.first.scheduledDateTimeFormatted, equals('10/12/2026 • 11:00 AM'));
    });

    test('5. Multi-service booking calculation and duration remain intact with scheduled time', () async {
      final mockRepo = MockBookingRepository([]);
      final container = ProviderContainer(
        overrides: [
          bookingRepositoryProvider.overrideWithValue(mockRepo),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(customerCartProvider.notifier);
      notifier.addService(
        shopId: 'shop-abc',
        shopName: 'Super Salon',
        shopAddress: '123 Market St',
        item: sampleService1, // 450, 30m
      );
      notifier.addService(
        shopId: 'shop-abc',
        shopName: 'Super Salon',
        shopAddress: '123 Market St',
        item: sampleService2, // 250, 20m
      );

      final scheduledTarget = DateTime(2026, 12, 25, 16, 30);
      notifier.setScheduledTime(scheduledTarget);

      final cartState = container.read(customerCartProvider);
      expect(cartState.itemCount, equals(2));
      expect(cartState.combinedDurationMinutes, equals(50));
      expect(cartState.grossServiceValuePaise, equals(70000));
      expect(cartState.totalPayableFormatted, equals('₹700'));

      final booking = await notifier.checkoutAsync(
        customerName: 'Pooja Sharma',
        customerPhone: '+91 99887 76655',
      );

      expect(booking!.totalDurationMinutes, equals(50));
      expect(booking.finalPriceFormatted, equals('₹700'));
      expect(booking.serviceName, contains('Haircut & Styling'));
      expect(booking.serviceName, contains('Beard Trim & Shape'));
      expect(booking.scheduledTime, equals(scheduledTarget));
    });

    testWidgets('6. Cart UI displays Appointment Date & Time card and blocks empty selection', (tester) async {
      final mockRepo = MockBookingRepository([]);
      final container = ProviderContainer(
        overrides: [
          bookingRepositoryProvider.overrideWithValue(mockRepo),
        ],
      );
      addTearDown(container.dispose);

      // Add a service so cart has items
      final notifier = container.read(customerCartProvider.notifier);
      notifier.addService(
        shopId: 'shop-abc',
        shopName: 'Super Salon',
        shopAddress: '123 Market St',
        item: sampleService1,
      );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const Scaffold(
              body: ShopServicesModal(
                shopId: 'shop-abc',
                shopName: 'Super Salon',
                shopAddress: '123 Market St',
                shopRating: '4.8',
                availableServices: [sampleService1],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Go to cart summary
      await tester.tap(find.text('View Cart & Book'));
      await tester.pumpAndSettle();

      // Verify Appointment Date & Time section is rendered
      expect(find.text('Appointment Date & Time'), findsOneWidget);
      expect(find.text('No appointment time selected'), findsOneWidget);
      expect(find.text('Please choose your preferred appointment date and time before confirming.'), findsOneWidget);
      expect(find.byKey(const ValueKey('btn_select_appointment_datetime')), findsOneWidget);

      // Confirm Booking without date/time displays warning SnackBar
      await tester.tap(find.text('Confirm Booking'));
      await tester.pumpAndSettle();

      expect(find.text('Please select an appointment date and time before confirming.'), findsOneWidget);
      expect(mockRepo.count, equals(0));

      // Set valid appointment time
      final targetDateTime = DateTime(2026, 11, 20, 15, 30);
      notifier.setScheduledTime(targetDateTime);
      await tester.pumpAndSettle();

      // Now it displays the selected date & time with Confirmed badge and Change button
      expect(find.byKey(const ValueKey('text_selected_appointment_datetime')), findsOneWidget);
      expect(find.text('20/11/2026 • 3:30 PM'), findsOneWidget);
      expect(find.byKey(const ValueKey('btn_change_appointment_datetime')), findsOneWidget);
      expect(find.byKey(const ValueKey('btn_pick_date')), findsOneWidget);
      expect(find.byKey(const ValueKey('btn_pick_time')), findsOneWidget);

      // Confirm Booking now succeeds and shows GlamBookingConfirmationDialog
      await tester.tap(find.text('Confirm Booking'));
      await tester.pumpAndSettle();

      expect(find.text('Booking Confirmed!'), findsOneWidget);
      expect(find.text('Scheduled: 20/11/2026 • 3:30 PM'), findsOneWidget);
      expect(mockRepo.count, equals(1));
      final created = await mockRepo.getCustomerBookings(customerPhone: '+91 98765 00001');
      expect(created.first.scheduledDateTimeFormatted, equals('20/11/2026 • 3:30 PM'));
    });

    testWidgets('7. Shop Owner view accurately displays the customer selected appointment date & time', (tester) async {
      final scheduledDate = DateTime(2026, 11, 25, 11, 30);
      final testBooking = ShopBooking(
        id: 'owner-test-bk-1',
        token: '#Q-101',
        shopId: 'shop-test-1',
        shopName: 'Super Salon',
        customerName: 'Rohit Verma',
        customerPhone: '+91 91234 56789',
        serviceName: 'Haircut & Styling',
        serviceDurationMinutes: 35,
        stylistName: 'Senior Stylist',
        scheduledTime: scheduledDate,
        bookingStatus: BookingLifecycleStatus.confirmed,
        queueStatus: QueueLifecycleStatus.waiting,
        originalPricePaise: 50000,
        finalPricePaise: 50000,
      );

      final container = ProviderContainer(
        overrides: [
          shopOwnerProvider.overrideWith(() => _CustomShopOwnerNotifier([testBooking])),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const Scaffold(
              body: ShopOwnerBookingsScreen(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // The shop owner view must display the exact formatted date & time: '25/11/2026 • 11:30 AM'
      expect(find.text('25/11/2026 • 11:30 AM'), findsWidgets);
      expect(find.text('Rohit Verma'), findsWidgets);
      expect(find.text('#Q-101'), findsWidgets);
      expect(find.byIcon(Icons.calendar_today_outlined), findsWidgets);
    });
  });
}
