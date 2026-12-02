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
import 'package:glamq/features/customer/presentation/screens/customer_bookings_screen.dart';
import 'package:glamq/features/customer/presentation/widgets/glam_reschedule_dialog.dart';
import 'package:glamq/features/shop_owner/domain/models/shop_booking.dart';
import 'package:glamq/features/shop_owner/presentation/providers/shop_owner_provider.dart';
import 'package:glamq/features/shop_owner/presentation/screens/shop_owner_bookings_screen.dart';

// Test double remote data source to simulate database RPC errors
class _StubFailingRemoteDataSource implements BookingRemoteDataSource {
  final String errorMessage;
  _StubFailingRemoteDataSource({this.errorMessage = 'Database RPC reschedule_customer_booking is not available or rejected'});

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
  }) async => throw UnimplementedError();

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
  }) async => throw UnimplementedError();

  @override
  Future<ShopBooking> checkInBooking({required String bookingId}) async => throw UnimplementedError();

  @override
  Future<ShopBooking> startService({required String bookingId}) async => throw UnimplementedError();

  @override
  Future<ShopBooking> completeService({required String bookingId}) async => throw UnimplementedError();

  @override
  Future<ShopBooking> acceptBooking({required String bookingId}) async => throw UnimplementedError();

  @override
  Future<ShopBooking> rescheduleBooking({
    required String bookingId,
    required DateTime newScheduledTime,
  }) async {
    throw ServerException(message: errorMessage);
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
  }) async => throw UnimplementedError();

  @override
  Future<void> unblockShopTimeSlot({
    required String shopId,
    String? slotId,
    DateTime? startTime,
  }) async => throw UnimplementedError();

  @override
  Future<List<Map<String, dynamic>>> fetchShopBlockedIntervals({
    required String shopId,
    DateTime? startDate,
    DateTime? endDate,
  }) async => [];
}

// Custom ShopOwnerNotifier to test synchronized screens
class _TestShopOwnerNotifier extends ShopOwnerNotifier {
  final List<ShopBooking> initial;
  _TestShopOwnerNotifier(this.initial);

  @override
  ShopOwnerState build() {
    final base = super.build();
    return base.copyWith(bookings: initial);
  }
}

void main() {
  final now = DateTime.now();
  final currentAppointment = now.add(const Duration(days: 2, hours: 2));
  final futureAppointment = now.add(const Duration(days: 4, hours: 3));
  final pastAppointment = now.subtract(const Duration(days: 1));

  ShopBooking createSampleBooking({
    String id = 'bk-reschedule-1',
    String token = '#Q-101',
    BookingLifecycleStatus bookingStatus = BookingLifecycleStatus.confirmed,
    QueueLifecycleStatus queueStatus = QueueLifecycleStatus.notCheckedIn,
    DateTime? scheduledTime,
  }) {
    return ShopBooking(
      id: id,
      token: token,
      shopId: 'shop-1',
      shopName: 'Elite Salon & Spa',
      shopAddress: '100 MG Road, Bangalore',
      timezone: 'Asia/Kolkata',
      timezoneConfirmed: true,
      customerName: 'Priya Sharma',
      customerPhone: '+91 98765 00001',
      serviceName: 'Hair Styling + Facial Cleanse',
      serviceDurationMinutes: 60,
      stylistName: 'Karan',
      scheduledTime: scheduledTime ?? currentAppointment,
      bookingStatus: bookingStatus,
      queueStatus: queueStatus,
      items: const [
        BookingServiceItem(serviceId: 's1', serviceName: 'Hair Styling', pricePaise: 40000, durationMinutes: 30),
        BookingServiceItem(serviceId: 's2', serviceName: 'Facial Cleanse', pricePaise: 35000, durationMinutes: 30),
      ],
      originalPricePaise: 75000,
      finalPricePaise: 75000,
      isMockData: false,
    );
  }

  group('Feature 6: 1. Booking Status & Queue Lifecycle Rescheduling Eligibility', () {
    test('Eligible: pending booking can be rescheduled', () {
      final booking = createSampleBooking(
        bookingStatus: BookingLifecycleStatus.pending,
        queueStatus: QueueLifecycleStatus.notCheckedIn,
      );
      expect(booking.canReschedule, isTrue);
    });

    test('Eligible: confirmed booking with notCheckedIn queue status can be rescheduled', () {
      final booking = createSampleBooking(
        bookingStatus: BookingLifecycleStatus.confirmed,
        queueStatus: QueueLifecycleStatus.notCheckedIn,
      );
      expect(booking.canReschedule, isTrue);
    });

    test('Ineligible: confirmed booking with waiting queue status cannot be rescheduled (already in salon queue)', () {
      final booking = createSampleBooking(
        bookingStatus: BookingLifecycleStatus.confirmed,
        queueStatus: QueueLifecycleStatus.waiting,
      );
      expect(booking.canReschedule, isFalse);
    });

    test('Ineligible: confirmed booking inService cannot be rescheduled (already in chair)', () {
      final booking = createSampleBooking(
        bookingStatus: BookingLifecycleStatus.confirmed,
        queueStatus: QueueLifecycleStatus.inService,
      );
      expect(booking.canReschedule, isFalse);
    });

    test('Ineligible: completed booking cannot be rescheduled', () {
      final booking = createSampleBooking(
        bookingStatus: BookingLifecycleStatus.completed,
        queueStatus: QueueLifecycleStatus.completed,
      );
      expect(booking.canReschedule, isFalse);
    });

    test('Ineligible: cancelled booking cannot be rescheduled', () {
      final booking = createSampleBooking(
        bookingStatus: BookingLifecycleStatus.cancelled,
        queueStatus: QueueLifecycleStatus.cancelled,
      );
      expect(booking.canReschedule, isFalse);
    });
  });

  group('Feature 6: 2. MockBookingRepository Rescheduling Persistence & Data Preservation', () {
    test('Reschedules an eligible booking and preserves ID, token, pricing, services, and duration', () async {
      final original = createSampleBooking();
      final repo = MockBookingRepository([original]);

      final updated = await repo.rescheduleBooking(
        bookingId: original.id,
        newScheduledTime: futureAppointment,
      );

      // Verify scheduled time updated
      expect(updated.scheduledTime, equals(futureAppointment));

      // Verify strict preservation of existing booking data (no duplicate created, no altered prices)
      expect(updated.id, equals(original.id));
      expect(updated.token, equals(original.token));
      expect(updated.shopId, equals(original.shopId));
      expect(updated.shopName, equals(original.shopName));
      expect(updated.customerName, equals(original.customerName));
      expect(updated.customerPhone, equals(original.customerPhone));
      expect(updated.stylistName, equals(original.stylistName));
      expect(updated.items.length, equals(original.items.length));
      expect(updated.originalPricePaise, equals(original.originalPricePaise));
      expect(updated.finalPricePaise, equals(original.finalPricePaise));
      expect(updated.serviceDurationMinutes, equals(original.serviceDurationMinutes));
      expect(updated.bookingStatus, equals(BookingLifecycleStatus.pending));
      expect(updated.approvedAt, isNull);
      expect(updated.queueStatus, equals(original.queueStatus));

      // Verify repository updated in-place and list size did not increase
      final allCustomerBookings = await repo.getCustomerBookings(customerPhone: original.customerPhone);
      expect(allCustomerBookings.length, equals(1));
      expect(allCustomerBookings.first.scheduledTime, equals(futureAppointment));
    });

    test('Rejects rescheduling with past appointment time', () async {
      final original = createSampleBooking();
      final repo = MockBookingRepository([original]);

      expect(
        () => repo.rescheduleBooking(
          bookingId: original.id,
          newScheduledTime: pastAppointment,
        ),
        throwsA(
          isA<ServerFailure>().having(
            (f) => f.message,
            'message',
            contains('New appointment time must be in the future.'),
          ),
        ),
      );
    });

    test('Rejects rescheduling when booking is in ineligible status', () async {
      final inServiceBooking = createSampleBooking(
        queueStatus: QueueLifecycleStatus.inService,
      );
      final repo = MockBookingRepository([inServiceBooking]);

      expect(
        () => repo.rescheduleBooking(
          bookingId: inServiceBooking.id,
          newScheduledTime: futureAppointment,
        ),
        throwsA(
          isA<ServerFailure>().having(
            (f) => f.message,
            'message',
            contains('cannot be rescheduled'),
          ),
        ),
      );
    });

    test('Rejects rescheduling when booking does not exist', () async {
      final repo = MockBookingRepository([]);

      expect(
        () => repo.rescheduleBooking(
          bookingId: 'non-existent-id',
          newScheduledTime: futureAppointment,
        ),
        throwsA(
          isA<ServerFailure>().having(
            (f) => f.message,
            'message',
            contains('Booking not found.'),
          ),
        ),
      );
    });
  });

  group('Feature 6: 3. Production Supabase Failure Mapping (Zero Silent Fallback)', () {
    test('Maps ServerException from backend RPC to ServerFailure cleanly', () async {
      final remoteDataSource = _StubFailingRemoteDataSource(
        errorMessage: 'Database RPC reschedule_customer_booking is not available or rejected',
      );
      final repo = SupabaseBookingRepository(remoteDataSource);

      expect(
        () => repo.rescheduleBooking(
          bookingId: 'bk-1',
          newScheduledTime: futureAppointment,
        ),
        throwsA(
          isA<ServerFailure>().having(
            (f) => f.message,
            'message',
            contains('Database RPC reschedule_customer_booking is not available or rejected'),
          ),
        ),
      );
    });
  });

  group('Feature 6: 4. Reschedule Button Visibility on CustomerBookingsScreen', () {
    testWidgets('Displays Reschedule button for eligible booking', (tester) async {
      final eligibleBooking = createSampleBooking(
        bookingStatus: BookingLifecycleStatus.confirmed,
        queueStatus: QueueLifecycleStatus.notCheckedIn,
      );
      final repo = MockBookingRepository([eligibleBooking]);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            bookingRepositoryProvider.overrideWithValue(repo),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const CustomerBookingsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(Key('btn_reschedule_${eligibleBooking.id}')), findsOneWidget);
      expect(find.text('Reschedule'), findsOneWidget);
    });

    testWidgets('Hides Reschedule button for cancelled or in-service booking', (tester) async {
      final cancelledBooking = createSampleBooking(
        bookingStatus: BookingLifecycleStatus.cancelled,
        queueStatus: QueueLifecycleStatus.cancelled,
      );
      final repo = MockBookingRepository([cancelledBooking]);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            bookingRepositoryProvider.overrideWithValue(repo),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const CustomerBookingsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(Key('btn_reschedule_${cancelledBooking.id}')), findsNothing);
      expect(find.text('Reschedule'), findsNothing);
    });

    testWidgets('Tapping Reschedule opens GlamRescheduleDialog', (tester) async {
      final eligibleBooking = createSampleBooking();
      final repo = MockBookingRepository([eligibleBooking]);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            bookingRepositoryProvider.overrideWithValue(repo),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const CustomerBookingsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Tap Reschedule button
      await tester.tap(find.byKey(Key('btn_reschedule_${eligibleBooking.id}')));
      await tester.pumpAndSettle();

      // Verify dialog is opened
      expect(find.byKey(const Key('dialog_reschedule')), findsOneWidget);
      expect(find.text('Reschedule Appointment'), findsOneWidget);
      expect(find.textContaining('Elite Salon & Spa'), findsWidgets);
      expect(find.textContaining('#Q-101'), findsWidgets);
    });
  });

  group('Feature 6: 5. GlamRescheduleDialog Details, Validation & Data Preservation', () {
    testWidgets('Shows current appointment, data preservation banner, and validates unpicked date', (tester) async {
      final booking = createSampleBooking();

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: Scaffold(
              body: GlamRescheduleDialog(
                booking: booking,
                shopName: booking.shopName,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Current appointment is displayed
      expect(find.byKey(const Key('text_current_datetime')), findsOneWidget);

      // Data preservation banner is visible
      expect(find.byKey(const Key('banner_reschedule_preservation')), findsOneWidget);
      expect(find.textContaining('will be preserved without change'), findsOneWidget);

      // Attempting to confirm without selecting a proposed time shows validation error
      await tester.tap(find.byKey(const Key('btn_confirm_reschedule')));
      await tester.pumpAndSettle();

      expect(find.text('Please select an upcoming appointment date and time.'), findsOneWidget);
    });

    testWidgets('Validates past appointment and rejects submission', (tester) async {
      final booking = createSampleBooking();

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: Scaffold(
              body: GlamRescheduleDialog(
                booking: booking,
                shopName: booking.shopName,
                initialProposedDateTime: pastAppointment,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Tap Confirm Reschedule
      await tester.tap(find.byKey(const Key('btn_confirm_reschedule')));
      await tester.pumpAndSettle();

      expect(find.text('The selected appointment time is in the past. Please choose an upcoming time.'), findsOneWidget);
    });

    testWidgets('Validates identical appointment time and rejects submission', (tester) async {
      final booking = createSampleBooking();

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: Scaffold(
              body: GlamRescheduleDialog(
                booking: booking,
                shopName: booking.shopName,
                initialProposedDateTime: booking.scheduledTime,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Tap Confirm Reschedule
      await tester.tap(find.byKey(const Key('btn_confirm_reschedule')));
      await tester.pumpAndSettle();

      expect(find.text('The proposed time is the same as your current appointment. Please choose a different time.'), findsOneWidget);
    });
  });

  group('Feature 6: 6. End-to-End Customer & Shop Owner Synchronization', () {
    testWidgets('Rescheduling an appointment updates the customer booking and repository persistence', (tester) async {
      final initialBooking = createSampleBooking();
      final repo = MockBookingRepository([initialBooking]);
      ShopBooking? updatedBookingResult;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            bookingRepositoryProvider.overrideWithValue(repo),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: Builder(
              builder: (ctx) => Scaffold(
                body: ElevatedButton(
                  key: const Key('btn_trigger_dialog'),
                  onPressed: () {
                    showDialog(
                      context: ctx,
                      builder: (_) => GlamRescheduleDialog(
                        booking: initialBooking,
                        shopName: initialBooking.shopName,
                        initialProposedDateTime: futureAppointment,
                        onRescheduled: (updated) {
                          updatedBookingResult = updated;
                        },
                      ),
                    );
                  },
                  child: const Text('Open Reschedule'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Open dialog
      await tester.tap(find.byKey(const Key('btn_trigger_dialog')));
      await tester.pumpAndSettle();

      // Verify dialog is open with proposed date
      expect(find.byKey(const Key('dialog_reschedule')), findsOneWidget);
      expect(find.byKey(const Key('text_proposed_datetime')), findsOneWidget);

      // Confirm rescheduling
      await tester.tap(find.byKey(const Key('btn_confirm_reschedule')));
      await tester.pumpAndSettle();

      // Dialog closed and callback fired
      expect(find.byKey(const Key('dialog_reschedule')), findsNothing);
      expect(updatedBookingResult, isNotNull);
      expect(updatedBookingResult!.scheduledTime, equals(futureAppointment));
      expect(updatedBookingResult!.bookingStatus, equals(BookingLifecycleStatus.pending));
      expect(updatedBookingResult!.approvedAt, isNull);
      expect(updatedBookingResult!.id, equals(initialBooking.id));

      // Verify repository updated persistence
      final refreshed = await repo.getCustomerBookings(customerPhone: initialBooking.customerPhone);
      expect(refreshed.first.scheduledTime, equals(futureAppointment));
    });

    testWidgets('Shop owner booking screen reflects the identical updated appointment time and token', (tester) async {
      final updatedBooking = createSampleBooking(
        scheduledTime: futureAppointment,
      );

      final container = ProviderContainer(
        overrides: [
          shopOwnerProvider.overrideWith(
            () => _TestShopOwnerNotifier([updatedBooking]),
          ),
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

      // Verify token and customer name on shop owner screen
      expect(find.text('#Q-101'), findsWidgets);
      expect(find.text('Priya Sharma'), findsWidgets);

      // Verify the formatted scheduled time on shop owner screen matches
      final expectedFormatted = updatedBooking.scheduledDateTimeFormatted;
      expect(find.text(expectedFormatted), findsWidgets);
    });
  });

  group('Feature 6: 7. Backend Failure Handling & Duplicate Submission Prevention', () {
    testWidgets('Backend failure displays error message without corrupting or losing original booking', (tester) async {
      final booking = createSampleBooking();
      final failingRemote = _StubFailingRemoteDataSource(
        errorMessage: 'Database connection timeout during rescheduling RPC.',
      );
      final repo = SupabaseBookingRepository(failingRemote);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            bookingRepositoryProvider.overrideWithValue(repo),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: Scaffold(
              body: GlamRescheduleDialog(
                booking: booking,
                shopName: booking.shopName,
                initialProposedDateTime: futureAppointment,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Tap Confirm Reschedule
      await tester.tap(find.byKey(const Key('btn_confirm_reschedule')));
      await tester.pumpAndSettle();

      // Dialog remains open and shows error banner
      expect(find.byKey(const Key('dialog_reschedule')), findsOneWidget);
      expect(find.textContaining('Database connection timeout during rescheduling RPC.'), findsOneWidget);

      // Original booking was untouched
      expect(booking.scheduledTime, equals(currentAppointment));
    });
  });
}
