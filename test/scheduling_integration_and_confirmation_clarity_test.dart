import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glamq/app/theme/app_theme.dart';
import 'package:glamq/core/errors/failure.dart';
import 'package:glamq/features/booking/data/repositories/mock_booking_repository.dart';
import 'package:glamq/features/booking/presentation/providers/booking_repository_provider.dart';
import 'package:glamq/features/customer/domain/models/customer_cart.dart';
import 'package:glamq/features/customer/presentation/providers/customer_cart_provider.dart';
import 'package:glamq/features/customer/presentation/screens/customer_bookings_screen.dart';
import 'package:glamq/features/customer/presentation/widgets/shop_services_modal.dart';
import 'package:glamq/features/shop_owner/domain/models/shop_booking.dart';
import 'package:glamq/features/shop_owner/presentation/providers/shop_owner_provider.dart';
import 'package:glamq/features/shop_owner/presentation/screens/shop_owner_slots_screen.dart';

void main() {
  group('Part B — Quick Update #4: Booking Confirmation Clarity', () {
    testWidgets('1. GlamBookingConfirmationDialog renders Confirmed state clearly', (tester) async {
      final confirmedBooking = ShopBooking(
        id: 'bk-test-01',
        token: 'Q-012',
        shopId: 'shop-1',
        shopName: 'Elite Salon',
        customerName: 'Test Customer',
        customerPhone: '+919999900001',
        serviceName: 'Hair Styling',
        serviceDurationMinutes: 45,
        stylistName: 'Rajan Sharma',
        scheduledTime: DateTime.now().add(const Duration(days: 1)),
        bookingStatus: BookingLifecycleStatus.confirmed,
        queueStatus: QueueLifecycleStatus.notCheckedIn,
        originalPricePaise: 45000,
        finalPricePaise: 45000,
        paymentMethod: PaymentCollectionMethod.directToShop,
        paymentStatus: PaymentSettlementStatus.pending,
        approvedAt: DateTime.now().subtract(const Duration(hours: 1)),
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: GlamBookingConfirmationDialog(
              booking: confirmedBooking,
              shopName: 'Elite Salon',
              onDismiss: () {},
              onGoToBookings: () {},
            ),
          ),
        ),
      );

      expect(find.text('Booking Confirmed!'), findsOneWidget);
      expect(find.text('Your multi-service appointment at Elite Salon has been confirmed.'), findsOneWidget);
      expect(find.text('Confirmed'), findsOneWidget);
      expect(find.textContaining('Confirmed Appointment • Arrive 10 mins before your slot'), findsOneWidget);
      expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);
    });

    testWidgets('2. GlamBookingConfirmationDialog renders Pending Approval state clearly with 15-minute expectation', (tester) async {
      final pendingBooking = ShopBooking(
        id: 'bk-test-02',
        token: 'Q-013',
        shopId: 'shop-1',
        shopName: 'Elite Salon',
        customerName: 'Test Customer',
        customerPhone: '+919999900001',
        serviceName: 'Hair Styling',
        serviceDurationMinutes: 45,
        stylistName: 'Rajan Sharma',
        scheduledTime: DateTime.now().add(const Duration(days: 1)),
        bookingStatus: BookingLifecycleStatus.pending,
        queueStatus: QueueLifecycleStatus.notCheckedIn,
        originalPricePaise: 45000,
        finalPricePaise: 45000,
        paymentMethod: PaymentCollectionMethod.glamQCollected,
        paymentStatus: PaymentSettlementStatus.pending,
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: GlamBookingConfirmationDialog(
              booking: pendingBooking,
              shopName: 'Elite Salon',
              onDismiss: () {},
              onGoToBookings: () {},
            ),
          ),
        ),
      );

      expect(find.text('Booking Requested'), findsOneWidget);
      expect(find.text('Your appointment request for Elite Salon has been submitted.'), findsOneWidget);
      expect(find.text('Pending Approval'), findsOneWidget);
      expect(find.textContaining('Awaiting Salon Approval • The salon will review and confirm your slot within 15 minutes.'), findsOneWidget);
      expect(find.byIcon(Icons.schedule_rounded), findsOneWidget);
    });

    test('3. CustomerCartNotifier distinguishes status between directToShop and glamQCollected', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final notifier = container.read(customerCartProvider.notifier);

      // Add item
      notifier.addService(
        shopId: 'shop-1',
        shopName: 'Elite Salon',
        item: const CustomerCartItem(
          serviceId: 'srv-1',
          serviceName: 'Hair Cut',
          pricePaise: 30000,
          durationMinutes: 30,
          category: 'Hair',
        ),
      );

      // 1. directToShop -> confirmed
      notifier.setPaymentMethod(PaymentCollectionMethod.directToShop);
      final bookingDirect = notifier.checkout(
        customerName: 'Customer A',
        customerPhone: '+919999911111',
        scheduledTime: DateTime.now().add(const Duration(days: 1)),
      );
      expect(bookingDirect, isNotNull);
      expect(bookingDirect!.bookingStatus, equals(BookingLifecycleStatus.confirmed));

      // Re-add item for glamQCollected
      notifier.addService(
        shopId: 'shop-1',
        shopName: 'Elite Salon',
        item: const CustomerCartItem(
          serviceId: 'srv-1',
          serviceName: 'Hair Cut',
          pricePaise: 30000,
          durationMinutes: 30,
          category: 'Hair',
        ),
      );
      notifier.setPaymentMethod(PaymentCollectionMethod.glamQCollected);
      final bookingPrepaid = notifier.checkout(
        customerName: 'Customer B',
        customerPhone: '+919999922222',
        scheduledTime: DateTime.now().add(const Duration(days: 1)),
      );
      expect(bookingPrepaid, isNotNull);
      expect(bookingPrepaid!.bookingStatus, equals(BookingLifecycleStatus.pending));
    });

    testWidgets('4. CustomerBookingsScreen displays consistent Pending Approval chip and arrival guidance', (tester) async {
      final pendingBooking = ShopBooking(
        id: 'bk-pending-01',
        token: 'Q-099',
        shopId: 'shop-1',
        shopName: 'Elite Salon',
        customerName: 'Customer Test',
        customerPhone: '+919999900001',
        serviceName: 'Beard Trim',
        serviceDurationMinutes: 20,
        stylistName: 'Stylist X',
        scheduledTime: DateTime.now().add(const Duration(days: 1)),
        bookingStatus: BookingLifecycleStatus.pending,
        queueStatus: QueueLifecycleStatus.notCheckedIn,
        originalPricePaise: 20000,
        finalPricePaise: 20000,
        paymentMethod: PaymentCollectionMethod.glamQCollected,
        paymentStatus: PaymentSettlementStatus.pending,
        items: const [
          BookingServiceItem(
            serviceId: 'srv-beard',
            serviceName: 'Beard Trim',
            pricePaise: 20000,
            durationMinutes: 20,
            category: 'Beard',
          ),
        ],
      );

      final container = ProviderContainer(
        overrides: [
          customerBookingsProvider.overrideWith(
            () => _FakeCustomerBookingsNotifier([pendingBooking]),
          ),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const CustomerBookingsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Check status chip and guidance
      expect(find.text('Pending Approval'), findsOneWidget);
      expect(find.textContaining('Appointment Requested • Awaiting salon confirmation'), findsOneWidget);
      expect(find.text('Live queue entry activates once approved by salon.'), findsOneWidget);
      expect(find.text('Cancel Booking'), findsOneWidget);
    });

    testWidgets('5. Cancellation dialog reflects ₹0 fee for pending unconfirmed booking', (tester) async {
      final pendingBooking = ShopBooking(
        id: 'bk-pending-02',
        token: 'Q-100',
        shopId: 'shop-1',
        shopName: 'Elite Salon',
        customerName: 'Customer Test',
        customerPhone: '+919999900001',
        serviceName: 'Beard Trim',
        serviceDurationMinutes: 20,
        stylistName: 'Stylist X',
        scheduledTime: DateTime.now().add(const Duration(days: 1)),
        bookingStatus: BookingLifecycleStatus.pending,
        queueStatus: QueueLifecycleStatus.notCheckedIn,
        originalPricePaise: 20000,
        finalPricePaise: 20000,
        paymentMethod: PaymentCollectionMethod.glamQCollected,
        paymentStatus: PaymentSettlementStatus.pending,
        items: const [
          BookingServiceItem(
            serviceId: 'srv-beard',
            serviceName: 'Beard Trim',
            pricePaise: 20000,
            durationMinutes: 20,
            category: 'Beard',
          ),
        ],
      );

      final container = ProviderContainer(
        overrides: [
          customerBookingsProvider.overrideWith(
            () => _FakeCustomerBookingsNotifier([pendingBooking]),
          ),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const CustomerBookingsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Cancel Booking'));
      await tester.pumpAndSettle();

      expect(find.text('Free Cancellation'), findsOneWidget);
      expect(find.textContaining('Your booking has not yet been confirmed by the shop. Cancellation is completely free (₹0 fee).'), findsOneWidget);
    });
  });

  group('Part A — Complete Scheduling Foundation & Edge Case Integration', () {
    test('6. Unconfirmed shop timezone blocks booking creation with actionable error', () async {
      final repo = MockBookingRepository();

      expect(
        () => repo.createBooking(
          shopId: 'shop-unconfirmed-tz',
          shopName: 'Unconfirmed Salon',
          customerName: 'Customer 1',
          customerPhone: '+919876543210',
          items: const [
            BookingServiceItem(
              serviceId: 'srv-1',
              serviceName: 'Haircut',
              pricePaise: 30000,
              durationMinutes: 30,
              category: 'Hair',
            ),
          ],
          scheduledTime: DateTime.now().add(const Duration(days: 1)),
          paymentMethod: PaymentCollectionMethod.directToShop,
        ),
        throwsA(
          predicate((e) =>
              e is ServerFailure &&
              e.message.contains('Shop timezone has not been confirmed by the owner')),
        ),
      );
    });

    test('7. Explicit resource slot collision throws clear conflict error', () async {
      final repo = MockBookingRepository();
      final appointmentTime = DateTime.now().add(const Duration(days: 2));

      // Booking 1: 10:00 to 10:30 on stylist res-1
      await repo.createBooking(
        shopId: 'shop-1',
        shopName: 'Test Salon',
        customerName: 'Customer 1',
        customerPhone: '+919876543210',
        items: const [
          BookingServiceItem(
            serviceId: 'srv-1',
            serviceName: 'Haircut',
            pricePaise: 30000,
            durationMinutes: 30,
            category: 'Hair',
            resourceId: 'res-1',
          ),
        ],
        scheduledTime: appointmentTime,
        paymentMethod: PaymentCollectionMethod.directToShop,
      );

      // Booking 2: Overlapping appointment (starts 15 mins in) on same resource res-1 -> MUST FAIL
      expect(
        () => repo.createBooking(
          shopId: 'shop-1',
          shopName: 'Test Salon',
          customerName: 'Customer 2',
          customerPhone: '+919876543211',
          items: const [
            BookingServiceItem(
              serviceId: 'srv-1',
              serviceName: 'Haircut',
              pricePaise: 30000,
              durationMinutes: 30,
              category: 'Hair',
              resourceId: 'res-1',
            ),
          ],
          scheduledTime: appointmentTime.add(const Duration(minutes: 15)),
          paymentMethod: PaymentCollectionMethod.directToShop,
        ),
        throwsA(
          predicate((e) =>
              e is ServerFailure &&
              e.message.contains('Selected slot conflicts with an existing booking on this resource')),
        ),
      );
    });

    test('8. Reschedule collision on competing slot throws clear conflict error', () async {
      final repo = MockBookingRepository();
      final timeSlot1 = DateTime.now().add(const Duration(days: 3));
      final timeSlot2 = timeSlot1.add(const Duration(minutes: 30));

      // Booking 1 at timeSlot1 on res-1
      final b1 = await repo.createBooking(
        shopId: 'shop-1',
        shopName: 'Test Salon',
        customerName: 'Customer 1',
        customerPhone: '+919876543210',
        items: const [
          BookingServiceItem(
            serviceId: 'srv-1',
            serviceName: 'Haircut',
            pricePaise: 30000,
            durationMinutes: 30,
            category: 'Hair',
            resourceId: 'res-1',
          ),
        ],
        scheduledTime: timeSlot1,
        paymentMethod: PaymentCollectionMethod.directToShop,
      );

      // Booking 2 at timeSlot2 on res-1
      await repo.createBooking(
        shopId: 'shop-1',
        shopName: 'Test Salon',
        customerName: 'Customer 2',
        customerPhone: '+919876543211',
        items: const [
          BookingServiceItem(
            serviceId: 'srv-1',
            serviceName: 'Haircut',
            pricePaise: 30000,
            durationMinutes: 30,
            category: 'Hair',
            resourceId: 'res-1',
          ),
        ],
        scheduledTime: timeSlot2,
        paymentMethod: PaymentCollectionMethod.directToShop,
      );

      // Try rescheduling Booking 1 into timeSlot2 (overlapping Booking 2) -> MUST FAIL
      expect(
        () => repo.rescheduleBooking(
          bookingId: b1.id,
          newScheduledTime: timeSlot2,
        ),
        throwsA(
          predicate((e) =>
              e is ServerFailure &&
              e.message.contains('Selected slot conflicts with an existing booking on this resource')),
        ),
      );
    });

    testWidgets('9. ShopOwnerSlotsScreen displays timezone confirmation banner and timezone state', (tester) async {
      final container = ProviderContainer(
        overrides: [
          shopOwnerProvider.overrideWith(() => _FakeShopOwnerNotifier(
                ShopOwnerState(
                  bookings: const [],
                  staffMembers: const [],
                  serviceConfigs: const [],
                  blockedSlots: const [],
                  platformFeePaise: 800,
                  activeShopId: 'shop-test-1',
                  activeShopName: 'Test Salon',
                  timezone: 'Asia/Kolkata',
                  timezoneConfirmed: false, // Unconfirmed
                ),
              )),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: ShopOwnerSlotsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Action Required: Confirm Salon Timezone'), findsOneWidget);
      expect(find.text('Confirm Timezone'), findsOneWidget);
      expect(find.text('Salon Timezone: Asia/Kolkata'), findsOneWidget);
      expect(find.text('Unconfirmed'), findsOneWidget);
    });

    testWidgets('10. ShopOwnerSlotsScreen allows blocking emergency custom slot', (tester) async {
      final container = ProviderContainer(
        overrides: [
          shopOwnerProvider.overrideWith(() => _FakeShopOwnerNotifier(
                ShopOwnerState(
                  bookings: const [],
                  staffMembers: const [],
                  serviceConfigs: const [],
                  blockedSlots: const [],
                  platformFeePaise: 800,
                  activeShopId: 'shop-test-1',
                  activeShopName: 'Test Salon',
                  timezone: 'Asia/Kolkata',
                  timezoneConfirmed: true, // Confirmed
                ),
              )),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: ShopOwnerSlotsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Action Required: Confirm Salon Timezone'), findsNothing);
      expect(find.text('Confirmed'), findsOneWidget);

      // Scroll and tap emergency slot button
      final btnFinder = find.byKey(const Key('btn_add_emergency_slot'));
      await tester.ensureVisible(btnFinder);
      await tester.pumpAndSettle();
      await tester.tap(btnFinder);
      await tester.pumpAndSettle();

      expect(find.text('Block Emergency Slot'), findsOneWidget);
      expect(find.text('Reason for Block'), findsOneWidget);

      await tester.tap(find.text('Block Slot'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Blocked emergency 30 min slot: Walk-in Surge.'), findsOneWidget);
    });
  });
}

class _FakeCustomerBookingsNotifier extends CustomerBookingsNotifier {
  final List<ShopBooking> _initialBookings;
  _FakeCustomerBookingsNotifier(this._initialBookings);

  @override
  Future<List<ShopBooking>> build() async => _initialBookings;
}

class _FakeShopOwnerNotifier extends ShopOwnerNotifier {
  final ShopOwnerState _initialState;
  _FakeShopOwnerNotifier(this._initialState);

  @override
  ShopOwnerState build() => _initialState;
}
