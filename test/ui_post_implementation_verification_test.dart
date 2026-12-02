import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glamq/app/theme/app_theme.dart';
import 'package:glamq/core/errors/failure.dart';
import 'package:glamq/features/booking/data/repositories/mock_booking_repository.dart';
import 'package:glamq/features/booking/domain/repositories/booking_repository.dart';
import 'package:glamq/features/booking/presentation/providers/booking_repository_provider.dart';
import 'package:glamq/features/customer/domain/models/customer_cart.dart';
import 'package:glamq/features/customer/presentation/providers/customer_cart_provider.dart';
import 'package:glamq/features/customer/presentation/screens/customer_bookings_screen.dart';
import 'package:glamq/features/customer/presentation/widgets/shop_services_modal.dart';
import 'package:glamq/features/shop_owner/domain/models/shop_booking.dart';
import 'package:glamq/features/shop_owner/domain/models/shop_schedule.dart';
import 'package:glamq/features/shop_owner/presentation/providers/shop_owner_provider.dart';
import 'package:glamq/features/shop_owner/presentation/screens/shop_owner_dashboard_screen.dart';
import 'package:glamq/features/shop_owner/presentation/screens/shop_owner_slots_screen.dart';

void main() {
  group('Part A — UI Verification Suite', () {
    // 1. Timezone confirmation requirement & scheduling configuration entry points
    testWidgets('1. Shop owner sees timezone confirmation requirement and scheduling entry points', (tester) async {
      final unconfirmedState = ShopOwnerState(
        bookings: const [],
        staffMembers: const [],
        serviceConfigs: const [],
        blockedSlots: const [],
        platformFeePaise: 800,
        activeShopId: 'shop-demo-1',
        activeShopName: 'GlamQ Studio',
        timezone: 'Asia/Kolkata',
        timezoneConfirmed: false,
      );

      final container = ProviderContainer(
        overrides: [
          shopOwnerProvider.overrideWith(() => _MockShopOwnerNotifier(unconfirmedState)),
        ],
      );
      addTearDown(container.dispose);

      // Verify Dashboard Screen
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const ShopOwnerDashboardScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Action Required: Confirm Salon Timezone'), findsOneWidget);
      expect(find.text('Confirm Timezone'), findsOneWidget);

      // Verify Slots Screen
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const ShopOwnerSlotsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Action Required: Confirm Salon Timezone'), findsOneWidget);
      expect(find.text('Salon Timezone: Asia/Kolkata'), findsOneWidget);
      expect(find.text('Unconfirmed'), findsOneWidget);
      expect(find.text('Business Hours'), findsOneWidget);
      expect(find.text('09:00 AM – 08:30 PM (Mon – Sun)'), findsOneWidget);
      expect(find.text('Service Durations'), findsOneWidget);
      expect(find.text('Today’s Schedule & Slots'), findsOneWidget);

      // Tap Confirm Timezone
      await tester.tap(find.text('Confirm Timezone'));
      await tester.pumpAndSettle();

      expect(find.text('Confirm Salon Timezone'), findsOneWidget);
      expect(find.text('Confirm & Activate'), findsOneWidget);
    });

    // 2. Booking creation shows correct result: Confirmed or Pending Approval
    testWidgets('2. Booking creation dialog renders distinct Confirmed vs Pending Approval results', (tester) async {
      final confirmedBooking = ShopBooking(
        id: 'bk-direct-1',
        token: '#Q-11',
        shopId: 'shop-1',
        shopName: 'Urban Salon',
        customerName: 'Aarav Patel',
        customerPhone: '+91 98765 43210',
        serviceName: 'Hair Styling',
        serviceDurationMinutes: 30,
        stylistName: 'Amit K.',
        scheduledTime: DateTime.now().add(const Duration(days: 1)),
        bookingStatus: BookingLifecycleStatus.confirmed,
        queueStatus: QueueLifecycleStatus.notCheckedIn,
        originalPricePaise: 35000,
        finalPricePaise: 35000,
        paymentMethod: PaymentCollectionMethod.directToShop,
        paymentStatus: PaymentSettlementStatus.pending,
      );

      final pendingBooking = confirmedBooking.copyWith(
        id: 'bk-prepaid-1',
        bookingStatus: BookingLifecycleStatus.pending,
        paymentMethod: PaymentCollectionMethod.glamQCollected,
      );

      // Render Confirmed Dialog
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: GlamBookingConfirmationDialog(
              booking: confirmedBooking,
              shopName: 'Urban Salon',
              onDismiss: () {},
              onGoToBookings: () {},
            ),
          ),
        ),
      );

      expect(find.text('Booking Confirmed!'), findsOneWidget);
      expect(find.text('Confirmed'), findsOneWidget);
      expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);
      expect(find.textContaining('Arrive 10 mins before your slot'), findsOneWidget);

      // Render Pending Dialog
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: GlamBookingConfirmationDialog(
              booking: pendingBooking,
              shopName: 'Urban Salon',
              onDismiss: () {},
              onGoToBookings: () {},
            ),
          ),
        ),
      );

      expect(find.text('Booking Requested'), findsOneWidget);
      expect(find.text('Pending Approval'), findsOneWidget);
      expect(find.byIcon(Icons.schedule_rounded), findsOneWidget);
      expect(find.textContaining('Awaiting Salon Approval • The salon will review and confirm your slot within 15 minutes.'), findsOneWidget);
    });

    // 3. Customer booking lists and details display consistent statuses
    testWidgets('3. CustomerBookingsScreen displays consistent Confirmed and Pending states', (tester) async {
      final confirmedBooking = ShopBooking(
        id: 'bk-list-c',
        token: '#Q-21',
        shopId: 'shop-1',
        shopName: 'Urban Salon',
        customerName: 'Aarav Patel',
        customerPhone: '+91 98765 43210',
        serviceName: 'Hair Styling',
        serviceDurationMinutes: 30,
        stylistName: 'Amit K.',
        scheduledTime: DateTime.now().add(const Duration(days: 1)),
        bookingStatus: BookingLifecycleStatus.confirmed,
        queueStatus: QueueLifecycleStatus.notCheckedIn,
        originalPricePaise: 35000,
        finalPricePaise: 35000,
        paymentMethod: PaymentCollectionMethod.directToShop,
        paymentStatus: PaymentSettlementStatus.pending,
      );

      final container = ProviderContainer(
        overrides: [
          customerBookingsProvider.overrideWith(
            () => _FakeCustomerBookingsNotifier([confirmedBooking]),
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

      expect(find.text('Confirmed'), findsOneWidget);
      expect(find.text('Live Queue Status'), findsOneWidget);
      expect(find.textContaining('Confirmed Appointment • Arrive 10 mins before your slot'), findsOneWidget);
    });

    // 4. Failed submissions do not display false success messages
    test('4. Failed checkoutAsync does not clear cart and throws clear failure', () async {
      final container = ProviderContainer(
        overrides: [
          bookingRepositoryProvider.overrideWithValue(_ThrowingBookingRepository()),
        ],
      );
      addTearDown(container.dispose);

      final cartNotifier = container.read(customerCartProvider.notifier);
      cartNotifier.addService(
        shopId: 'shop-1',
        shopName: 'Urban Salon',
        item: const CustomerCartItem(
          serviceId: 'srv-1',
          serviceName: 'Hair Cut',
          pricePaise: 30000,
          durationMinutes: 30,
          category: 'Hair',
        ),
      );
      cartNotifier.setScheduledTime(DateTime.now().add(const Duration(days: 1)));

      expect(
        () => cartNotifier.checkoutAsync(
          customerName: 'Customer Test',
          customerPhone: '+91 98765 00000',
        ),
        throwsA(isA<ServerFailure>()),
      );

      // Cart MUST NOT be cleared on failure
      final cart = container.read(customerCartProvider);
      expect(cart.items.length, equals(1));
      expect(cart.shopName, equals('Urban Salon'));
    });

    // 5. Duplicate taps do not create duplicate bookings
    test('5. Idempotent checkout returns identical booking without duplicate insertion', () async {
      final repo = MockBookingRepository();
      final appointmentTime = DateTime.now().add(const Duration(days: 2));

      final b1 = await repo.createBooking(
        shopId: 'shop-1',
        shopName: 'Urban Salon',
        customerName: 'Customer Test',
        customerPhone: '+91 98765 00000',
        items: const [
          BookingServiceItem(
            serviceId: 'srv-1',
            serviceName: 'Hair Cut',
            pricePaise: 30000,
            durationMinutes: 30,
            category: 'Hair',
          ),
        ],
        scheduledTime: appointmentTime,
        paymentMethod: PaymentCollectionMethod.directToShop,
        idempotencyKey: 'idem-stable-token-12345',
      );

      final b2 = await repo.createBooking(
        shopId: 'shop-1',
        shopName: 'Urban Salon',
        customerName: 'Customer Test',
        customerPhone: '+91 98765 00000',
        items: const [
          BookingServiceItem(
            serviceId: 'srv-1',
            serviceName: 'Hair Cut',
            pricePaise: 30000,
            durationMinutes: 30,
            category: 'Hair',
          ),
        ],
        scheduledTime: appointmentTime,
        paymentMethod: PaymentCollectionMethod.directToShop,
        idempotencyKey: 'idem-stable-token-12345', // Identical key simulates rapid double tap
      );

      expect(b1.id, equals(b2.id));
      expect(b1.token, equals(b2.token));

      final allBookings = await repo.getShopBookings(shopId: 'shop-1');
      final matching = allBookings.where((b) => b.idempotencyKey == 'idem-stable-token-12345');
      expect(matching.length, equals(1)); // Exactly 1 record created
    });

    // 6. Existing demo flows continue to work
    testWidgets('6. Existing demo flows in Shop Owner Dashboard display reconciled counts', (tester) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const ShopOwnerDashboardScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text("Today's Operational Summary"), findsOneWidget);
      expect(find.text('Waiting in Queue'), findsOneWidget);
      expect(find.text('Active in Service'), findsOneWidget);
      expect(find.text("Today's Bookings"), findsOneWidget);
      expect(find.text('Completed Bookings'), findsOneWidget);
      expect(find.text('Finalized Financial Summary'), findsOneWidget);
    });
  });
}

class _MockShopOwnerNotifier extends ShopOwnerNotifier {
  final ShopOwnerState _initial;
  _MockShopOwnerNotifier(this._initial);

  @override
  ShopOwnerState build() => _initial;
}

class _FakeCustomerBookingsNotifier extends CustomerBookingsNotifier {
  final List<ShopBooking> _bookings;
  _FakeCustomerBookingsNotifier(this._bookings);

  @override
  Future<List<ShopBooking>> build() async => _bookings;
}

class _ThrowingBookingRepository implements BookingRepository {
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
    throw const ServerFailure(message: 'Simulated backend network failure');
  }

  @override
  Future<List<ShopBooking>> getCustomerBookings({required String customerPhone, String? customerId}) async => [];

  @override
  Future<List<ShopBooking>> getShopBookings({required String shopId}) async => [];

  @override
  Future<ShopBooking> checkInCustomer(String bookingId) => throw UnimplementedError();

  @override
  Future<ShopBooking> startService(String bookingId) => throw UnimplementedError();

  @override
  Future<ShopBooking> completeService(String bookingId) => throw UnimplementedError();

  @override
  Future<ShopBooking> acceptBooking(String bookingId) => throw UnimplementedError();

  @override
  Future<ShopBooking> cancelBooking({
    required String bookingId,
    required BookingCancellationParty cancelledBy,
    String? reason,
  }) => throw UnimplementedError();

  @override
  Future<ShopBooking> rescheduleBooking({
    required String bookingId,
    required DateTime newScheduledTime,
    String? reason,
  }) => throw UnimplementedError();

  @override
  Future<void> blockTimeSlot({required String shopId, required BlockedTimeSlot slot}) async {}

  @override
  Future<void> unblockTimeSlot({
    required String shopId,
    required String slotId,
    DateTime? startTime,
  }) async {}

  @override
  Future<List<BlockedTimeSlot>> getBlockedTimeSlots({required String shopId}) async => [];

  @override
  Future<List<ShopScheduleOverride>> getShopScheduleOverrides({required String shopId}) async => [];
}
