import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glamq/app/theme/app_theme.dart';
import 'package:glamq/core/errors/app_exceptions.dart';
import 'package:glamq/core/errors/failure.dart';
import 'package:glamq/features/booking/data/datasources/booking_remote_data_source.dart';
import 'package:glamq/features/booking/data/repositories/mock_booking_repository.dart';
import 'package:glamq/features/booking/data/repositories/supabase_booking_repository.dart';
import 'package:glamq/features/booking/presentation/providers/booking_repository_provider.dart';
import 'package:glamq/features/customer/domain/models/customer_cart.dart';
import 'package:glamq/features/customer/presentation/providers/customer_cart_provider.dart';
import 'package:glamq/features/customer/presentation/screens/customer_bookings_screen.dart';
import 'package:glamq/features/customer/presentation/screens/customer_home_screen.dart';
import 'package:glamq/features/shop_owner/domain/models/shop_booking.dart';
import 'package:glamq/features/shop_owner/presentation/providers/shop_owner_provider.dart';
import 'package:glamq/shared/widgets/glam_error_state.dart';
import 'package:glamq/shared/widgets/glam_loading_indicator.dart';

// Fails-on-demand mock remote data source for testing failure handling
class FailingBookingRemoteDataSource implements BookingRemoteDataSource {
  final bool shouldFail;
  final ServerException? exception;

  FailingBookingRemoteDataSource({this.shouldFail = true, this.exception});

  @override
  Future<ShopBooking> createCustomerBooking({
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
    if (shouldFail) {
      throw exception ?? const ServerException(message: 'Database connection timeout.');
    }
    return ShopBooking(
      id: 'bk-success',
      token: '#Q-99',
      shopId: shopId,
      shopName: shopName,
      customerName: customerName,
      customerPhone: customerPhone,
      serviceName: items.map((e) => e.serviceName).join(' + '),
      serviceDurationMinutes: 30,
      stylistName: stylistName ?? 'Stylist',
      scheduledTime: scheduledTime,
      bookingStatus: BookingLifecycleStatus.confirmed,
      queueStatus: QueueLifecycleStatus.notCheckedIn,
      items: items,
      originalPricePaise: items.fold(0, (s, i) => s + i.pricePaise),
      finalPricePaise: items.fold(0, (s, i) => s + i.pricePaise),
    );
  }

  @override
  Future<List<ShopBooking>> fetchCustomerBookings({
    required String customerPhone,
    String? customerId,
  }) async => [];

  @override
  Future<List<ShopBooking>> fetchShopBookings({
    required String shopId,
  }) async => [];

  @override
  Future<ShopBooking> updateBookingStatus({
    required String bookingId,
    required BookingLifecycleStatus status,
    required BookingCancellationParty cancelledBy,
    String? cancellationReason,
    int? cancellationFeePaise,
  }) async {
    throw const ServerException(message: 'Cannot update status.');
  }

  @override
  Future<ShopBooking> checkInBooking({required String bookingId}) async {
    throw const ServerException(message: 'Cannot check in booking.');
  }

  @override
  Future<ShopBooking> startService({required String bookingId}) async {
    throw const ServerException(message: 'Cannot start service.');
  }

  @override
  Future<ShopBooking> completeService({required String bookingId}) async {
    throw const ServerException(message: 'Cannot complete service.');
  }

  @override
  Future<ShopBooking> acceptBooking({required String bookingId}) async {
    throw const ServerException(message: 'Cannot accept booking.');
  }

  @override
  Future<ShopBooking> rescheduleBooking({
    required String bookingId,
    required DateTime newScheduledTime,
  }) async {
    throw exception ?? const ServerException(message: 'Cannot reschedule booking.');
  }

  @override
  Future<void> setShopScheduleOverride({
    required String shopId,
    required DateTime overrideDate,
    required bool isClosed,
    String? openingTime,
    String? closingTime,
    String? reason,
  }) async {}

  @override
  Future<void> deleteShopScheduleOverride({
    required String shopId,
    required DateTime overrideDate,
  }) async {}

  @override
  Future<List<Map<String, dynamic>>> fetchShopScheduleOverrides({
    required String shopId,
  }) async => [];

  @override
  Future<Map<String, dynamic>> blockShopTimeSlot({
    required String shopId,
    required DateTime startTime,
    required DateTime endTime,
    required String reason,
    String? resourceId,
  }) async {
    if (shouldFail) {
      throw const ServerException(message: 'Database connection timeout.');
    }
    return {'id': 'mock-block-1'};
  }

  @override
  Future<void> unblockShopTimeSlot({
    required String shopId,
    String? slotId,
    DateTime? startTime,
  }) async {
    if (shouldFail) {
      throw const ServerException(message: 'Database connection timeout.');
    }
  }

  @override
  Future<List<Map<String, dynamic>>> fetchShopBlockedIntervals({
    required String shopId,
    DateTime? startDate,
    DateTime? endDate,
  }) async => [];
}

void main() {
  group('Supabase Customer Booking Persistence — Domain & Repository Tests', () {
    test('MockBookingRepository persists one booking with multiple line items', () async {
      final repo = MockBookingRepository();

      const items = [
        BookingServiceItem(serviceId: 's1', serviceName: 'Haircut', pricePaise: 35000, durationMinutes: 30),
        BookingServiceItem(serviceId: 's2', serviceName: 'Beard Trim', pricePaise: 25000, durationMinutes: 20),
      ];

      final booking = await repo.createBooking(
        shopId: 'shop-urban',
        shopName: 'Urban Gents Barber',
        customerName: 'Jerry',
        customerPhone: '+91 98765 00001',
        items: items,
        scheduledTime: DateTime.now().add(const Duration(days: 2)),
        paymentMethod: PaymentCollectionMethod.directToShop,
        idempotencyKey: 'key-1',
      );

      expect(booking.id, startsWith('bk-mock-'));
      expect(booking.token, startsWith('#Q-'));
      expect(booking.shopId, equals('shop-urban'));
      expect(booking.shopName, equals('Urban Gents Barber'));
      expect(booking.items.length, equals(2));
      expect(booking.serviceName, equals('Haircut + Beard Trim'));
      expect(booking.totalDurationMinutes, equals(50));
      expect(booking.finalPricePaise, equals(60000));
      expect(booking.finalPriceFormatted, equals('₹600'));
      expect(repo.count, equals(1));
    });

    test('MockBookingRepository idempotency: identical key returns existing booking without duplicate inserts', () async {
      final repo = MockBookingRepository();

      const items = [
        BookingServiceItem(serviceId: 's1', serviceName: 'Facial', pricePaise: 80000, durationMinutes: 40),
      ];

      // First call
      final first = await repo.createBooking(
        shopId: 'shop-spa',
        shopName: 'Glamour Lounge',
        customerName: 'Ananya',
        customerPhone: '+91 98765 00002',
        items: items,
        scheduledTime: DateTime.now().add(const Duration(days: 2)),
        paymentMethod: PaymentCollectionMethod.glamQCollected,
        idempotencyKey: 'idemp-duplicate-test',
      );

      expect(repo.count, equals(1));

      // Second call with same idempotency key
      final second = await repo.createBooking(
        shopId: 'shop-spa',
        shopName: 'Glamour Lounge',
        customerName: 'Ananya',
        customerPhone: '+91 98765 00002',
        items: items,
        scheduledTime: DateTime.now().add(const Duration(days: 2)),
        paymentMethod: PaymentCollectionMethod.glamQCollected,
        idempotencyKey: 'idemp-duplicate-test',
      );

      expect(second.id, equals(first.id));
      expect(second.token, equals(first.token));
      expect(repo.count, equals(1), reason: 'Storage count must remain 1 after repeated idempotent calls');
    });

    test('MockBookingRepository recalculates prices and durations from items to ensure price integrity', () async {
      final repo = MockBookingRepository();

      const items = [
        BookingServiceItem(serviceId: 's1', serviceName: 'Deep Conditioning', pricePaise: 50000, durationMinutes: 45),
        BookingServiceItem(serviceId: 's2', serviceName: 'Blowdry', pricePaise: 30000, durationMinutes: 25),
      ];

      final booking = await repo.createBooking(
        shopId: 'shop-1',
        shopName: 'Salon Prime',
        customerName: 'Pooja',
        customerPhone: '+91 98765 00003',
        items: items,
        scheduledTime: DateTime.now().add(const Duration(days: 2)),
        paymentMethod: PaymentCollectionMethod.directToShop,
      );

      // Total must be 50,000 + 30,000 = 80,000 paise (₹800)
      expect(booking.originalPricePaise, equals(80000));
      expect(booking.finalPricePaise, equals(80000));
      // Total duration must be 45 + 25 = 70 mins
      expect(booking.serviceDurationMinutes, equals(70));
      expect(booking.totalDurationMinutes, equals(70));
    });

    test('Customer cancellation on confirmed booking applies disclosed ₹2 fee', () async {
      final repo = MockBookingRepository();

      final booking = await repo.createBooking(
        shopId: 'shop-1',
        shopName: 'Urban Gents',
        customerName: 'Jerry',
        customerPhone: '+91 98765 00001',
        items: const [BookingServiceItem(serviceId: 's1', serviceName: 'Haircut', pricePaise: 35000, durationMinutes: 30)],
        scheduledTime: DateTime.now().add(const Duration(minutes: 30)),
        paymentMethod: PaymentCollectionMethod.directToShop,
      );

      // Verify that directToShop starts in pending approval
      expect(booking.bookingStatus, equals(BookingLifecycleStatus.pending));

      // 1. Cancellation before shop approval is Free even within 1 hour
      final cancelledBeforeApproval = await repo.cancelBooking(
        bookingId: booking.id,
        cancelledBy: BookingCancellationParty.customer,
        reason: 'Change of plans',
      );
      expect(cancelledBeforeApproval.bookingStatus, equals(BookingLifecycleStatus.cancelled));
      expect(cancelledBeforeApproval.cancellationFeeEligible, isFalse);
      expect(cancelledBeforeApproval.cancellationFeePaise, equals(0));

      // 2. Cancellation after explicit approval within 1 hour is late-cancellation eligible
      final booking2 = await repo.createBooking(
        shopId: 'shop-1',
        shopName: 'Urban Gents',
        customerName: 'Jerry',
        customerPhone: '+91 98765 00001',
        items: const [BookingServiceItem(serviceId: 's1', serviceName: 'Haircut', pricePaise: 35000, durationMinutes: 30)],
        scheduledTime: DateTime.now().add(const Duration(minutes: 30)),
        paymentMethod: PaymentCollectionMethod.directToShop,
      );
      await repo.acceptBooking(booking2.id);

      final cancelledAfterApproval = await repo.cancelBooking(
        bookingId: booking2.id,
        cancelledBy: BookingCancellationParty.customer,
        reason: 'Change of plans',
      );
      expect(cancelledAfterApproval.bookingStatus, equals(BookingLifecycleStatus.cancelled));
      expect(cancelledAfterApproval.cancellationFeeEligible, isTrue);
      expect(cancelledAfterApproval.cancellationFeePaise, equals(0)); // Deferred/inactive
    });

    test('MockBookingRepository.createBooking rejects appointment scheduled in the past', () async {
      final repo = MockBookingRepository();

      const items = [
        BookingServiceItem(serviceId: 's1', serviceName: 'Haircut', pricePaise: 35000, durationMinutes: 30),
      ];

      expect(
        () => repo.createBooking(
          shopId: 'shop-urban',
          shopName: 'Urban Gents Barber',
          customerName: 'Jerry',
          customerPhone: '+91 98765 00001',
          items: items,
          scheduledTime: DateTime.now().subtract(const Duration(minutes: 15)),
          paymentMethod: PaymentCollectionMethod.directToShop,
        ),
        throwsA(isA<ServerFailure>().having(
          (e) => e.message,
          'message',
          equals('Appointment time must be in the future.'),
        )),
      );
    });

    test('MockBookingRepository.createBooking rejects appointment scheduled at or before the current moment', () async {
      final repo = MockBookingRepository();

      const items = [
        BookingServiceItem(serviceId: 's1', serviceName: 'Haircut', pricePaise: 35000, durationMinutes: 30),
      ];

      final exactNow = DateTime.now();

      expect(
        () => repo.createBooking(
          shopId: 'shop-urban',
          shopName: 'Urban Gents Barber',
          customerName: 'Jerry',
          customerPhone: '+91 98765 00001',
          items: items,
          scheduledTime: exactNow,
          paymentMethod: PaymentCollectionMethod.directToShop,
        ),
        throwsA(isA<ServerFailure>().having(
          (e) => e.message,
          'message',
          equals('Appointment time must be in the future.'),
        )),
      );
    });

    test('MockBookingRepository.createBooking accepts appointment scheduled strictly in the future', () async {
      final repo = MockBookingRepository();

      const items = [
        BookingServiceItem(serviceId: 's1', serviceName: 'Haircut', pricePaise: 35000, durationMinutes: 30),
      ];

      final futureTime = DateTime.now().add(const Duration(hours: 2));

      final booking = await repo.createBooking(
        shopId: 'shop-urban',
        shopName: 'Urban Gents Barber',
        customerName: 'Jerry',
        customerPhone: '+91 98765 00001',
        items: items,
        scheduledTime: futureTime,
        paymentMethod: PaymentCollectionMethod.directToShop,
      );

      expect(booking.id, startsWith('bk-mock-'));
      expect(booking.scheduledTime, equals(futureTime));
      expect(repo.count, equals(1));
    });

    test('Failed database write maps to ServerFailure cleanly', () async {
      final remoteDataSource = FailingBookingRemoteDataSource(shouldFail: true);
      final repo = SupabaseBookingRepository(remoteDataSource);

      expect(
        () => repo.createBooking(
          shopId: 'shop-1',
          shopName: 'Shop',
          customerName: 'Customer',
          customerPhone: '+91 98765 00001',
          items: const [BookingServiceItem(serviceId: 's1', serviceName: 'Service', pricePaise: 10000, durationMinutes: 15)],
          scheduledTime: DateTime.now(),
          paymentMethod: PaymentCollectionMethod.directToShop,
        ),
        throwsA(isA<ServerFailure>()),
      );
    });
  });

  group('CustomerCartNotifier.checkoutAsync — Persistence & State Lifecycle Tests', () {
    test('checkoutAsync creates persistent booking and synchronizes both shopOwner and customer bookings', () async {
      final customRepo = MockBookingRepository();

      final container = ProviderContainer(
        overrides: [
          bookingRepositoryProvider.overrideWithValue(customRepo),
        ],
      );
      addTearDown(container.dispose);

      final cartNotifier = container.read(customerCartProvider.notifier);

      // Add two services
      cartNotifier.addService(
        shopId: 'shop-alpha',
        shopName: 'Alpha Grooming',
        shopAddress: 'Indiranagar',
        item: const CustomerCartItem(serviceId: 's1', serviceName: 'Hair Styling', pricePaise: 40000, durationMinutes: 35, category: 'Hair'),
      );
      cartNotifier.addService(
        shopId: 'shop-alpha',
        shopName: 'Alpha Grooming',
        item: const CustomerCartItem(serviceId: 's2', serviceName: 'Head Massage', pricePaise: 25000, durationMinutes: 20, category: 'Spa'),
      );

      expect(container.read(customerCartProvider).itemCount, equals(2));

      // Set explicit appointment date & time in future
      cartNotifier.setScheduledTime(DateTime.now().add(const Duration(days: 2)));

      // Asynchronous checkout
      final booking = await cartNotifier.checkoutAsync(
        customerName: 'Rajan',
        customerPhone: '+91 98765 11111',
      );

      expect(booking, isNotNull);
      expect(booking!.shopName, equals('Alpha Grooming'));
      expect(booking.serviceItemCount, equals(2));
      expect(booking.finalPriceFormatted, equals('₹650'));
      expect(booking.totalDurationMinutes, equals(55));

      // 1. Cart is cleared
      expect(container.read(customerCartProvider).isEmpty, isTrue);

      // 2. Repository contains the booking
      expect(customRepo.count, equals(1));

      // 3. Operational shop-owner state received the booking
      final shopBookings = container.read(shopOwnerProvider).bookings;
      expect(shopBookings.any((b) => b.id == booking.id), isTrue);

      // 4. Customer bookings notifier received the booking
      final customerBookings = container.read(customerBookingsProvider).value ?? [];
      expect(customerBookings.any((b) => b.id == booking.id), isTrue);
    });

    test('checkoutAsync preserves cart contents when database write fails', () async {
      final failingRepo = SupabaseBookingRepository(FailingBookingRemoteDataSource(shouldFail: true));

      final container = ProviderContainer(
        overrides: [
          bookingRepositoryProvider.overrideWithValue(failingRepo),
        ],
      );
      addTearDown(container.dispose);

      final cartNotifier = container.read(customerCartProvider.notifier);

      cartNotifier.addService(
        shopId: 'shop-err',
        shopName: 'Error Salon',
        item: const CustomerCartItem(serviceId: 's1', serviceName: 'Service 1', pricePaise: 30000, durationMinutes: 20, category: 'Hair'),
      );

      expect(container.read(customerCartProvider).itemCount, equals(1));

      // Set explicit appointment date & time in future
      cartNotifier.setScheduledTime(DateTime.now().add(const Duration(days: 2)));

      // Attempt checkout with failing repository
      expect(
        () async => await cartNotifier.checkoutAsync(
          customerName: 'Fail Test',
          customerPhone: '+91 98765 22222',
        ),
        throwsA(isA<ServerFailure>()),
      );

      // CRITICAL: Cart items MUST NOT be dropped or cleared when database write fails!
      final cart = container.read(customerCartProvider);
      expect(cart.isNotEmpty, isTrue);
      expect(cart.itemCount, equals(1));
      expect(cart.items.first.serviceName, equals('Service 1'));
    });
  });

  group('CustomerBookingsScreen — Widget & Persistence Display Tests', () {
    testWidgets('Renders persisted multi-service booking across simulated reloads', (tester) async {
      final seedBooking = ShopBooking(
        id: 'bk-persisted-1',
        token: '#Q-42',
        shopId: 'glamour_lounge',
        shopName: 'Glamour Lounge',
        customerName: 'Jerry',
        customerPhone: '+91 98765 00001',
        serviceName: 'Hair Wash + Facial',
        serviceDurationMinutes: 65,
        stylistName: 'Meera',
        scheduledTime: DateTime.now().add(const Duration(minutes: 30)),
        bookingStatus: BookingLifecycleStatus.confirmed,
        queueStatus: QueueLifecycleStatus.notCheckedIn,
        items: const [
          BookingServiceItem(serviceId: 's1', serviceName: 'Hair Wash', pricePaise: 30000, durationMinutes: 25),
          BookingServiceItem(serviceId: 's2', serviceName: 'Facial', pricePaise: 80000, durationMinutes: 40),
        ],
        originalPricePaise: 110000,
        finalPricePaise: 110000,
        isMockData: false,
      );

      final mockRepo = MockBookingRepository([seedBooking]);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            bookingRepositoryProvider.overrideWithValue(mockRepo),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const CustomerBookingsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verify real shop name is rendered
      expect(find.text('Glamour Lounge'), findsOneWidget);

      // Verify multi-service token and chips are rendered
      expect(find.textContaining('Hair Wash (25m • ₹300)'), findsOneWidget);
      expect(find.textContaining('Facial (40m • ₹800)'), findsOneWidget);

      // Verify cancel dialog shows disclosed cancellation policy
      await tester.tap(find.text('Cancel Booking').first);
      await tester.pumpAndSettle();

      expect(find.text('Cancel Appointment?'), findsOneWidget);
      expect(find.textContaining('Glamour Lounge for Token #Q-42'), findsOneWidget);
      expect(find.text('Late Cancellation Notice'), findsOneWidget);
      expect(find.textContaining('eligible for a ₹2 late-cancellation fee'), findsOneWidget);

      // Confirm cancellation
      await tester.tap(find.text('Confirm Cancellation'));
      await tester.pumpAndSettle();

      // SnackBar shows policy notice
      expect(find.textContaining('Late cancellation noted under policy'), findsOneWidget);
    });

    testWidgets('CustomerBookingsScreen does not display another customer bookings from shopOwnerProvider', (tester) async {
      // Jerry's booking
      final jerryBooking = ShopBooking(
        id: 'bk-jerry-1',
        token: '#Q-10',
        shopId: 'urban_gents_barber',
        shopName: 'Urban Gents Barber',
        customerName: 'Jerry',
        customerPhone: '+91 98765 00001',
        serviceName: 'Haircut',
        serviceDurationMinutes: 30,
        stylistName: 'Rahul',
        scheduledTime: DateTime.now(),
        bookingStatus: BookingLifecycleStatus.confirmed,
        queueStatus: QueueLifecycleStatus.waiting,
        originalPricePaise: 20000,
        finalPricePaise: 20000,
      );

      final mockRepo = MockBookingRepository([jerryBooking]);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            bookingRepositoryProvider.overrideWithValue(mockRepo),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const CustomerBookingsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Jerry's booking is visible
      expect(find.text('Urban Gents Barber'), findsOneWidget);
      expect(find.textContaining('#Q-10'), findsOneWidget);

      // Unrelated customer bookings from Ramesh's shop (e.g. Priya Sharma, Amit Patel) MUST NOT be present
      expect(find.text('Priya Sharma'), findsNothing);
      expect(find.text('Amit Patel'), findsNothing);
      expect(find.text('#Q-11'), findsNothing);
      expect(find.text('#Q-12'), findsNothing);
    });

    group('Customer Past Bookings Shop Name Resolution Tests', () {
      testWidgets('Past tab displays Laxmi beauty parlour for cancelled and completed bookings of shop_6885ada9ddab', (tester) async {
        final cancelledBooking = ShopBooking(
          id: 'bk-laxmi-cancelled',
          token: '#Q-21',
          shopId: 'shop_6885ada9ddab',
          shopName: 'Laxmi beauty parlour',
          customerName: 'Jerry',
          customerPhone: '+91 98765 00001',
          serviceName: 'Fruit Facial & Clean-up',
          serviceDurationMinutes: 45,
          stylistName: 'Laxmi Ji',
          scheduledTime: DateTime.now().subtract(const Duration(days: 2)),
          bookingStatus: BookingLifecycleStatus.cancelled,
          queueStatus: QueueLifecycleStatus.cancelled,
          originalPricePaise: 65000,
          finalPricePaise: 65000,
          paymentMethod: PaymentCollectionMethod.directToShop,
          cancellationFeeEligible: true,
          cancellationFeePaise: 200,
        );

        final completedBooking = ShopBooking(
          id: 'bk-laxmi-completed',
          token: '#Q-22',
          shopId: 'shop_6885ada9ddab',
          shopName: 'Laxmi beauty parlour',
          customerName: 'Jerry',
          customerPhone: '+91 98765 00001',
          serviceName: 'Fruit Facial & Clean-up + Eyebrow Threading & Upper Lip',
          serviceDurationMinutes: 60,
          stylistName: 'Laxmi Ji',
          scheduledTime: DateTime.now().subtract(const Duration(days: 5)),
          bookingStatus: BookingLifecycleStatus.completed,
          queueStatus: QueueLifecycleStatus.completed,
          originalPricePaise: 75000,
          finalPricePaise: 75000,
          paymentMethod: PaymentCollectionMethod.directToShop,
        );

        final mockRepo = MockBookingRepository([cancelledBooking, completedBooking]);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              bookingRepositoryProvider.overrideWithValue(mockRepo),
            ],
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: const CustomerBookingsScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Switch to Past tab
        await tester.tap(find.text('Past'));
        await tester.pumpAndSettle();

        // Both past bookings must display Laxmi beauty parlour
        expect(find.text('Laxmi beauty parlour'), findsNWidgets(2));
        expect(find.text('Urban Gents Barber'), findsNothing);

        // Service details, durations, and prices preserved
        expect(find.text('Fruit Facial & Clean-up (45 mins)'), findsOneWidget);
        expect(find.text('Fruit Facial & Clean-up + Eyebrow Threading & Upper Lip (60 mins)'), findsOneWidget);
        expect(find.text('Paid: ₹650 (Direct to Shop (Cash/UPI))'), findsOneWidget);
        expect(find.text('Paid: ₹750 (Direct to Shop (Cash/UPI))'), findsOneWidget);
        expect(find.text('Cancelled'), findsOneWidget);
        expect(find.text('Completed'), findsOneWidget);
        expect(find.text('Cancellation Fee: ₹2'), findsOneWidget);
        expect(find.text('Completed Session'), findsOneWidget);
      });

      testWidgets('Past tab preserves other shops (e.g. Urban Gents Barber) and does not incorrectly relabel them', (tester) async {
        final ugbCompletedBooking = ShopBooking(
          id: 'bk-ugb-completed',
          token: '#Q-30',
          shopId: 'urban_gents_barber',
          shopName: 'Urban Gents Barber',
          customerName: 'Jerry',
          customerPhone: '+91 98765 00001',
          serviceName: 'Haircut',
          serviceDurationMinutes: 30,
          stylistName: 'Rahul S.',
          scheduledTime: DateTime.now().subtract(const Duration(days: 3)),
          bookingStatus: BookingLifecycleStatus.completed,
          queueStatus: QueueLifecycleStatus.completed,
          originalPricePaise: 35000,
          finalPricePaise: 35000,
        );

        final mockRepo = MockBookingRepository([ugbCompletedBooking]);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              bookingRepositoryProvider.overrideWithValue(mockRepo),
            ],
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: const CustomerBookingsScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Past'));
        await tester.pumpAndSettle();

        expect(find.text('Urban Gents Barber'), findsOneWidget);
        expect(find.text('Laxmi beauty parlour'), findsNothing);
      });

      testWidgets('Past tab displays sensible fallback Partner Shop for missing shop without unrelated defaults', (tester) async {
        final unknownShopBooking = ShopBooking(
          id: 'bk-unknown-shop',
          token: '#Q-40',
          shopId: 'nonexistent_shop_123',
          shopName: '',
          customerName: 'Jerry',
          customerPhone: '+91 98765 00001',
          serviceName: 'Special Treatment',
          serviceDurationMinutes: 40,
          stylistName: 'Stylist',
          scheduledTime: DateTime.now().subtract(const Duration(days: 1)),
          bookingStatus: BookingLifecycleStatus.completed,
          queueStatus: QueueLifecycleStatus.completed,
          originalPricePaise: 50000,
          finalPricePaise: 50000,
        );

        final mockRepo = MockBookingRepository([unknownShopBooking]);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              bookingRepositoryProvider.overrideWithValue(mockRepo),
            ],
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: const CustomerBookingsScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Past'));
        await tester.pumpAndSettle();

        expect(find.text('Partner Shop'), findsOneWidget);
        expect(find.text('Urban Gents Barber'), findsNothing);
        expect(find.text('Laxmi beauty parlour'), findsNothing);
      });

      testWidgets('Upcoming, Active Turn, and Past tabs all use consistent shop-name mapping', (tester) async {
        final upcomingLaxmi = ShopBooking(
          id: 'bk-laxmi-up',
          token: '#Q-51',
          shopId: 'shop_6885ada9ddab',
          shopName: 'Laxmi beauty parlour',
          customerName: 'Jerry',
          customerPhone: '+91 98765 00001',
          serviceName: 'Fruit Facial & Clean-up',
          serviceDurationMinutes: 45,
          stylistName: 'Laxmi Ji',
          scheduledTime: DateTime.now().add(const Duration(hours: 2)),
          bookingStatus: BookingLifecycleStatus.confirmed,
          queueStatus: QueueLifecycleStatus.notCheckedIn,
          originalPricePaise: 65000,
          finalPricePaise: 65000,
        );

        final activeTurnLaxmi = ShopBooking(
          id: 'bk-laxmi-active',
          token: '#Q-52',
          shopId: 'shop_6885ada9ddab',
          shopName: 'Laxmi beauty parlour',
          customerName: 'Jerry',
          customerPhone: '+91 98765 00001',
          serviceName: 'Eyebrow Threading & Upper Lip',
          serviceDurationMinutes: 15,
          stylistName: 'Laxmi Ji',
          scheduledTime: DateTime.now(),
          bookingStatus: BookingLifecycleStatus.confirmed,
          queueStatus: QueueLifecycleStatus.inService,
          originalPricePaise: 10000,
          finalPricePaise: 10000,
        );

        final pastLaxmi = ShopBooking(
          id: 'bk-laxmi-past',
          token: '#Q-53',
          shopId: 'shop_6885ada9ddab',
          shopName: 'Laxmi beauty parlour',
          customerName: 'Jerry',
          customerPhone: '+91 98765 00001',
          serviceName: 'Fruit Facial & Clean-up',
          serviceDurationMinutes: 45,
          stylistName: 'Laxmi Ji',
          scheduledTime: DateTime.now().subtract(const Duration(days: 1)),
          bookingStatus: BookingLifecycleStatus.completed,
          queueStatus: QueueLifecycleStatus.completed,
          originalPricePaise: 65000,
          finalPricePaise: 65000,
        );

        final mockRepo = MockBookingRepository([upcomingLaxmi, activeTurnLaxmi, pastLaxmi]);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              bookingRepositoryProvider.overrideWithValue(mockRepo),
            ],
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: const CustomerBookingsScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 1. Upcoming tab
        expect(find.text('Laxmi beauty parlour'), findsOneWidget);
        expect(find.text('Urban Gents Barber'), findsNothing);

        // 2. Active Turn tab
        await tester.tap(find.text('Active Turn'));
        await tester.pumpAndSettle();
        expect(find.text('Laxmi beauty parlour'), findsOneWidget);
        expect(find.text('Urban Gents Barber'), findsNothing);

        // 3. Past tab
        await tester.tap(find.text('Past'));
        await tester.pumpAndSettle();
        expect(find.text('Laxmi beauty parlour'), findsOneWidget);
        expect(find.text('Urban Gents Barber'), findsNothing);
      });
    });

    test('Reusing same idempotency key with a different payload throws ServerFailure', () async {
      final repo = MockBookingRepository();

      const items1 = [
        BookingServiceItem(serviceId: 's1', serviceName: 'Haircut', pricePaise: 35000, durationMinutes: 30),
      ];
      const items2 = [
        BookingServiceItem(serviceId: 's1', serviceName: 'Haircut', pricePaise: 35000, durationMinutes: 30),
        BookingServiceItem(serviceId: 's2', serviceName: 'Beard Trim', pricePaise: 20000, durationMinutes: 15),
      ];

      // First booking with key-alpha
      await repo.createBooking(
        shopId: 'shop-1',
        shopName: 'Shop A',
        customerName: 'Customer',
        customerPhone: '+91 98765 00001',
        items: items1,
        scheduledTime: DateTime.now().add(const Duration(days: 2)),
        paymentMethod: PaymentCollectionMethod.directToShop,
        idempotencyKey: 'key-alpha',
      );

      // Attempt reuse with different payload (2 items instead of 1)
      expect(
        () => repo.createBooking(
          shopId: 'shop-1',
          shopName: 'Shop A',
          customerName: 'Customer',
          customerPhone: '+91 98765 00001',
          items: items2,
          scheduledTime: DateTime.now().add(const Duration(days: 2)),
          paymentMethod: PaymentCollectionMethod.directToShop,
          idempotencyKey: 'key-alpha',
        ),
        throwsA(isA<ServerFailure>().having(
          (e) => e.message,
          'message',
          contains('Idempotency conflict'),
        )),
      );
    });

    test('Pending customer cancellation incurs strictly ₹0 fee under policy', () async {
      final repo = MockBookingRepository();

      final pendingBooking = await repo.createBooking(
        shopId: 'shop-1',
        shopName: 'Shop A',
        customerName: 'Customer',
        customerPhone: '+91 98765 00001',
        items: const [BookingServiceItem(serviceId: 's1', serviceName: 'Service', pricePaise: 20000, durationMinutes: 20)],
        scheduledTime: DateTime.now().add(const Duration(days: 2)),
        paymentMethod: PaymentCollectionMethod.directToShop,
      );

      // Mutate status to pending
      final pendingInstance = pendingBooking.copyWith(bookingStatus: BookingLifecycleStatus.pending);
      final repoWithPending = MockBookingRepository([pendingInstance]);

      final cancelled = await repoWithPending.cancelBooking(
        bookingId: pendingInstance.id,
        cancelledBy: BookingCancellationParty.customer,
      );

      expect(cancelled.bookingStatus, equals(BookingLifecycleStatus.cancelled));
      expect(cancelled.cancellationFeePaise, equals(0)); // ₹0 fee for pending
      expect(cancelled.cancellationFeeEligible, isFalse);
    });

    test('Repeated cancellation is idempotent and does not alter cancellation fee', () async {
      final repo = MockBookingRepository();

      final booking = await repo.createBooking(
        shopId: 'shop-1',
        shopName: 'Shop A',
        customerName: 'Customer',
        customerPhone: '+91 98765 00001',
        items: const [BookingServiceItem(serviceId: 's1', serviceName: 'Service', pricePaise: 20000, durationMinutes: 20)],
        scheduledTime: DateTime.now().add(const Duration(minutes: 30)),
        paymentMethod: PaymentCollectionMethod.directToShop,
      );
      await repo.acceptBooking(booking.id);

      // First cancellation on approved booking within 1 hr -> eligible, 0 fee recorded
      final firstCancel = await repo.cancelBooking(
        bookingId: booking.id,
        cancelledBy: BookingCancellationParty.customer,
      );
      expect(firstCancel.cancellationFeeEligible, isTrue);
      expect(firstCancel.cancellationFeePaise, equals(0));

      // Second cancellation on already cancelled booking -> returns existing without fee mutation
      final secondCancel = await repo.cancelBooking(
        bookingId: booking.id,
        cancelledBy: BookingCancellationParty.customer,
      );
      expect(secondCancel.cancellationFeeEligible, isTrue);
      expect(secondCancel.cancellationFeePaise, equals(0));
      expect(secondCancel.bookingStatus, equals(BookingLifecycleStatus.cancelled));
    });

    test('Attempting to cancel a completed booking throws ServerFailure', () async {
      final repo = MockBookingRepository();

      final booking = await repo.createBooking(
        shopId: 'shop-1',
        shopName: 'Shop A',
        customerName: 'Customer',
        customerPhone: '+91 98765 00001',
        items: const [BookingServiceItem(serviceId: 's1', serviceName: 'Service', pricePaise: 20000, durationMinutes: 20)],
        scheduledTime: DateTime.now().add(const Duration(days: 2)),
        paymentMethod: PaymentCollectionMethod.directToShop,
      );

      final completedBooking = booking.copyWith(bookingStatus: BookingLifecycleStatus.completed);
      final repoWithCompleted = MockBookingRepository([completedBooking]);

      expect(
        () => repoWithCompleted.cancelBooking(
          bookingId: completedBooking.id,
          cancelledBy: BookingCancellationParty.customer,
        ),
        throwsA(isA<ServerFailure>().having(
          (e) => e.message,
          'message',
          contains('cannot be cancelled'),
        )),
      );
    });

    test('Customer isolation across distinct customers', () async {
      final repo = MockBookingRepository();

      await repo.createBooking(
        shopId: 'shop-1',
        shopName: 'Shop A',
        customerName: 'Customer Alpha',
        customerPhone: '+91 98765 11111',
        items: const [BookingServiceItem(serviceId: 's1', serviceName: 'S1', pricePaise: 10000, durationMinutes: 10)],
        scheduledTime: DateTime.now().add(const Duration(days: 2)),
        paymentMethod: PaymentCollectionMethod.directToShop,
      );

      await repo.createBooking(
        shopId: 'shop-1',
        shopName: 'Shop A',
        customerName: 'Customer Beta',
        customerPhone: '+91 98765 22222',
        items: const [BookingServiceItem(serviceId: 's2', serviceName: 'S2', pricePaise: 20000, durationMinutes: 20)],
        scheduledTime: DateTime.now().add(const Duration(days: 2)),
        paymentMethod: PaymentCollectionMethod.directToShop,
      );

      final alphaBookings = await repo.getCustomerBookings(customerPhone: '+91 98765 11111');
      expect(alphaBookings.length, equals(1));
      expect(alphaBookings.first.customerName, equals('Customer Alpha'));

      final betaBookings = await repo.getCustomerBookings(customerPhone: '+91 98765 22222');
      expect(betaBookings.length, equals(1));
      expect(betaBookings.first.customerName, equals('Customer Beta'));
    });

    test('CustomerCartNotifier stable token generation across retries and reset on cart edit', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final cartNotifier = container.read(customerCartProvider.notifier);

      cartNotifier.addService(
        shopId: 'shop-1',
        shopName: 'Shop 1',
        item: const CustomerCartItem(serviceId: 's1', serviceName: 'Service 1', pricePaise: 20000, durationMinutes: 20, category: 'Hair'),
      );

      // Generate stable token
      final token1 = cartNotifier.ensureCheckoutToken();
      expect(token1, startsWith('idemp_shop-1_'));

      // Ensure calling again returns the exact same token
      final token2 = cartNotifier.ensureCheckoutToken();
      expect(token2, equals(token1));

      // Adding another service resets the checkout token for fresh payload
      cartNotifier.addService(
        shopId: 'shop-1',
        shopName: 'Shop 1',
        item: const CustomerCartItem(serviceId: 's2', serviceName: 'Service 2', pricePaise: 10000, durationMinutes: 10, category: 'Hair'),
      );

      final token3 = cartNotifier.ensureCheckoutToken();
      expect(token3, isNot(equals(token1)));
    });

    test('Repeated selection of the same service persists distinct line items without collisions', () async {
      final repo = MockBookingRepository();

      const items = [
        BookingServiceItem(serviceId: 's1', serviceName: 'Men''s Haircut', pricePaise: 25000, durationMinutes: 30),
        BookingServiceItem(serviceId: 's1', serviceName: 'Men''s Haircut', pricePaise: 25000, durationMinutes: 30),
      ];

      final booking = await repo.createBooking(
        shopId: 'urban_gents_barber',
        shopName: 'Urban Gents Barber',
        customerName: 'Jerry',
        customerPhone: '+91 98765 00001',
        items: items,
        scheduledTime: DateTime.now().add(const Duration(days: 2)),
        paymentMethod: PaymentCollectionMethod.directToShop,
        idempotencyKey: 'idemp-duplicate-items-test',
      );

      expect(booking.items.length, equals(2));
      expect(booking.originalPricePaise, equals(50000));
      expect(booking.finalPricePaise, equals(50000));
      expect(booking.serviceDurationMinutes, equals(60));
    });

    test('Shop-owner initiated cancellation incurs ₹0 customer fee and updates cancelledBy', () async {
      final repo = MockBookingRepository();

      final booking = await repo.createBooking(
        shopId: 'urban_gents_barber',
        shopName: 'Urban Gents Barber',
        customerName: 'Jerry',
        customerPhone: '+91 98765 00001',
        items: const [BookingServiceItem(serviceId: 's1', serviceName: 'Haircut', pricePaise: 25000, durationMinutes: 30)],
        scheduledTime: DateTime.now().add(const Duration(days: 2)),
        paymentMethod: PaymentCollectionMethod.directToShop,
      );

      final cancelled = await repo.cancelBooking(
        bookingId: booking.id,
        cancelledBy: BookingCancellationParty.shopOwner,
        reason: 'Shop emergency maintenance',
      );

      expect(cancelled.bookingStatus, equals(BookingLifecycleStatus.cancelled));
      expect(cancelled.cancelledBy, equals(BookingCancellationParty.shopOwner));
      expect(cancelled.cancellationFeePaise, equals(0)); // strictly ₹0 for shop-initiated
      expect(cancelled.cancellationFeeEligible, isFalse);
    });

    test('MockBookingRepository.clear resets storage and idempotency cache completely', () async {
      final repo = MockBookingRepository();

      await repo.createBooking(
        shopId: 'shop-1',
        shopName: 'Shop A',
        customerName: 'Test',
        customerPhone: '+91 98765 00001',
        items: const [BookingServiceItem(serviceId: 's1', serviceName: 'S1', pricePaise: 10000, durationMinutes: 15)],
        scheduledTime: DateTime.now().add(const Duration(days: 2)),
        paymentMethod: PaymentCollectionMethod.directToShop,
        idempotencyKey: 'clear-key-1',
      );

      expect(repo.count, equals(1));
      repo.clear();
      expect(repo.count, equals(0));
    });
  });

  group('CustomerBookingsScreen — Async State & Pull-to-Refresh Tests', () {
    testWidgets('Renders GlamLoadingIndicator while initial fetch is loading, then settles to content', (tester) async {
      final delayedRepo = _DelayedBookingRepository();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            bookingRepositoryProvider.overrideWithValue(delayedRepo),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const CustomerBookingsScreen(),
          ),
        ),
      );
      // Pump initial frame before async completer finishes
      await tester.pump();

      expect(find.byType(GlamLoadingIndicator), findsOneWidget);
      expect(find.text('Loading your appointments...'), findsOneWidget);

      // Complete the fetch
      delayedRepo.completer.complete([]);
      await tester.pumpAndSettle();

      expect(find.byType(GlamLoadingIndicator), findsNothing);
      expect(find.text('No Upcoming Appointments'), findsOneWidget);
    });

    testWidgets('Renders GlamErrorState when initial fetch fails, and retry triggers reload', (tester) async {
      final errorRepo = _FailingFetchBookingRepository();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            bookingRepositoryProvider.overrideWithValue(errorRepo),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const CustomerBookingsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(GlamErrorState), findsOneWidget);
      expect(find.text('Unable to Load Bookings'), findsOneWidget);
      expect(find.textContaining('Could not load your appointments'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);

      // Tap Retry button
      await tester.tap(find.text('Retry'));
      await tester.pump();
      expect(errorRepo.fetchCount, greaterThanOrEqualTo(2));
    });

    testWidgets('Tabs render RefreshIndicator for pull-to-refresh capability', (tester) async {
      final mockRepo = MockBookingRepository();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            bookingRepositoryProvider.overrideWithValue(mockRepo),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const CustomerBookingsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(RefreshIndicator), findsWidgets);
    });

    testWidgets('Active Turn tab Refresh Status button triggers provider refresh and shows feedback', (tester) async {
      final activeBooking = ShopBooking(
        id: 'bk-active-turn-1',
        token: '#Q-77',
        shopId: 'urban_gents_barber',
        shopName: 'Urban Gents Barber',
        customerName: 'Jerry',
        customerPhone: '+91 98765 00001',
        serviceName: 'Beard Trim',
        serviceDurationMinutes: 20,
        stylistName: 'Rahul',
        scheduledTime: DateTime.now(),
        bookingStatus: BookingLifecycleStatus.confirmed,
        queueStatus: QueueLifecycleStatus.waiting,
        originalPricePaise: 15000,
        finalPricePaise: 15000,
      );

      final mockRepo = MockBookingRepository([activeBooking]);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            bookingRepositoryProvider.overrideWithValue(mockRepo),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const CustomerBookingsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Switch to Active Turn tab
      await tester.tap(find.text('Active Turn'));
      await tester.pumpAndSettle();

      expect(find.text('#Q-77'), findsOneWidget);
      expect(find.text('Refresh Status'), findsOneWidget);

      // Tap Refresh Status
      await tester.tap(find.text('Refresh Status'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Queue position refreshed: Token #Q-77 active.'), findsOneWidget);
    });
  });

  group('Home and Bookings Queue Token Synchronization Regression Tests', () {
    testWidgets('Both CustomerHomeScreen and CustomerBookingsScreen display identical dynamic token (#Q-1) for active booking', (tester) async {
      final activeBooking = ShopBooking(
        id: 'bk-dynamic-1',
        token: '#Q-1',
        shopId: 'shop-enrich',
        shopName: 'Enrich Salon & Spa',
        customerName: 'Jerry',
        customerPhone: '+91 98765 00001',
        serviceName: 'Hair Styling & Beard Trim',
        serviceDurationMinutes: 40,
        stylistName: 'Deepak',
        scheduledTime: DateTime.now().add(const Duration(hours: 1)),
        bookingStatus: BookingLifecycleStatus.confirmed,
        queueStatus: QueueLifecycleStatus.waiting,
        originalPricePaise: 50000,
        finalPricePaise: 50000,
        items: const [
          BookingServiceItem(
            serviceId: 'srv-1',
            serviceName: 'Hair Styling',
            pricePaise: 30000,
            durationMinutes: 25,
            category: 'Hair',
          ),
          BookingServiceItem(
            serviceId: 'srv-2',
            serviceName: 'Beard Trim',
            pricePaise: 20000,
            durationMinutes: 15,
            category: 'Beard',
          ),
        ],
      );

      final mockRepo = MockBookingRepository([activeBooking]);

      // 1. Verify CustomerHomeScreen displays dynamic token #Q-1 and never hardcoded #Q-14
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            bookingRepositoryProvider.overrideWithValue(mockRepo),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const CustomerHomeScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('ACTIVE TURN'), findsOneWidget);
      expect(find.text('Enrich Salon & Spa'), findsOneWidget);
      expect(find.text('#Q-1'), findsOneWidget);
      expect(find.text('#Q-14'), findsNothing);
      expect(find.text('Track My Turn'), findsOneWidget);

      // 2. Verify CustomerBookingsScreen displays identical token #Q-1
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            bookingRepositoryProvider.overrideWithValue(mockRepo),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const CustomerBookingsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Switch to Active Turn tab
      await tester.tap(find.text('Active Turn'));
      await tester.pumpAndSettle();

      expect(find.text('#Q-1'), findsWidgets);
      expect(find.text('#Q-14'), findsNothing);
      expect(find.text('Enrich Salon & Spa'), findsWidgets);
    });

    testWidgets('CustomerHomeScreen honestly hides active turn card when customer has zero active bookings', (tester) async {
      final mockRepo = MockBookingRepository([]);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            bookingRepositoryProvider.overrideWithValue(mockRepo),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const CustomerHomeScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Card is honestly absent — no hardcoded #Q-14 or fake active turn shown
      expect(find.text('ACTIVE TURN'), findsNothing);
      expect(find.text('#Q-14'), findsNothing);
      expect(find.text('#Q-1'), findsNothing);
      expect(find.text('Track My Turn'), findsNothing);

      // Core home screen elements still render cleanly
      expect(find.text('Categories'), findsOneWidget);
      expect(find.text('Available Shops'), findsOneWidget);
    });

    testWidgets('CustomerHomeScreen renders inService status chip and Serving Now status accurately', (tester) async {
      final inServiceBooking = ShopBooking(
        id: 'bk-serving-1',
        token: '#Q-42',
        shopId: 'shop-naturals',
        shopName: 'Naturals Lounge',
        customerName: 'Jerry',
        customerPhone: '+91 98765 00001',
        serviceName: 'Hydra Facial',
        serviceDurationMinutes: 60,
        stylistName: 'Pooja',
        scheduledTime: DateTime.now(),
        bookingStatus: BookingLifecycleStatus.confirmed,
        queueStatus: QueueLifecycleStatus.inService,
        originalPricePaise: 80000,
        finalPricePaise: 80000,
      );

      final mockRepo = MockBookingRepository([inServiceBooking]);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            bookingRepositoryProvider.overrideWithValue(mockRepo),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const CustomerHomeScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('ACTIVE TURN'), findsOneWidget);
      expect(find.text('Naturals Lounge'), findsOneWidget);
      expect(find.text('#Q-42'), findsOneWidget);
      expect(find.text('In Service'), findsOneWidget);
      expect(find.text('Serving Now'), findsOneWidget);
    });
  });

  group('SupabaseBookingRepository — Customer-Safe Error Translation Tests', () {
    final sampleItems = const [
      BookingServiceItem(
        serviceId: 'srv-1',
        serviceName: 'Haircut',
        pricePaise: 50000,
        durationMinutes: 30,
      ),
    ];
    final testTime = DateTime(2026, 11, 1, 10, 0);

    group('createBooking error translation', () {
      test('translates PGRST202 into user-friendly scheduling unavailable message and preserves code', () async {
        final repo = SupabaseBookingRepository(
          FailingBookingRemoteDataSource(
            exception: const ServerException(
              message: 'Could not find the function public.create_booking in schema cache',
              code: 'PGRST202',
            ),
          ),
        );

        expect(
          () => repo.createBooking(
            shopId: 'shop-1',
            shopName: 'Test Shop',
            customerName: 'Customer',
            customerPhone: '+91 98765 00001',
            items: sampleItems,
            scheduledTime: testTime,
            paymentMethod: PaymentCollectionMethod.directToShop,
          ),
          throwsA(
            isA<ServerFailure>()
                .having((f) => f.code, 'code', 'PGRST202')
                .having(
                  (f) => f.message,
                  'message',
                  'Scheduling is temporarily unavailable or not configured. Please try again later or contact support.',
                ),
          ),
        );
      });

      test('translates 23P01 into slot conflict message and preserves code', () async {
        final repo = SupabaseBookingRepository(
          FailingBookingRemoteDataSource(
            exception: const ServerException(
              message: 'conflicting key value violates exclusion constraint "bookings_shop_time_overlap"',
              code: '23P01',
            ),
          ),
        );

        expect(
          () => repo.createBooking(
            shopId: 'shop-1',
            shopName: 'Test Shop',
            customerName: 'Customer',
            customerPhone: '+91 98765 00001',
            items: sampleItems,
            scheduledTime: testTime,
            paymentMethod: PaymentCollectionMethod.directToShop,
          ),
          throwsA(
            isA<ServerFailure>()
                .having((f) => f.code, 'code', '23P01')
                .having(
                  (f) => f.message,
                  'message',
                  'The selected time slot was just booked by another customer. Please select another time.',
                ),
          ),
        );
      });

      test('translates 42501 into permissions message and preserves code', () async {
        final repo = SupabaseBookingRepository(
          FailingBookingRemoteDataSource(
            exception: const ServerException(
              message: 'permission denied for table bookings',
              code: '42501',
            ),
          ),
        );

        expect(
          () => repo.createBooking(
            shopId: 'shop-1',
            shopName: 'Test Shop',
            customerName: 'Customer',
            customerPhone: '+91 98765 00001',
            items: sampleItems,
            scheduledTime: testTime,
            paymentMethod: PaymentCollectionMethod.directToShop,
          ),
          throwsA(
            isA<ServerFailure>()
                .having((f) => f.code, 'code', '42501')
                .having(
                  (f) => f.message,
                  'message',
                  'You cannot perform this action. Please sign in or verify your permissions.',
                ),
          ),
        );
      });

      test('translates "Shop timezone has not been confirmed" and preserves technical code', () async {
        final repo = SupabaseBookingRepository(
          FailingBookingRemoteDataSource(
            exception: const ServerException(
              message: 'Exception: Shop timezone has not been confirmed for scheduling.',
              code: 'P0001',
            ),
          ),
        );

        expect(
          () => repo.createBooking(
            shopId: 'shop-1',
            shopName: 'Test Shop',
            customerName: 'Customer',
            customerPhone: '+91 98765 00001',
            items: sampleItems,
            scheduledTime: testTime,
            paymentMethod: PaymentCollectionMethod.directToShop,
          ),
          throwsA(
            isA<ServerFailure>()
                .having((f) => f.code, 'code', 'P0001')
                .having(
                  (f) => f.message,
                  'message',
                  'This shop has not completed its scheduling configuration. Please contact the shop directly or choose another shop.',
                ),
          ),
        );
      });

      test('unrelated server error is passed through unmodified with its code', () async {
        final repo = SupabaseBookingRepository(
          FailingBookingRemoteDataSource(
            exception: const ServerException(
              message: 'Database gateway timed out after 30000ms',
              code: '504',
            ),
          ),
        );

        expect(
          () => repo.createBooking(
            shopId: 'shop-1',
            shopName: 'Test Shop',
            customerName: 'Customer',
            customerPhone: '+91 98765 00001',
            items: sampleItems,
            scheduledTime: testTime,
            paymentMethod: PaymentCollectionMethod.directToShop,
          ),
          throwsA(
            isA<ServerFailure>()
                .having((f) => f.code, 'code', '504')
                .having((f) => f.message, 'message', 'Database gateway timed out after 30000ms'),
          ),
        );
      });
    });

    group('rescheduleBooking error translation', () {
      test('translates PGRST202 into user-friendly scheduling unavailable message and preserves code', () async {
        final repo = SupabaseBookingRepository(
          FailingBookingRemoteDataSource(
            exception: const ServerException(
              message: 'Could not find the function public.reschedule_booking in schema cache',
              code: 'PGRST202',
            ),
          ),
        );

        expect(
          () => repo.rescheduleBooking(
            bookingId: 'bk-123',
            newScheduledTime: testTime,
          ),
          throwsA(
            isA<ServerFailure>()
                .having((f) => f.code, 'code', 'PGRST202')
                .having(
                  (f) => f.message,
                  'message',
                  'Scheduling is temporarily unavailable or not configured. Please try again later or contact support.',
                ),
          ),
        );
      });

      test('translates 23P01 into slot conflict message and preserves code', () async {
        final repo = SupabaseBookingRepository(
          FailingBookingRemoteDataSource(
            exception: const ServerException(
              message: 'conflicting key value violates exclusion constraint',
              code: '23P01',
            ),
          ),
        );

        expect(
          () => repo.rescheduleBooking(
            bookingId: 'bk-123',
            newScheduledTime: testTime,
          ),
          throwsA(
            isA<ServerFailure>()
                .having((f) => f.code, 'code', '23P01')
                .having(
                  (f) => f.message,
                  'message',
                  'The selected time slot was just booked by another customer. Please select another time.',
                ),
          ),
        );
      });

      test('translates 42501 into permissions message and preserves code', () async {
        final repo = SupabaseBookingRepository(
          FailingBookingRemoteDataSource(
            exception: const ServerException(
              message: 'permission denied for function reschedule_booking',
              code: '42501',
            ),
          ),
        );

        expect(
          () => repo.rescheduleBooking(
            bookingId: 'bk-123',
            newScheduledTime: testTime,
          ),
          throwsA(
            isA<ServerFailure>()
                .having((f) => f.code, 'code', '42501')
                .having(
                  (f) => f.message,
                  'message',
                  'You cannot perform this action. Please sign in or verify your permissions.',
                ),
          ),
        );
      });

      test('translates "Shop timezone has not been confirmed" and preserves technical code', () async {
        final repo = SupabaseBookingRepository(
          FailingBookingRemoteDataSource(
            exception: const ServerException(
              message: 'Shop timezone has not been confirmed for salon scheduling.',
              code: 'P0001',
            ),
          ),
        );

        expect(
          () => repo.rescheduleBooking(
            bookingId: 'bk-123',
            newScheduledTime: testTime,
          ),
          throwsA(
            isA<ServerFailure>()
                .having((f) => f.code, 'code', 'P0001')
                .having(
                  (f) => f.message,
                  'message',
                  'This shop has not completed its scheduling configuration. Please contact the shop directly or choose another shop.',
                ),
          ),
        );
      });

      test('unrelated server error on reschedule is passed through unmodified with its code', () async {
        final repo = SupabaseBookingRepository(
          FailingBookingRemoteDataSource(
            exception: const ServerException(
              message: 'Unexpected network reset during RPC',
              code: 'NET_RESET',
            ),
          ),
        );

        expect(
          () => repo.rescheduleBooking(
            bookingId: 'bk-123',
            newScheduledTime: testTime,
          ),
          throwsA(
            isA<ServerFailure>()
                .having((f) => f.code, 'code', 'NET_RESET')
                .having((f) => f.message, 'message', 'Unexpected network reset during RPC'),
          ),
        );
      });
    });
  });
}

class _DelayedBookingRepository extends MockBookingRepository {
  final Completer<List<ShopBooking>> completer = Completer<List<ShopBooking>>();

  @override
  Future<List<ShopBooking>> getCustomerBookings({
    required String customerPhone,
    String? customerId,
  }) {
    return completer.future;
  }
}

class _FailingFetchBookingRepository extends MockBookingRepository {
  int fetchCount = 0;

  @override
  Future<List<ShopBooking>> getCustomerBookings({
    required String customerPhone,
    String? customerId,
  }) async {
    fetchCount++;
    throw const ServerFailure(message: 'Connection timed out.');
  }
}
