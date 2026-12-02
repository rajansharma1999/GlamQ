import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glamq/app/theme/app_theme.dart';
import 'package:glamq/core/errors/failure.dart';
import 'package:glamq/features/booking/data/repositories/mock_booking_repository.dart';
import 'package:glamq/features/booking/presentation/providers/booking_repository_provider.dart';
import 'package:glamq/features/shop_owner/domain/models/shop_booking.dart';
import 'package:glamq/features/shop_owner/domain/models/shop_schedule.dart';
import 'package:glamq/features/shop_owner/presentation/providers/shop_owner_provider.dart';
import 'package:glamq/features/shop_owner/presentation/screens/shop_owner_slots_screen.dart';

void main() {
  group('Item 7: Shop-Owner Slot Management & Blocking Integration', () {
    test('1. MockBookingRepository blocks customer booking when requested time overlaps with blocked slot', () async {
      final repo = MockBookingRepository();
      final shopId = 'shop-1';
      final blockTime = DateTime.now().add(const Duration(days: 1, hours: 2));

      // Salon owner blocks 2:00 PM - 2:45 PM for equipment maintenance
      await repo.blockTimeSlot(
        shopId: shopId,
        slot: BlockedTimeSlot(
          id: 'block-maint-1',
          startTime: blockTime,
          durationMinutes: 45,
          reason: 'Equipment Maintenance',
        ),
      );

      final blockedSlots = await repo.getBlockedTimeSlots(shopId: shopId);
      expect(blockedSlots.length, equals(1));
      expect(blockedSlots.first.reason, equals('Equipment Maintenance'));

      // Customer attempts to book during the blocked interval (2:15 PM - 2:45 PM) -> MUST FAIL
      expect(
        () => repo.createBooking(
          shopId: shopId,
          shopName: 'Urban Salon',
          customerName: 'Customer Test',
          customerPhone: '+919999900001',
          items: const [
            BookingServiceItem(
              serviceId: 'srv-haircut',
              serviceName: 'Hair Cut',
              pricePaise: 35000,
              durationMinutes: 30,
              category: 'Hair',
            ),
          ],
          scheduledTime: blockTime.add(const Duration(minutes: 15)),
          paymentMethod: PaymentCollectionMethod.directToShop,
        ),
        throwsA(
          predicate((e) =>
              e is ServerFailure &&
              e.message.contains('Selected slot is blocked by the salon: Equipment Maintenance')),
        ),
      );
    });

    test('2. MockBookingRepository unblocking restores customer booking availability', () async {
      final repo = MockBookingRepository();
      final shopId = 'shop-1';
      final blockTime = DateTime.now().add(const Duration(days: 1, hours: 4));

      // Salon owner blocks slot
      await repo.blockTimeSlot(
        shopId: shopId,
        slot: BlockedTimeSlot(
          id: 'block-temp-1',
          startTime: blockTime,
          durationMinutes: 30,
          reason: 'Cleaning & Sanitation',
        ),
      );

      // Customer booking fails while blocked
      expect(
        () => repo.createBooking(
          shopId: shopId,
          shopName: 'Urban Salon',
          customerName: 'Customer Test',
          customerPhone: '+919999900001',
          items: const [
            BookingServiceItem(
              serviceId: 'srv-haircut',
              serviceName: 'Hair Cut',
              pricePaise: 35000,
              durationMinutes: 30,
              category: 'Hair',
            ),
          ],
          scheduledTime: blockTime,
          paymentMethod: PaymentCollectionMethod.directToShop,
        ),
        throwsA(isA<ServerFailure>()),
      );

      // Salon owner unblocks slot
      await repo.unblockTimeSlot(shopId: shopId, slotId: 'block-temp-1');
      final remaining = await repo.getBlockedTimeSlots(shopId: shopId);
      expect(remaining.isEmpty, isTrue);

      // Customer booking immediately succeeds after unblock
      final booking = await repo.createBooking(
        shopId: shopId,
        shopName: 'Urban Salon',
        customerName: 'Customer Test',
        customerPhone: '+919999900001',
        items: const [
          BookingServiceItem(
            serviceId: 'srv-haircut',
            serviceName: 'Hair Cut',
            pricePaise: 35000,
            durationMinutes: 30,
            category: 'Hair',
          ),
        ],
        scheduledTime: blockTime,
        paymentMethod: PaymentCollectionMethod.directToShop,
      );
      expect(booking.id, isNotEmpty);
      expect(booking.bookingStatus, equals(BookingLifecycleStatus.confirmed));
    });

    test('3. MockBookingRepository prevents customer rescheduling into blocked slot', () async {
      final repo = MockBookingRepository();
      final shopId = 'shop-1';
      final originalTime = DateTime.now().add(const Duration(days: 2, hours: 2));
      final blockedTargetTime = DateTime.now().add(const Duration(days: 2, hours: 5));

      // Create initial eligible booking
      final booking = await repo.createBooking(
        shopId: shopId,
        shopName: 'Urban Salon',
        customerName: 'Customer Test',
        customerPhone: '+919999900001',
        items: const [
          BookingServiceItem(
            serviceId: 'srv-spa',
            serviceName: 'Head Massage',
            pricePaise: 40000,
            durationMinutes: 45,
            category: 'SPA',
          ),
        ],
        scheduledTime: originalTime,
        paymentMethod: PaymentCollectionMethod.directToShop,
      );

      // Salon owner blocks the target afternoon slot
      await repo.blockTimeSlot(
        shopId: shopId,
        slot: BlockedTimeSlot(
          id: 'block-afternoon-rush',
          startTime: blockedTargetTime,
          durationMinutes: 60,
          reason: 'Walk-in Surge',
        ),
      );

      // Rescheduling into blocked period fails with clear error
      expect(
        () => repo.rescheduleBooking(
          bookingId: booking.id,
          newScheduledTime: blockedTargetTime.add(const Duration(minutes: 15)),
        ),
        throwsA(
          predicate((e) =>
              e is ServerFailure &&
              e.message.contains('Selected slot is blocked by the salon: Walk-in Surge')),
        ),
      );
    });

    testWidgets('4. ShopOwnerNotifier toggleBlockSlot synchronizes state and repository', (tester) async {
      final repo = MockBookingRepository();
      final container = ProviderContainer(
        overrides: [
          bookingRepositoryProvider.overrideWithValue(repo),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(shopOwnerProvider.notifier);
      final now = DateTime.now();
      final blockSlotTime = DateTime(now.year, now.month, now.day, 16, 0); // 4:00 PM

      // 1. Block slot via notifier
      final blockResult = await notifier.toggleBlockSlot(blockSlotTime, 30, reason: 'Staff Meeting');
      expect(blockResult, isTrue);

      final state = container.read(shopOwnerProvider);
      expect(state.blockedSlots.length, equals(1));
      expect(state.blockedSlots.first.reason, equals('Staff Meeting'));

      final repoBlocked = await repo.getBlockedTimeSlots(shopId: 'shop-1');
      expect(repoBlocked.length, equals(1));
      expect(repoBlocked.first.reason, equals('Staff Meeting'));

      // 2. Unblock slot via notifier
      final unblockResult = await notifier.toggleBlockSlot(blockSlotTime, 30);
      expect(unblockResult, isTrue);

      final stateAfter = container.read(shopOwnerProvider);
      expect(stateAfter.blockedSlots.isEmpty, isTrue);

      final repoBlockedAfter = await repo.getBlockedTimeSlots(shopId: 'shop-1');
      expect(repoBlockedAfter.isEmpty, isTrue);
    });

    testWidgets('5. ShopOwnerSlotsScreen displays Blocked slot and allows tap to unblock', (tester) async {
      final now = DateTime.now();
      final blockedSlot = BlockedTimeSlot(
        id: 'block-ui-test',
        startTime: DateTime(now.year, now.month, now.day, 11, 0),
        durationMinutes: 30,
        reason: 'Equipment Maintenance',
      );

      final stateWithBlock = ShopOwnerState(
        bookings: const [],
        staffMembers: const [],
        serviceConfigs: const [],
        blockedSlots: [blockedSlot],
        platformFeePaise: 800,
        activeShopId: 'shop-1',
        activeShopName: 'Urban Salon',
        timezone: 'Asia/Kolkata',
        timezoneConfirmed: true,
      );

      final container = ProviderContainer(
        overrides: [
          shopOwnerProvider.overrideWith(() => _MockShopOwnerNotifier(stateWithBlock)),
        ],
      );
      addTearDown(container.dispose);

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

      // Verify the slot is displayed with Blocked status and its reason
      expect(find.text('Blocked'), findsWidgets);
      expect(find.text('Blocked Period'), findsOneWidget);
      expect(find.text('Equipment Maintenance'), findsOneWidget);

      // Tap on the blocked slot to open the Unblock dialog
      await tester.tap(find.text('Blocked Period'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Unblock Slot at'), findsOneWidget);
      expect(find.text('This slot will become available for customer bookings and appointments.'), findsOneWidget);
      expect(find.text('Unblock Slot'), findsOneWidget);
    });

    test('6. Multiple blocked intervals on the same date are independently enforced', () async {
      final repo = MockBookingRepository();
      final shopId = 'shop-mult-1';
      final baseDate = DateTime.now().add(const Duration(days: 3));

      final slotMorning = DateTime(baseDate.year, baseDate.month, baseDate.day, 10, 0);
      final slotLunch = DateTime(baseDate.year, baseDate.month, baseDate.day, 13, 0);
      final slotEvening = DateTime(baseDate.year, baseDate.month, baseDate.day, 16, 0);

      await repo.blockTimeSlot(
        shopId: shopId,
        slot: BlockedTimeSlot(
          id: 'blk-morning',
          startTime: slotMorning,
          durationMinutes: 60,
          reason: 'Morning Sanitization',
        ),
      );

      await repo.blockTimeSlot(
        shopId: shopId,
        slot: BlockedTimeSlot(
          id: 'blk-lunch',
          startTime: slotLunch,
          durationMinutes: 60,
          reason: 'Staff Lunch Break',
        ),
      );

      await repo.blockTimeSlot(
        shopId: shopId,
        slot: BlockedTimeSlot(
          id: 'blk-evening',
          startTime: slotEvening,
          durationMinutes: 60,
          reason: 'Deep Cleaning',
        ),
      );

      final blocked = await repo.getBlockedTimeSlots(shopId: shopId);
      expect(blocked.length, equals(3));

      // Attempt to book during morning block (10:15) -> FAIL
      expect(
        () => repo.createBooking(
          shopId: shopId,
          shopName: 'Urban Salon',
          customerName: 'Alice',
          customerPhone: '+919999900001',
          items: const [
            BookingServiceItem(serviceId: 's1', serviceName: 'Trim', pricePaise: 20000, durationMinutes: 30, category: 'Hair'),
          ],
          scheduledTime: slotMorning.add(const Duration(minutes: 15)),
          paymentMethod: PaymentCollectionMethod.directToShop,
        ),
        throwsA(isA<ServerFailure>()),
      );

      // Book between morning and lunch (11:30 AM) -> SUCCESS
      final validMidday = await repo.createBooking(
        shopId: shopId,
        shopName: 'Urban Salon',
        customerName: 'Bob',
        customerPhone: '+919999900002',
        items: const [
          BookingServiceItem(serviceId: 's1', serviceName: 'Trim', pricePaise: 20000, durationMinutes: 30, category: 'Hair'),
        ],
        scheduledTime: slotMorning.add(const Duration(minutes: 90)),
        paymentMethod: PaymentCollectionMethod.directToShop,
      );
      expect(validMidday.id, isNotEmpty);

      // Attempt to book during lunch block (13:15) -> FAIL
      expect(
        () => repo.createBooking(
          shopId: shopId,
          shopName: 'Urban Salon',
          customerName: 'Charlie',
          customerPhone: '+919999900003',
          items: const [
            BookingServiceItem(serviceId: 's1', serviceName: 'Trim', pricePaise: 20000, durationMinutes: 30, category: 'Hair'),
          ],
          scheduledTime: slotLunch.add(const Duration(minutes: 15)),
          paymentMethod: PaymentCollectionMethod.directToShop,
        ),
        throwsA(isA<ServerFailure>()),
      );
    });

    test('7. Duplicate block requests and repeat unblocking behave idempotently', () async {
      final repo = MockBookingRepository();
      final shopId = 'shop-idem-1';
      final blockTime = DateTime.now().add(const Duration(days: 4, hours: 2));

      // 1. Initial block request
      await repo.blockTimeSlot(
        shopId: shopId,
        slot: BlockedTimeSlot(
          id: 'blk-dup-1',
          startTime: blockTime,
          durationMinutes: 45,
          reason: 'Initial Meeting',
        ),
      );

      // 2. Duplicate block request for exact same slot with updated reason
      await repo.blockTimeSlot(
        shopId: shopId,
        slot: BlockedTimeSlot(
          id: 'blk-dup-1',
          startTime: blockTime,
          durationMinutes: 45,
          reason: 'Updated Team Sync',
        ),
      );

      final blocked = await repo.getBlockedTimeSlots(shopId: shopId);
      expect(blocked.length, equals(1));
      expect(blocked.first.reason, equals('Updated Team Sync'));

      // 3. Unblock once
      await repo.unblockTimeSlot(shopId: shopId, slotId: 'blk-dup-1', startTime: blockTime);
      final remaining = await repo.getBlockedTimeSlots(shopId: shopId);
      expect(remaining.isEmpty, isTrue);

      // 4. Repeat unblock does not throw and remains empty
      await repo.unblockTimeSlot(shopId: shopId, slotId: 'blk-dup-1', startTime: blockTime);
      final afterRepeat = await repo.getBlockedTimeSlots(shopId: shopId);
      expect(afterRepeat.isEmpty, isTrue);
    });

    test('8. Pre-existing active customer booking prevents creating an overlapping block', () async {
      final repo = MockBookingRepository();
      final shopId = 'shop-collision-1';
      final appointmentTime = DateTime.now().add(const Duration(days: 2, hours: 3));

      // 1. Customer creates a confirmed booking 3:00 PM - 3:45 PM
      final booking = await repo.createBooking(
        shopId: shopId,
        shopName: 'Urban Salon',
        customerName: 'Diana',
        customerPhone: '+919999900004',
        items: const [
          BookingServiceItem(serviceId: 's1', serviceName: 'Styling', pricePaise: 45000, durationMinutes: 45, category: 'Hair'),
        ],
        scheduledTime: appointmentTime,
        paymentMethod: PaymentCollectionMethod.directToShop,
      );
      expect(booking.bookingStatus, equals(BookingLifecycleStatus.confirmed));

      // 2. Shop owner attempts to block slot overlapping with the appointment (3:15 PM - 4:15 PM) -> REJECTED
      expect(
        () => repo.blockTimeSlot(
          shopId: shopId,
          slot: BlockedTimeSlot(
            id: 'blk-conflict-attempt',
            startTime: appointmentTime.add(const Duration(minutes: 15)),
            durationMinutes: 60,
            reason: 'Emergency Maintenance',
          ),
        ),
        throwsA(
          predicate((e) =>
              e is ServerFailure &&
              e.message.contains('Cannot block time slot: active customer bookings exist in this interval.')),
        ),
      );
    });

    test('9. Full-day closures reject booking creation and rescheduling on that date', () async {
      final repo = MockBookingRepository();
      final shopId = 'shop-closure-1';
      final holidayDate = DateTime.now().add(const Duration(days: 5));
      final regularDate = DateTime.now().add(const Duration(days: 6));

      // Salon marks holidayDate as closed
      repo.setFullDayClosure(shopId, holidayDate, true);
      expect(repo.isDateClosed(shopId, holidayDate), isTrue);

      // Attempt to book on closed date -> FAILS
      expect(
        () => repo.createBooking(
          shopId: shopId,
          shopName: 'Urban Salon',
          customerName: 'Eva',
          customerPhone: '+919999900005',
          items: const [
            BookingServiceItem(serviceId: 's1', serviceName: 'Cut', pricePaise: 30000, durationMinutes: 30, category: 'Hair'),
          ],
          scheduledTime: holidayDate,
          paymentMethod: PaymentCollectionMethod.directToShop,
        ),
        throwsA(
          predicate((e) =>
              e is ServerFailure &&
              e.message.contains('The salon is closed on this date. Please select another date.')),
        ),
      );

      // Book on open date -> SUCCEEDS
      final openBooking = await repo.createBooking(
        shopId: shopId,
        shopName: 'Urban Salon',
        customerName: 'Eva',
        customerPhone: '+919999900005',
        items: const [
          BookingServiceItem(serviceId: 's1', serviceName: 'Cut', pricePaise: 30000, durationMinutes: 30, category: 'Hair'),
        ],
        scheduledTime: regularDate,
        paymentMethod: PaymentCollectionMethod.directToShop,
      );
      expect(openBooking.id, isNotEmpty);

      // Attempt to reschedule to the closed date -> FAILS
      expect(
        () => repo.rescheduleBooking(
          bookingId: openBooking.id,
          newScheduledTime: holidayDate,
        ),
        throwsA(
          predicate((e) =>
              e is ServerFailure &&
              e.message.contains('The salon is closed on this date. Please select another date.')),
        ),
      );
    });

    test('10. Failed remote call updates errorMessage and does not falsely mark slot blocked', () async {
      final failingRepo = _FailingBookingRepository();
      final container = ProviderContainer(
        overrides: [
          bookingRepositoryProvider.overrideWithValue(failingRepo),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(shopOwnerProvider.notifier);
      final testTime = DateTime(2026, 11, 15, 14, 0);

      final result = await notifier.toggleBlockSlot(testTime, 45, reason: 'Test Block');
      expect(result, isFalse);

      final state = container.read(shopOwnerProvider);
      // Blocked slots must remain empty (truthful UI state)
      expect(state.blockedSlots.isEmpty, isTrue);
      // Error message must be populated
      expect(state.errorMessage, equals('Database timeout error: could not block interval.'));
    });
  });
}

class _FailingBookingRepository extends MockBookingRepository {
  @override
  Future<void> blockTimeSlot({
    required String shopId,
    required BlockedTimeSlot slot,
  }) async {
    throw const ServerFailure(message: 'Database timeout error: could not block interval.');
  }

  @override
  Future<void> unblockTimeSlot({
    required String shopId,
    required String slotId,
    DateTime? startTime,
  }) async {
    throw const ServerFailure(message: 'Database timeout error: could not unblock interval.');
  }
}

class _MockShopOwnerNotifier extends ShopOwnerNotifier {
  final ShopOwnerState _initial;
  _MockShopOwnerNotifier(this._initial);

  @override
  ShopOwnerState build() => _initial;
}
