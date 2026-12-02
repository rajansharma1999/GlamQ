import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:glamq/core/errors/app_exceptions.dart';
import 'package:glamq/core/errors/failure.dart';
import 'package:glamq/features/booking/data/datasources/booking_remote_data_source.dart';
import 'package:glamq/features/booking/data/repositories/mock_booking_repository.dart';
import 'package:glamq/features/booking/data/repositories/supabase_booking_repository.dart';
import 'package:glamq/features/shop_owner/domain/models/shop_booking.dart';
import 'package:glamq/features/shop_owner/presentation/providers/shop_owner_provider.dart';

// ---------------------------------------------------------------------------
// Test Doubles: Fake Supabase Client & Postgrest Builder
// ---------------------------------------------------------------------------

class FakePostgrestFilterBuilder<T> extends Fake
    implements PostgrestFilterBuilder<T>, Future<T> {
  final dynamic _result;
  FakePostgrestFilterBuilder(this._result);

  @override
  Future<R> then<R>(FutureOr<R> Function(T value) onValue,
      {Function? onError}) {
    return Future<T>.value(_result as T).then(onValue, onError: onError);
  }

  @override
  Future<T> catchError(Function onError,
      {bool Function(Object error)? test}) {
    return Future<T>.value(_result as T).catchError(onError, test: test);
  }

  @override
  Future<T> whenComplete(FutureOr<void> Function() action) {
    return Future<T>.value(_result as T).whenComplete(action);
  }

  @override
  Stream<T> asStream() => Future<T>.value(_result as T).asStream();

  @override
  Future<T> timeout(Duration timeLimit,
      {FutureOr<T> Function()? onTimeout}) {
    return Future<T>.value(_result as T).timeout(timeLimit, onTimeout: onTimeout);
  }
}

class FakeSupabaseClient extends Fake implements SupabaseClient {
  String? recordedRpcName;
  Map<String, dynamic>? recordedParams;
  dynamic responseData;
  Object? errorToThrow;

  @override
  PostgrestFilterBuilder<T> rpc<T>(
    String fn, {
    Map<String, dynamic>? params,
    dynamic get,
  }) {
    recordedRpcName = fn;
    recordedParams = params;
    if (errorToThrow != null) {
      throw errorToThrow!;
    }
    return FakePostgrestFilterBuilder<T>(responseData);
  }
}

// ---------------------------------------------------------------------------
// Test Doubles: Failing & Spy BookingRemoteDataSource
// ---------------------------------------------------------------------------

class SpyBookingRemoteDataSource implements BookingRemoteDataSource {
  String? lastAction;
  String? lastBookingId;
  ShopBooking? returnBooking;
  bool shouldThrow = false;
  String? errorMessage;

  @override
  Future<ShopBooking> checkInBooking({required String bookingId}) async {
    lastAction = 'checkIn';
    lastBookingId = bookingId;
    if (shouldThrow) throw ServerException(message: errorMessage ?? 'Failed');
    return returnBooking!;
  }

  @override
  Future<ShopBooking> startService({required String bookingId}) async {
    lastAction = 'startService';
    lastBookingId = bookingId;
    if (shouldThrow) throw ServerException(message: errorMessage ?? 'Failed');
    return returnBooking!;
  }

  @override
  Future<ShopBooking> completeService({required String bookingId}) async {
    lastAction = 'completeService';
    lastBookingId = bookingId;
    if (shouldThrow) throw ServerException(message: errorMessage ?? 'Failed');
    return returnBooking!;
  }

  @override
  Future<ShopBooking> acceptBooking({required String bookingId}) async {
    lastAction = 'acceptBooking';
    lastBookingId = bookingId;
    if (shouldThrow) throw ServerException(message: errorMessage ?? 'Failed');
    return returnBooking!;
  }

  @override
  Future<ShopBooking> updateBookingStatus({
    required String bookingId,
    required BookingLifecycleStatus status,
    required BookingCancellationParty cancelledBy,
    String? cancellationReason,
    int? cancellationFeePaise,
  }) async {
    lastAction = 'cancel';
    lastBookingId = bookingId;
    if (shouldThrow) throw ServerException(message: errorMessage ?? 'Failed');
    return returnBooking!;
  }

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
  }) async =>
      throw UnimplementedError();

  @override
  Future<List<ShopBooking>> fetchCustomerBookings({
    required String customerPhone,
    String? customerId,
  }) async =>
      [];

  @override
  Future<List<ShopBooking>> fetchShopBookings({required String shopId}) async =>
      [];

  @override
  Future<ShopBooking> rescheduleBooking({
    required String bookingId,
    required DateTime newScheduledTime,
  }) async {
    lastAction = 'reschedule';
    lastBookingId = bookingId;
    if (shouldThrow) throw ServerException(message: errorMessage ?? 'Failed');
    return returnBooking ??
        ShopBooking(
          id: bookingId,
          token: '#Q-01',
          customerName: 'Customer',
          customerPhone: '+91 98765 00001',
          serviceName: 'Service',
          serviceDurationMinutes: 30,
          stylistName: 'Stylist',
          scheduledTime: newScheduledTime,
          bookingStatus: BookingLifecycleStatus.confirmed,
          queueStatus: QueueLifecycleStatus.notCheckedIn,
          originalPricePaise: 50000,
          finalPricePaise: 50000,
        );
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
    lastAction = 'blockSlot';
    if (shouldThrow) throw ServerException(message: errorMessage ?? 'Failed');
    return {'id': 'mock-block-1'};
  }

  @override
  Future<void> unblockShopTimeSlot({
    required String shopId,
    String? slotId,
    DateTime? startTime,
  }) async {
    lastAction = 'unblockSlot';
    if (shouldThrow) throw ServerException(message: errorMessage ?? 'Failed');
  }

  @override
  Future<List<Map<String, dynamic>>> fetchShopBlockedIntervals({
    required String shopId,
    DateTime? startDate,
    DateTime? endDate,
  }) async => [];
}

// ---------------------------------------------------------------------------
// Helpers
// ---------------------------------------------------------------------------

Map<String, dynamic> sampleBookingRpcPayload({
  String bookingId = 'bk-test-1',
  String shopId = 'shop-1',
  String token = '#Q-10',
  String bookingStatus = 'confirmed',
  String queueStatus = 'waiting',
  String paymentStatus = 'collected',
  int finalPricePaise = 45000,
}) {
  return {
    'booking': {
      'id': bookingId,
      'shop_id': shopId,
      'shop_name': 'Urban Gents',
      'shop_address': '100ft Road',
      'customer_id': 'cust-1',
      'customer_name': 'Ramesh Kumar',
      'customer_phone': '+91 98765 43210',
      'queue_token': token,
      'booking_status': bookingStatus,
      'queue_status': queueStatus,
      'scheduled_time': '2026-10-15T10:00:00.000Z',
      'created_at': '2026-10-12T10:00:00.000Z',
      'payment_method': 'directToShop',
      'payment_status': paymentStatus,
      'original_price_paise': 45000,
      'final_price_paise': finalPricePaise,
      'service_duration_minutes': 45,
      'stylist_name': 'Master Stylist',
    },
    'items': [
      {
        'service_id': 's1',
        'service_name': 'Haircut & Styling',
        'price_paise': 45000,
        'duration_minutes': 45,
      }
    ],
  };
}

ShopBooking createTestBooking({
  required String id,
  required String token,
  BookingLifecycleStatus bookingStatus = BookingLifecycleStatus.confirmed,
  QueueLifecycleStatus queueStatus = QueueLifecycleStatus.notCheckedIn,
  PaymentCollectionMethod paymentMethod = PaymentCollectionMethod.directToShop,
  PaymentSettlementStatus paymentStatus = PaymentSettlementStatus.pending,
  int pricePaise = 50000,
}) {
  return ShopBooking(
    id: id,
    shopId: 'shop-urban',
    shopName: 'Urban Gents Barber',
    customerName: 'Test Customer',
    customerPhone: '+91 98765 00000',
    serviceName: 'Haircut',
    stylistName: 'Ramesh (Owner)',
    token: token,
    bookingStatus: bookingStatus,
    queueStatus: queueStatus,
    paymentMethod: paymentMethod,
    paymentStatus: paymentStatus,
    scheduledTime: DateTime(2026, 10, 15, 14, 0),
    items: [
      BookingServiceItem(
        serviceId: 's1',
        serviceName: 'Haircut',
        pricePaise: pricePaise,
        durationMinutes: 30,
      ),
    ],
    originalPricePaise: pricePaise,
    finalPricePaise: pricePaise,
    serviceDurationMinutes: 30,
  );
}

// ---------------------------------------------------------------------------
// Test Suite
// ---------------------------------------------------------------------------

void main() {
  group('Shop Owner Persistence — Remote Data Source RPCs', () {
    late FakeSupabaseClient fakeClient;
    late SupabaseBookingRemoteDataSource dataSource;

    setUp(() {
      fakeClient = FakeSupabaseClient();
      dataSource = SupabaseBookingRemoteDataSource(fakeClient);
    });

    test('checkInBooking invokes check_in_queue_booking RPC with correct parameter', () async {
      fakeClient.responseData = sampleBookingRpcPayload(
        bookingId: 'bk-checkin-1',
        queueStatus: 'waiting',
      );

      final result = await dataSource.checkInBooking(bookingId: 'bk-checkin-1');

      expect(fakeClient.recordedRpcName, equals('check_in_queue_booking'));
      expect(fakeClient.recordedParams, equals({'p_booking_id': 'bk-checkin-1'}));
      expect(result.id, equals('bk-checkin-1'));
      expect(result.queueStatus, equals(QueueLifecycleStatus.waiting));
    });

    test('startService invokes start_queue_service RPC with correct parameter', () async {
      fakeClient.responseData = sampleBookingRpcPayload(
        bookingId: 'bk-start-1',
        queueStatus: 'inService',
      );

      final result = await dataSource.startService(bookingId: 'bk-start-1');

      expect(fakeClient.recordedRpcName, equals('start_queue_service'));
      expect(fakeClient.recordedParams, equals({'p_booking_id': 'bk-start-1'}));
      expect(result.id, equals('bk-start-1'));
      expect(result.queueStatus, equals(QueueLifecycleStatus.inService));
    });

    test('completeService invokes complete_queue_service RPC with correct parameter', () async {
      fakeClient.responseData = sampleBookingRpcPayload(
        bookingId: 'bk-comp-1',
        bookingStatus: 'completed',
        queueStatus: 'completed',
        paymentStatus: 'collected',
      );

      final result = await dataSource.completeService(bookingId: 'bk-comp-1');

      expect(fakeClient.recordedRpcName, equals('complete_queue_service'));
      expect(fakeClient.recordedParams, equals({'p_booking_id': 'bk-comp-1'}));
      expect(result.id, equals('bk-comp-1'));
      expect(result.bookingStatus, equals(BookingLifecycleStatus.completed));
      expect(result.queueStatus, equals(QueueLifecycleStatus.completed));
      expect(result.paymentStatus, equals(PaymentSettlementStatus.collected));
    });

    test('acceptBooking invokes accept_shop_booking RPC with correct parameter', () async {
      fakeClient.responseData = sampleBookingRpcPayload(
        bookingId: 'bk-acc-1',
        bookingStatus: 'confirmed',
        queueStatus: 'notCheckedIn',
      );

      final result = await dataSource.acceptBooking(bookingId: 'bk-acc-1');

      expect(fakeClient.recordedRpcName, equals('accept_shop_booking'));
      expect(fakeClient.recordedParams, equals({'p_booking_id': 'bk-acc-1'}));
      expect(result.id, equals('bk-acc-1'));
      expect(result.bookingStatus, equals(BookingLifecycleStatus.confirmed));
      expect(result.queueStatus, equals(QueueLifecycleStatus.notCheckedIn));
    });

    test('updateBookingStatus with cancellation invokes cancel_shop_booking RPC', () async {
      fakeClient.responseData = sampleBookingRpcPayload(
        bookingId: 'bk-can-1',
        bookingStatus: 'cancelled',
        queueStatus: 'cancelled',
      );

      final result = await dataSource.updateBookingStatus(
        bookingId: 'bk-can-1',
        status: BookingLifecycleStatus.cancelled,
        cancelledBy: BookingCancellationParty.shopOwner,
        cancellationReason: 'Emergency maintenance',
      );

      expect(fakeClient.recordedRpcName, equals('cancel_shop_booking'));
      expect(fakeClient.recordedParams, equals({
        'p_booking_id': 'bk-can-1',
        'p_reason': 'Emergency maintenance',
      }));
      expect(result.bookingStatus, equals(BookingLifecycleStatus.cancelled));
    });

    test('RPC throws ServerException when database returns an error', () async {
      fakeClient.errorToThrow = const PostgrestException(
        message: 'Only the shop owner can check in bookings',
        code: '42501',
      );

      expect(
        () => dataSource.checkInBooking(bookingId: 'bk-unauthorized'),
        throwsA(isA<ServerException>().having(
          (e) => e.message,
          'message',
          contains('Only the shop owner can check in bookings'),
        )),
      );
    });

    test('RPC throws ServerException when response payload is malformed', () async {
      fakeClient.responseData = null;

      expect(
        () => dataSource.startService(bookingId: 'bk-null-resp'),
        throwsA(isA<ServerException>().having(
          (e) => e.message,
          'message',
          contains('Invalid response from booking RPC'),
        )),
      );
    });
  });

  group('Shop Owner Persistence — Mock Repository Lifecycle Transitions', () {
    test('Check in: notCheckedIn -> waiting', () async {
      final booking = createTestBooking(
        id: 'bk-1',
        token: '#Q-1',
        bookingStatus: BookingLifecycleStatus.confirmed,
        queueStatus: QueueLifecycleStatus.notCheckedIn,
      );
      final repo = MockBookingRepository([booking]);

      final updated = await repo.checkInCustomer('bk-1');
      expect(updated.queueStatus, equals(QueueLifecycleStatus.waiting));
      expect(updated.bookingStatus, equals(BookingLifecycleStatus.confirmed));
    });

    test('Start service: waiting -> inService', () async {
      final booking = createTestBooking(
        id: 'bk-2',
        token: '#Q-2',
        bookingStatus: BookingLifecycleStatus.confirmed,
        queueStatus: QueueLifecycleStatus.waiting,
      );
      final repo = MockBookingRepository([booking]);

      final updated = await repo.startService('bk-2');
      expect(updated.queueStatus, equals(QueueLifecycleStatus.inService));
      expect(updated.serviceStartTime, isNotNull);
    });

    test('Complete service: inService -> completed & collects directToShop payment', () async {
      final booking = createTestBooking(
        id: 'bk-3',
        token: '#Q-3',
        bookingStatus: BookingLifecycleStatus.confirmed,
        queueStatus: QueueLifecycleStatus.inService,
        paymentMethod: PaymentCollectionMethod.directToShop,
        paymentStatus: PaymentSettlementStatus.pending,
      );
      final repo = MockBookingRepository([booking]);

      final updated = await repo.completeService('bk-3');
      expect(updated.bookingStatus, equals(BookingLifecycleStatus.completed));
      expect(updated.queueStatus, equals(QueueLifecycleStatus.completed));
      expect(updated.serviceEndTime, isNotNull);
      expect(updated.paymentStatus, equals(PaymentSettlementStatus.collected));
    });

    test('Accept booking: pending -> confirmed with assigned token', () async {
      final booking = createTestBooking(
        id: 'bk-4',
        token: '#Q-0',
        bookingStatus: BookingLifecycleStatus.pending,
        queueStatus: QueueLifecycleStatus.notCheckedIn,
      );
      final repo = MockBookingRepository([booking]);

      final updated = await repo.acceptBooking('bk-4');
      expect(updated.bookingStatus, equals(BookingLifecycleStatus.confirmed));
      expect(updated.queueStatus, equals(QueueLifecycleStatus.notCheckedIn));
    });

    test('Invalid transition: starting service before check-in throws ServerFailure', () async {
      final booking = createTestBooking(
        id: 'bk-5',
        token: '#Q-5',
        bookingStatus: BookingLifecycleStatus.confirmed,
        queueStatus: QueueLifecycleStatus.notCheckedIn,
      );
      final repo = MockBookingRepository([booking]);

      expect(
        () => repo.startService('bk-5'),
        throwsA(isA<ServerFailure>().having(
          (f) => f.message,
          'message',
          contains('waiting'),
        )),
      );
    });

    test('Invalid transition: completing service when customer is not in service throws ServerFailure', () async {
      final booking = createTestBooking(
        id: 'bk-6',
        token: '#Q-6',
        bookingStatus: BookingLifecycleStatus.confirmed,
        queueStatus: QueueLifecycleStatus.waiting,
      );
      final repo = MockBookingRepository([booking]);

      expect(
        () => repo.completeService('bk-6'),
        throwsA(isA<ServerFailure>().having(
          (f) => f.message,
          'message',
          contains('service must be in progress'),
        )),
      );
    });

    test('Shop bookings isolation: getShopBookings filters strictly by shopId', () async {
      final b1 = createTestBooking(id: 'b-shopA-1', token: '#Q-1').copyWith(shopId: 'shop-A');
      final b2 = createTestBooking(id: 'b-shopB-1', token: '#Q-2').copyWith(shopId: 'shop-B');
      final repo = MockBookingRepository([b1, b2]);

      final shopABookings = await repo.getShopBookings(shopId: 'shop-A');
      expect(shopABookings.length, equals(1));
      expect(shopABookings.first.id, equals('b-shopA-1'));

      final shopBBookings = await repo.getShopBookings(shopId: 'shop-B');
      expect(shopBBookings.length, equals(1));
      expect(shopBBookings.first.id, equals('b-shopB-1'));
    });
  });

  group('Shop Owner Persistence — Supabase Booking Repository Delegation', () {
    late SpyBookingRemoteDataSource spyDataSource;
    late SupabaseBookingRepository supabaseRepo;

    setUp(() {
      spyDataSource = SpyBookingRemoteDataSource();
      supabaseRepo = SupabaseBookingRepository(spyDataSource);
    });

    test('checkInCustomer delegates to checkInBooking and returns updated booking', () async {
      spyDataSource.returnBooking = createTestBooking(
        id: 'bk-del-1',
        token: '#Q-1',
        queueStatus: QueueLifecycleStatus.waiting,
      );

      final result = await supabaseRepo.checkInCustomer('bk-del-1');
      expect(spyDataSource.lastAction, equals('checkIn'));
      expect(spyDataSource.lastBookingId, equals('bk-del-1'));
      expect(result.queueStatus, equals(QueueLifecycleStatus.waiting));
    });

    test('startService delegates to remoteDataSource.startService', () async {
      spyDataSource.returnBooking = createTestBooking(
        id: 'bk-del-2',
        token: '#Q-2',
        queueStatus: QueueLifecycleStatus.inService,
      );

      final result = await supabaseRepo.startService('bk-del-2');
      expect(spyDataSource.lastAction, equals('startService'));
      expect(spyDataSource.lastBookingId, equals('bk-del-2'));
      expect(result.queueStatus, equals(QueueLifecycleStatus.inService));
    });

    test('completeService delegates to remoteDataSource.completeService', () async {
      spyDataSource.returnBooking = createTestBooking(
        id: 'bk-del-3',
        token: '#Q-3',
        bookingStatus: BookingLifecycleStatus.completed,
        queueStatus: QueueLifecycleStatus.completed,
      );

      final result = await supabaseRepo.completeService('bk-del-3');
      expect(spyDataSource.lastAction, equals('completeService'));
      expect(spyDataSource.lastBookingId, equals('bk-del-3'));
      expect(result.bookingStatus, equals(BookingLifecycleStatus.completed));
    });

    test('acceptBooking delegates to remoteDataSource.acceptBooking', () async {
      spyDataSource.returnBooking = createTestBooking(
        id: 'bk-del-4',
        token: '#Q-4',
        bookingStatus: BookingLifecycleStatus.confirmed,
      );

      final result = await supabaseRepo.acceptBooking('bk-del-4');
      expect(spyDataSource.lastAction, equals('acceptBooking'));
      expect(spyDataSource.lastBookingId, equals('bk-del-4'));
      expect(result.bookingStatus, equals(BookingLifecycleStatus.confirmed));
    });

    test('SupabaseBookingRepository wraps remote exceptions as ServerFailure', () async {
      spyDataSource.shouldThrow = true;
      spyDataSource.errorMessage = 'Network connection dropped';

      expect(
        () => supabaseRepo.startService('bk-fail'),
        throwsA(isA<ServerFailure>().having(
          (f) => f.message,
          'message',
          contains('Network connection dropped'),
        )),
      );
    });
  });

  group('Shop Owner Persistence — Provider State Management & Isolation', () {
    test('Successful checkInCustomer updates provider state reactively', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final notifier = container.read(shopOwnerProvider.notifier);
      // 'conf-3' in demo data is confirmed and not checked in
      final before = container.read(shopOwnerProvider).bookings.firstWhere((b) => b.id == 'conf-3');
      expect(before.queueStatus, equals(QueueLifecycleStatus.notCheckedIn));

      final success = await notifier.checkInCustomer('conf-3');
      expect(success, isTrue);

      final after = container.read(shopOwnerProvider).bookings.firstWhere((b) => b.id == 'conf-3');
      expect(after.queueStatus, equals(QueueLifecycleStatus.waiting));
      expect(container.read(shopOwnerProvider).errorMessage, isNull);
      expect(container.read(shopOwnerProvider).isLoading, isFalse);
    });

    test('Successful startService updates provider state and waiting/inService counts', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final notifier = container.read(shopOwnerProvider.notifier);
      final initialWaiting = container.read(shopOwnerProvider).bookings.where((b) => b.queueStatus == QueueLifecycleStatus.waiting).length;
      final initialInService = container.read(shopOwnerProvider).inServiceCount;

      // 'conf-1' in demo data is waiting in queue
      final success = await notifier.startService('conf-1');
      expect(success, isTrue);

      final state = container.read(shopOwnerProvider);
      expect(state.inServiceCount, equals(initialInService + 1));
      final newWaiting = state.bookings.where((b) => b.queueStatus == QueueLifecycleStatus.waiting).length;
      expect(newWaiting, equals(initialWaiting - 1));
      final booking = state.bookings.firstWhere((b) => b.id == 'conf-1');
      expect(booking.queueStatus, equals(QueueLifecycleStatus.inService));
    });

    test('Successful completeService reconciles financial metrics and completed count', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final notifier = container.read(shopOwnerProvider.notifier);
      final initialCompleted = container.read(shopOwnerProvider).completedTodayCount;
      final initialRevenue = container.read(shopOwnerProvider).earningsSummary.grossCompletedRevenuePaise;

      // 'active-1' in demo data is in service with ₹750 price
      final success = await notifier.completeService('active-1');
      expect(success, isTrue);

      final state = container.read(shopOwnerProvider);
      expect(state.completedTodayCount, equals(initialCompleted + 1));
      expect(state.earningsSummary.grossCompletedRevenuePaise, equals(initialRevenue + 75000));
      final booking = state.bookings.firstWhere((b) => b.id == 'active-1');
      expect(booking.bookingStatus, equals(BookingLifecycleStatus.completed));
      expect(booking.queueStatus, equals(QueueLifecycleStatus.completed));
    });

    test('Failed operation preserves existing state and populates errorMessage', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final notifier = container.read(shopOwnerProvider.notifier);
      final stateBefore = container.read(shopOwnerProvider);

      // Attempting to complete a booking that does not exist or is not in service
      final success = await notifier.completeService('non-existent-booking-id');
      expect(success, isFalse);

      final stateAfter = container.read(shopOwnerProvider);
      expect(stateAfter.errorMessage, isNotNull);
      expect(stateAfter.bookings.length, equals(stateBefore.bookings.length));
      expect(stateAfter.completedTodayCount, equals(stateBefore.completedTodayCount));
      expect(stateAfter.isLoading, isFalse);
    });

    test('refreshBookings reloads state and resets errorMessage', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final notifier = container.read(shopOwnerProvider.notifier);

      // Cause an error
      await notifier.completeService('invalid-id');
      expect(container.read(shopOwnerProvider).errorMessage, isNotNull);

      // Refresh
      await notifier.refreshBookings();
      expect(container.read(shopOwnerProvider).errorMessage, isNull);
      expect(container.read(shopOwnerProvider).bookings, isNotEmpty);
    });

    test('Independent containers isolate shop owner state without cross-session leakage', () {
      final containerA = ProviderContainer();
      final containerB = ProviderContainer();
      addTearDown(containerA.dispose);
      addTearDown(containerB.dispose);

      final stateA = containerA.read(shopOwnerProvider);
      final stateB = containerB.read(shopOwnerProvider);

      // Both start with independent state objects
      expect(identical(stateA, stateB), isFalse);
      expect(stateA.bookings.length, equals(stateB.bookings.length));
    });
  });
}
