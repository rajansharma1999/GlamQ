import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glamq/app/app.dart';
import 'package:glamq/app/router.dart';
import 'package:glamq/core/constants/app_constants.dart';
import 'package:glamq/app/theme/app_colors.dart';
import 'package:glamq/features/auth/presentation/controllers/auth_controller.dart';
import 'package:glamq/features/shop_owner/domain/models/shop_booking.dart';
import 'package:glamq/features/shop_owner/domain/models/shop_earnings.dart';
import 'package:glamq/features/shop_owner/presentation/providers/shop_owner_provider.dart';
import 'package:glamq/features/shop_owner/presentation/screens/shop_owner_bookings_screen.dart';
import 'package:glamq/features/shop_owner/presentation/screens/shop_owner_dashboard_screen.dart';
import 'package:glamq/features/shop_owner/presentation/screens/shop_owner_earnings_screen.dart';
import 'package:glamq/features/shop_owner/presentation/screens/shop_owner_profile_screen.dart';
import 'package:glamq/features/shop_owner/presentation/screens/shop_owner_slots_screen.dart';

void main() {
  group('Shop Owner Domain & Lifecycle Tests', () {
    test('Valid and invalid booking/queue lifecycle transitions', () {
      final scheduledTime = DateTime.now();

      // Initial pending booking
      final pendingBooking = ShopBooking(
        id: 'test-1',
        token: '#Q-99',
        customerName: 'Test Customer',
        customerPhone: '+91 99999 88888',
        serviceName: 'Haircut',
        serviceDurationMinutes: 30,
        stylistName: 'Amit K.',
        scheduledTime: scheduledTime,
        bookingStatus: BookingLifecycleStatus.pending,
        queueStatus: QueueLifecycleStatus.notCheckedIn,
        originalPricePaise: 35000,
        finalPricePaise: 35000,
      );

      // Pending validations
      expect(pendingBooking.canAccept, isTrue);
      expect(pendingBooking.canCheckIn, isFalse);
      expect(pendingBooking.canStartService, isFalse);
      expect(pendingBooking.canCompleteService, isFalse);

      // Transition: Pending -> Confirmed
      final confirmedBooking = pendingBooking.copyWith(
        bookingStatus: BookingLifecycleStatus.confirmed,
        queueStatus: QueueLifecycleStatus.notCheckedIn,
      );
      expect(confirmedBooking.canCheckIn, isTrue);
      expect(confirmedBooking.canStartService, isFalse);
      expect(confirmedBooking.canCompleteService, isFalse);

      // Transition: Confirmed & NotCheckedIn -> Waiting
      final waitingBooking = confirmedBooking.copyWith(
        queueStatus: QueueLifecycleStatus.waiting,
        checkInTime: DateTime.now(),
      );
      expect(waitingBooking.canCheckIn, isFalse);
      expect(waitingBooking.canStartService, isTrue);
      expect(waitingBooking.canCompleteService, isFalse);

      // Transition: Waiting -> In Service
      final inServiceBooking = waitingBooking.copyWith(
        queueStatus: QueueLifecycleStatus.inService,
        serviceStartTime: DateTime.now(),
      );
      expect(inServiceBooking.canCheckIn, isFalse);
      expect(inServiceBooking.canStartService, isFalse);
      expect(inServiceBooking.canCompleteService, isTrue);

      // Transition: In Service -> Completed
      final completedBooking = inServiceBooking.copyWith(
        bookingStatus: BookingLifecycleStatus.completed,
        queueStatus: QueueLifecycleStatus.completed,
        serviceEndTime: DateTime.now(),
      );
      expect(completedBooking.canCheckIn, isFalse);
      expect(completedBooking.canStartService, isFalse);
      expect(completedBooking.canCompleteService, isFalse);
      expect(completedBooking.canCancel, isFalse, reason: 'Completed bookings cannot be cancelled');

      // Cancelled state
      final cancelledBooking = confirmedBooking.copyWith(
        bookingStatus: BookingLifecycleStatus.cancelled,
        queueStatus: QueueLifecycleStatus.cancelled,
        cancellationReason: 'Customer requested',
      );
      expect(cancelledBooking.canCheckIn, isFalse);
      expect(cancelledBooking.canStartService, isFalse);
      expect(cancelledBooking.canCompleteService, isFalse);
      expect(cancelledBooking.canCancel, isFalse);
    });

    test('Financial calculations: only completed bookings incur platform fee', () {
      final now = DateTime.now();
      final feePaise = (AppConstants.initialPlatformFee * 100).round();
      expect(feePaise, equals(800), reason: 'Default fee is ₹8.0 = 800 paise');

      final bookings = [
        // 1 Completed Direct-to-Shop (₹500 = 50,000 paise)
        ShopBooking(
          id: 'b-1',
          token: '#Q-01',
          customerName: 'A',
          customerPhone: '1',
          serviceName: 'Haircut',
          serviceDurationMinutes: 30,
          stylistName: 'Stylist 1',
          scheduledTime: now,
          bookingStatus: BookingLifecycleStatus.completed,
          queueStatus: QueueLifecycleStatus.completed,
          serviceEndTime: now,
          originalPricePaise: 50000,
          finalPricePaise: 50000,
          paymentMethod: PaymentCollectionMethod.directToShop,
        ),
        // 1 Completed GlamQ-Collected (₹600 = 60,000 paise)
        ShopBooking(
          id: 'b-2',
          token: '#Q-02',
          customerName: 'B',
          customerPhone: '2',
          serviceName: 'Beard',
          serviceDurationMinutes: 20,
          stylistName: 'Stylist 2',
          scheduledTime: now,
          bookingStatus: BookingLifecycleStatus.completed,
          queueStatus: QueueLifecycleStatus.completed,
          serviceEndTime: now,
          originalPricePaise: 60000,
          finalPricePaise: 60000,
          paymentMethod: PaymentCollectionMethod.glamQCollected,
        ),
        // 1 Cancelled booking (₹350 = 35,000 paise) - MUST INCUR ₹0 FEE
        ShopBooking(
          id: 'b-3',
          token: '#Q-03',
          customerName: 'C',
          customerPhone: '3',
          serviceName: 'Haircut',
          serviceDurationMinutes: 30,
          stylistName: 'Stylist 1',
          scheduledTime: now,
          bookingStatus: BookingLifecycleStatus.cancelled,
          queueStatus: QueueLifecycleStatus.cancelled,
          originalPricePaise: 35000,
          finalPricePaise: 35000,
        ),
        // 1 In Service booking (₹700) - MUST NOT BE COUNTED IN COMPLETED REVENUE YET
        ShopBooking(
          id: 'b-4',
          token: '#Q-04',
          customerName: 'D',
          customerPhone: '4',
          serviceName: 'Spa',
          serviceDurationMinutes: 45,
          stylistName: 'Stylist 2',
          scheduledTime: now,
          bookingStatus: BookingLifecycleStatus.confirmed,
          queueStatus: QueueLifecycleStatus.inService,
          originalPricePaise: 70000,
          finalPricePaise: 70000,
        ),
      ];

      final summary = ShopEarningsSummary.fromBookings(
        bookings: bookings,
        feePerBookingPaise: feePaise,
      );

      // Only 2 completed bookings
      expect(summary.completedBookingsCount, equals(2));
      // Gross = ₹500 + ₹600 = ₹1,100 (110,000 paise)
      expect(summary.grossCompletedRevenuePaise, equals(110000));
      expect(summary.grossCompletedRevenueFormatted, equals('₹1,100'));

      // Platform fee = 2 completed * ₹8 = ₹16 (1,600 paise)
      expect(summary.totalPlatformFeesPaise, equals(1600));
      expect(summary.totalPlatformFeesFormatted, equals('₹16'));

      // Direct-to-Shop breakdown
      expect(summary.directToShopCollectedPaise, equals(50000));
      expect(summary.platformFeeOwedByShopPaise, equals(800));

      // GlamQ-Collected breakdown
      expect(summary.glamQCollectedPaise, equals(60000));
      expect(summary.netGlamQPayoutPaise, equals(60000 - 800)); // ₹592

      // Net shop amount = ₹1,100 - ₹16 = ₹1,084 (108,400 paise)
      expect(summary.netShopAmountPaise, equals(108400));
      expect(summary.netShopAmountFormatted, equals('₹1,084'));
    });

    test('Proportional fee reversal policy on booking refund', () {
      final now = DateTime.now();
      final feePaise = 800; // ₹8

      final booking = ShopBooking(
        id: 'ref-1',
        token: '#Q-10',
        customerName: 'Refund Customer',
        customerPhone: '123',
        serviceName: 'Haircut',
        serviceDurationMinutes: 30,
        stylistName: 'Rahul',
        scheduledTime: now,
        bookingStatus: BookingLifecycleStatus.completed,
        queueStatus: QueueLifecycleStatus.completed,
        serviceEndTime: now,
        originalPricePaise: 50000,
        finalPricePaise: 50000,
        refundPaise: 50000, // Full refund
      );

      final summary = ShopEarningsSummary.fromBookings(
        bookings: [booking],
        feePerBookingPaise: feePaise,
        reversePlatformFeeOnRefund: true,
      );

      expect(summary.totalRefundsPaise, equals(50000));
      expect(summary.totalPlatformFeeReversalsPaise, equals(800));
      expect(summary.totalPlatformFeesPaise, equals(0), reason: 'Full refund reverses full ₹8 platform fee');
    });

    test('ShopOwnerNotifier updates state reactively and reconciles totals', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final state = container.read(shopOwnerProvider);
      final notifier = container.read(shopOwnerProvider.notifier);

      // Verify initial demo seed values reconcile
      expect(state.completedTodayCount, equals(8));
      expect(state.earningsSummary.grossCompletedRevenueFormatted, equals('₹4,200'));
      expect(state.earningsSummary.totalPlatformFeesFormatted, equals('₹64'));
      expect(state.earningsSummary.netShopAmountFormatted, equals('₹4,136'));

      // Check next eligible customer is Jerry (#Q-14, waiting in queue)
      expect(state.nextEligibleCustomer?.token, equals('#Q-14'));
      expect(state.nextEligibleCustomer?.canStartService, isTrue);

      // Start service for Jerry
      final started = await notifier.startService('conf-1');
      expect(started, isTrue);

      // Complete service for Kunal Mehra (₹750 service price)
      final completed = await notifier.completeService('active-1');
      expect(completed, isTrue);

      final updatedState = container.read(shopOwnerProvider);
      expect(updatedState.completedTodayCount, equals(9));
      // ₹4,200 + ₹750 = ₹4,950
      expect(updatedState.earningsSummary.grossCompletedRevenueFormatted, equals('₹4,950'));
      // 9 completed * ₹8 = ₹72
      expect(updatedState.earningsSummary.totalPlatformFeesFormatted, equals('₹72'));
      // ₹4,950 - ₹72 = ₹4,878
      expect(updatedState.earningsSummary.netShopAmountFormatted, equals('₹4,878'));

      // Duplicate completion attempt on active-1 must fail
      final duplicateAttempt = await notifier.completeService('active-1');
      expect(duplicateAttempt, isFalse);
    });

    test('Slot blocking toggles correctly and prevents conflicts', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final notifier = container.read(shopOwnerProvider.notifier);
      final testTime = DateTime(2026, 10, 10, 18, 30);

      // Toggle block on slot
      await notifier.toggleBlockSlot(testTime, 30, reason: 'Maintenance');
      var state = container.read(shopOwnerProvider);
      expect(state.blockedSlots.length, equals(1));
      expect(state.blockedSlots.first.reason, equals('Maintenance'));

      // Toggle again to unblock
      await notifier.toggleBlockSlot(testTime, 30);
      state = container.read(shopOwnerProvider);
      expect(state.blockedSlots.isEmpty, isTrue);
    });
  });

  group('Shop Owner Widget UI Tests', () {
    testWidgets('Dashboard renders live metrics and Next Customer card', (tester) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: ShopOwnerDashboardScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Header and Demo mode badge
      expect(find.text('Shop Dashboard'), findsOneWidget);
      expect(find.text('Urban Gents Barber'), findsOneWidget);
      expect(find.text('Demo Mode'), findsOneWidget);

      // Operational summary
      expect(find.text('Waiting in Queue'), findsOneWidget);
      expect(find.text('Active in Service'), findsOneWidget);
      expect(find.text("Today's Bookings"), findsOneWidget);
      expect(find.text('Completed Bookings'), findsOneWidget);

      // Finalized financial summary
      expect(find.text('NET SHOP EARNINGS'), findsOneWidget);
      expect(find.text('₹4,136'), findsOneWidget);

      // Estimated revenue pipeline (separate section)
      expect(find.text('Estimated Revenue Pipeline'), findsOneWidget);

      // Next in Queue card (Jerry waiting in queue)
      expect(find.text('TOKEN #Q-14'), findsOneWidget);
      expect(find.text('Jerry'), findsOneWidget);
      expect(find.text('Start Service'), findsOneWidget);
    });

    testWidgets('Bookings screen displays synchronized tabs with correct counts', (tester) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: ShopOwnerBookingsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Manage Bookings'), findsOneWidget);
      expect(find.text('Confirmed (3)'), findsOneWidget);
      expect(find.text('In Service (1)'), findsOneWidget);
      expect(find.text('Pending (1)'), findsOneWidget);
      expect(find.text('Completed (8)'), findsOneWidget);
      expect(find.text('Cancelled (1)'), findsOneWidget);
    });

    testWidgets('Slots screen renders service durations and staff availability', (tester) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: ShopOwnerSlotsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Slots & Availability'), findsOneWidget);
      expect(find.text('Business Hours'), findsOneWidget);
      expect(find.text('09:00 AM – 08:30 PM (Mon – Sun)'), findsOneWidget);
      expect(find.text('Rahul S.'), findsOneWidget);
      expect(find.text('Amit K.'), findsOneWidget);
      expect(find.text('Vikram P.'), findsOneWidget);
      expect(find.text('On Duty'), findsNWidgets(2));
      expect(find.text('Off Today'), findsOneWidget);
    });

    testWidgets('Earnings screen displays exact reconciled financial totals and date filters', (tester) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: ShopOwnerEarningsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Earnings & Revenue'), findsOneWidget);
      expect(find.text('Today'), findsOneWidget);
      expect(find.text('7 Days'), findsOneWidget);
      expect(find.text('30 Days'), findsOneWidget);
      expect(find.text('All Time'), findsOneWidget);
      expect(find.text("NET SHOP EARNINGS (TODAY)"), findsOneWidget);
      expect(find.text('₹4,136'), findsNWidgets(2));
      expect(find.text('Direct-to-Shop'), findsOneWidget);
      expect(find.text('GlamQ Online'), findsOneWidget);
      expect(find.text('Fee Policies'), findsOneWidget);
      expect(find.text('Platform: ₹8 • Cancel: ₹2'), findsOneWidget);
    });

    testWidgets('Profile screen displays storefront details and demo badges', (tester) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: ShopOwnerProfileScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Shop Profile'), findsOneWidget);
      expect(find.text('Urban Gents Barber'), findsOneWidget);
      expect(find.text('Demo Storefront (Mock)'), findsOneWidget);
      expect(find.text('Services & Prices (8)'), findsOneWidget);
      expect(find.text('Staff & Stylists (3)'), findsOneWidget);
    });

    testWidgets('Shop Owner navigation bar routes cleanly across all 5 destinations', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      late BuildContext appContext;

      await tester.pumpWidget(
        ProviderScope(
          child: Builder(
            builder: (context) {
              appContext = context;
              return const GlamQApp();
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Switch to Shop Owner via routerProvider
      final container = ProviderScope.containerOf(appContext);
      await container.read(authControllerProvider.notifier).loginAsShopOwner();
      container.read(routerProvider).go('/shop-owner/dashboard');
      await tester.pumpAndSettle();

      // Verify Dashboard is displayed
      expect(find.text('Shop Dashboard'), findsOneWidget);
      expect(find.text('Dashboard'), findsOneWidget);
      expect(find.text('Bookings'), findsOneWidget);
      expect(find.text('Slots'), findsOneWidget);
      expect(find.text('Earnings'), findsOneWidget);
      expect(find.text('Shop'), findsOneWidget);

      // Tap Bookings tab
      await tester.tap(find.text('Bookings'));
      await tester.pumpAndSettle();
      expect(find.text('Manage Bookings'), findsOneWidget);

      // Tap Slots tab
      await tester.tap(find.text('Slots'));
      await tester.pumpAndSettle();
      expect(find.text('Slots & Availability'), findsOneWidget);

      // Tap Earnings tab
      await tester.tap(find.text('Earnings'));
      await tester.pumpAndSettle();
      expect(find.text('Earnings & Revenue'), findsOneWidget);

      // Tap Shop tab
      await tester.tap(find.text('Shop'));
      await tester.pumpAndSettle();
      expect(find.text('Shop Profile'), findsOneWidget);

      // Tap Sign Out on Shop Profile
      await tester.ensureVisible(find.text('Sign Out'));
      await tester.tap(find.text('Sign Out'));
      await tester.pumpAndSettle();

      // Verify session is cleared and returned to the shop-owner sign in entry point
      expect(container.read(authControllerProvider).isAuthenticated, isFalse);
      expect(
        container.read(routerProvider).routeInformationProvider.value.uri.toString(),
        equals('/auth?role=shop_owner'),
      );
      expect(find.text('Shop Owner Partner Sign In'), findsOneWidget);
    });
  });

  group('Shop Owner Accounting & Date Consistency (Phase 1 Regression Tests)', () {
    final fixedNow = DateTime(2026, 10, 19, 14, 0); // Deterministic test reference date

    test('1. A booking scheduled on an earlier date but completed today is included in today metrics and earnings', () {
      final earlierScheduledCompletedToday = ShopBooking(
        id: 'bk-earlier-comp-today',
        token: '#Q-E1',
        customerName: 'Earlier Scheduled',
        customerPhone: '+91 99999 11111',
        serviceName: 'Haircut',
        serviceDurationMinutes: 30,
        stylistName: 'Stylist 1',
        scheduledTime: DateTime(2026, 10, 17, 10, 0), // 2 days earlier
        bookingStatus: BookingLifecycleStatus.completed,
        queueStatus: QueueLifecycleStatus.completed,
        serviceEndTime: DateTime(2026, 10, 19, 11, 0), // Completed TODAY
        originalPricePaise: 40000,
        finalPricePaise: 40000,
        platformFeePaise: 800,
      );

      final summary = ShopEarningsSummary.fromBookings(
        bookings: [earlierScheduledCompletedToday],
        dateFilter: EarningsDateFilter.today,
        referenceDate: fixedNow,
      );

      expect(summary.completedBookingsCount, equals(1));
      expect(summary.grossServiceValuePaise, equals(40000));
      expect(summary.totalPlatformFeesPaise, equals(800));
      expect(summary.netShopEarningsPaise, equals(39200));
    });

    test('2. A booking scheduled today but completed on a different day is filtered according to completion-date semantics', () {
      final scheduledTodayCompletedTomorrow = ShopBooking(
        id: 'bk-today-comp-tomorrow',
        token: '#Q-T1',
        customerName: 'Scheduled Today',
        customerPhone: '+91 99999 22222',
        serviceName: 'Beard Trim',
        serviceDurationMinutes: 20,
        stylistName: 'Stylist 2',
        scheduledTime: DateTime(2026, 10, 19, 16, 0), // Scheduled today
        bookingStatus: BookingLifecycleStatus.completed,
        queueStatus: QueueLifecycleStatus.completed,
        serviceEndTime: DateTime(2026, 10, 20, 9, 30), // Completed TOMORROW
        originalPricePaise: 30000,
        finalPricePaise: 30000,
        platformFeePaise: 800,
      );

      final todaySummary = ShopEarningsSummary.fromBookings(
        bookings: [scheduledTodayCompletedTomorrow],
        dateFilter: EarningsDateFilter.today,
        referenceDate: fixedNow,
      );
      expect(todaySummary.completedBookingsCount, equals(0),
          reason: 'Service was completed tomorrow, so not completed today');

      final allTimeSummary = ShopEarningsSummary.fromBookings(
        bookings: [scheduledTodayCompletedTomorrow],
        dateFilter: EarningsDateFilter.all,
        referenceDate: fixedNow,
      );
      expect(allTimeSummary.completedBookingsCount, equals(1));
    });

    test('3. Completed bookings from two days ago are excluded from today metrics but included in All Time', () {
      final twoDaysAgoCompleted = ShopBooking(
        id: 'bk-two-days-ago',
        token: '#Q-2D',
        customerName: 'Past Customer',
        customerPhone: '+91 99999 33333',
        serviceName: 'Hair Color',
        serviceDurationMinutes: 60,
        stylistName: 'Stylist 1',
        scheduledTime: DateTime(2026, 10, 17, 10, 0),
        bookingStatus: BookingLifecycleStatus.completed,
        queueStatus: QueueLifecycleStatus.completed,
        serviceEndTime: DateTime(2026, 10, 17, 11, 0), // Completed 2 days ago
        originalPricePaise: 120000,
        finalPricePaise: 120000,
        platformFeePaise: 800,
      );

      final todaySummary = ShopEarningsSummary.fromBookings(
        bookings: [twoDaysAgoCompleted],
        dateFilter: EarningsDateFilter.today,
        referenceDate: fixedNow,
      );
      expect(todaySummary.completedBookingsCount, equals(0));

      final allTimeSummary = ShopEarningsSummary.fromBookings(
        bookings: [twoDaysAgoCompleted],
        dateFilter: EarningsDateFilter.all,
        referenceDate: fixedNow,
      );
      expect(allTimeSummary.completedBookingsCount, equals(1));
      expect(allTimeSummary.grossCompletedRevenuePaise, equals(120000));
    });

    test('4. Pending and cancelled bookings are not included in completed earnings', () {
      final pendingBooking = ShopBooking(
        id: 'bk-pending',
        token: '#Q-P1',
        customerName: 'Pending Cust',
        customerPhone: '+91 99999 44444',
        serviceName: 'Haircut',
        serviceDurationMinutes: 30,
        stylistName: 'Stylist 1',
        scheduledTime: fixedNow,
        bookingStatus: BookingLifecycleStatus.pending,
        queueStatus: QueueLifecycleStatus.notCheckedIn,
        originalPricePaise: 50000,
        finalPricePaise: 50000,
      );

      final cancelledBooking = ShopBooking(
        id: 'bk-cancelled',
        token: '#Q-C1',
        customerName: 'Cancelled Cust',
        customerPhone: '+91 99999 55555',
        serviceName: 'Facial',
        serviceDurationMinutes: 45,
        stylistName: 'Stylist 2',
        scheduledTime: fixedNow,
        bookingStatus: BookingLifecycleStatus.cancelled,
        queueStatus: QueueLifecycleStatus.cancelled,
        originalPricePaise: 70000,
        finalPricePaise: 70000,
      );

      final summary = ShopEarningsSummary.fromBookings(
        bookings: [pendingBooking, cancelledBooking],
        dateFilter: EarningsDateFilter.all,
        referenceDate: fixedNow,
      );

      expect(summary.completedBookingsCount, equals(0));
      expect(summary.grossCompletedRevenuePaise, equals(0));
      expect(summary.totalPlatformFeesPaise, equals(0));
      expect(summary.netShopEarningsPaise, equals(0));
    });

    test('5. A missing completion timestamp is not incorrectly treated as completed today', () {
      final missingCompletionTimeBooking = ShopBooking(
        id: 'bk-missing-completion',
        token: '#Q-M1',
        customerName: 'Missing Time Customer',
        customerPhone: '+91 99999 66666',
        serviceName: 'Pedicure',
        serviceDurationMinutes: 40,
        stylistName: 'Stylist 2',
        scheduledTime: fixedNow,
        bookingStatus: BookingLifecycleStatus.completed,
        queueStatus: QueueLifecycleStatus.completed,
        serviceEndTime: null, // Explicitly NULL completion timestamp
        originalPricePaise: 60000,
        finalPricePaise: 60000,
        platformFeePaise: 800,
      );

      final todaySummary = ShopEarningsSummary.fromBookings(
        bookings: [missingCompletionTimeBooking],
        dateFilter: EarningsDateFilter.today,
        referenceDate: fixedNow,
      );
      expect(todaySummary.completedBookingsCount, equals(0),
          reason: 'A booking without serviceEndTime must never be counted as completed today');

      final allTimeSummary = ShopEarningsSummary.fromBookings(
        bookings: [missingCompletionTimeBooking],
        dateFilter: EarningsDateFilter.all,
        referenceDate: fixedNow,
      );
      expect(allTimeSummary.completedBookingsCount, equals(1),
          reason: 'Remains eligible for all-time historical reporting');
    });

    test('6. Service-item counts are summed only for the bookings matching the chosen period', () {
      final todayMulti = ShopBooking(
        id: 'bk-today-multi',
        token: '#Q-T2',
        customerName: 'Multi Cust 1',
        customerPhone: '+91 99999 77777',
        serviceName: 'Combo',
        serviceDurationMinutes: 60,
        stylistName: 'Stylist 1',
        scheduledTime: fixedNow,
        bookingStatus: BookingLifecycleStatus.completed,
        queueStatus: QueueLifecycleStatus.completed,
        serviceEndTime: fixedNow,
        originalPricePaise: 80000,
        finalPricePaise: 80000,
        items: const [
          BookingServiceItem(serviceId: 's1', serviceName: 'Cut', pricePaise: 30000, durationMinutes: 20, category: 'Hair'),
          BookingServiceItem(serviceId: 's2', serviceName: 'Shave', pricePaise: 20000, durationMinutes: 20, category: 'Beard'),
          BookingServiceItem(serviceId: 's3', serviceName: 'Wash', pricePaise: 30000, durationMinutes: 20, category: 'Hair'),
        ],
      );

      final pastMulti = ShopBooking(
        id: 'bk-past-multi',
        token: '#Q-P2',
        customerName: 'Multi Cust 2',
        customerPhone: '+91 99999 88888',
        serviceName: 'Grooming',
        serviceDurationMinutes: 45,
        stylistName: 'Stylist 2',
        scheduledTime: DateTime(2026, 10, 10, 10, 0),
        bookingStatus: BookingLifecycleStatus.completed,
        queueStatus: QueueLifecycleStatus.completed,
        serviceEndTime: DateTime(2026, 10, 10, 11, 0),
        originalPricePaise: 50000,
        finalPricePaise: 50000,
        items: const [
          BookingServiceItem(serviceId: 's4', serviceName: 'Facial', pricePaise: 30000, durationMinutes: 30, category: 'Skin'),
          BookingServiceItem(serviceId: 's5', serviceName: 'Massage', pricePaise: 20000, durationMinutes: 15, category: 'Spa'),
        ],
      );

      final todaySummary = ShopEarningsSummary.fromBookings(
        bookings: [todayMulti, pastMulti],
        dateFilter: EarningsDateFilter.today,
        referenceDate: fixedNow,
      );
      expect(todaySummary.completedBookingsCount, equals(1));
      expect(todaySummary.completedServiceItemsCount, equals(3),
          reason: 'Only today service items (3) are included in today summary');

      final allTimeSummary = ShopEarningsSummary.fromBookings(
        bookings: [todayMulti, pastMulti],
        dateFilter: EarningsDateFilter.all,
        referenceDate: fixedNow,
      );
      expect(allTimeSummary.completedBookingsCount, equals(2));
      expect(allTimeSummary.completedServiceItemsCount, equals(5),
          reason: 'All time includes items from both bookings (3 + 2 = 5)');
    });

    test('7. Actual platform fees use the persisted paise value; a historical zero fee remains zero', () {
      final historicalZeroFeeBooking = ShopBooking(
        id: 'bk-zero-fee',
        token: '#Q-Z1',
        customerName: 'Historical Zero Fee',
        customerPhone: '+91 99999 99999',
        serviceName: 'Clean Shave',
        serviceDurationMinutes: 20,
        stylistName: 'Stylist 1',
        scheduledTime: fixedNow,
        bookingStatus: BookingLifecycleStatus.completed,
        queueStatus: QueueLifecycleStatus.completed,
        serviceEndTime: fixedNow,
        originalPricePaise: 25000,
        finalPricePaise: 25000,
        platformFeePaise: 0, // Persisted as 0 paise
        isMockData: false,
      );

      final summary = ShopEarningsSummary.fromBookings(
        bookings: [historicalZeroFeeBooking],
        dateFilter: EarningsDateFilter.today,
        referenceDate: fixedNow,
      );

      expect(summary.totalPlatformFeesPaise, equals(0),
          reason: 'Zero fee in database must remain 0 and not be fabricated as ₹8');
      expect(summary.platformFeesFormatted, equals('₹0'));
      expect(summary.netShopEarningsPaise, equals(25000));
    });

    test('8. Gross, fees, and net are internally consistent', () {
      final feeBooking = ShopBooking(
        id: 'bk-fee-1',
        token: '#Q-F1',
        customerName: 'Fee Customer',
        customerPhone: '+91 99999 00001',
        serviceName: 'Hair Styling',
        serviceDurationMinutes: 30,
        stylistName: 'Stylist 1',
        scheduledTime: fixedNow,
        bookingStatus: BookingLifecycleStatus.completed,
        queueStatus: QueueLifecycleStatus.completed,
        serviceEndTime: fixedNow,
        originalPricePaise: 50000,
        finalPricePaise: 50000,
        platformFeePaise: 800,
      );

      final zeroFeeBooking = ShopBooking(
        id: 'bk-zero-2',
        token: '#Q-Z2',
        customerName: 'Zero Customer',
        customerPhone: '+91 99999 00002',
        serviceName: 'Beard Trim',
        serviceDurationMinutes: 20,
        stylistName: 'Stylist 2',
        scheduledTime: fixedNow,
        bookingStatus: BookingLifecycleStatus.completed,
        queueStatus: QueueLifecycleStatus.completed,
        serviceEndTime: fixedNow,
        originalPricePaise: 25000,
        finalPricePaise: 25000,
        platformFeePaise: 0,
      );

      final summary = ShopEarningsSummary.fromBookings(
        bookings: [feeBooking, zeroFeeBooking],
        dateFilter: EarningsDateFilter.today,
        referenceDate: fixedNow,
      );

      expect(summary.grossCompletedRevenuePaise, equals(75000));
      expect(summary.totalPlatformFeesPaise, equals(800));
      expect(summary.netShopEarningsPaise, equals(74200));
      expect(
        summary.grossCompletedRevenuePaise - summary.totalPlatformFeesPaise,
        equals(summary.netShopEarningsPaise),
        reason: 'Gross revenue minus total platform fees strictly equals net shop earnings',
      );
    });

    testWidgets('9. Earnings period chips have readable contrast and preserve their selected state', (tester) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: ShopOwnerEarningsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Find the filter chips
      final todayFinder = find.widgetWithText(FilterChip, 'Today');
      final sevenDaysFinder = find.widgetWithText(FilterChip, '7 Days');
      final thirtyDaysFinder = find.widgetWithText(FilterChip, '30 Days');
      final allTimeFinder = find.widgetWithText(FilterChip, 'All Time');

      expect(todayFinder, findsOneWidget);
      expect(sevenDaysFinder, findsOneWidget);
      expect(thirtyDaysFinder, findsOneWidget);
      expect(allTimeFinder, findsOneWidget);

      // Verify "Today" is initially selected and has primaryContainer color
      final todayChip = tester.widget<FilterChip>(todayFinder);
      expect(todayChip.selected, isTrue);
      expect(todayChip.selectedColor, equals(AppColors.primaryContainer));

      // Verify unselected chip "7 Days" has readable styling
      final sevenDaysChip = tester.widget<FilterChip>(sevenDaysFinder);
      expect(sevenDaysChip.selected, isFalse);
      expect(sevenDaysChip.backgroundColor, equals(AppColors.surface));

      // Tap "All Time" chip
      await tester.tap(allTimeFinder);
      await tester.pumpAndSettle();

      // Verify "All Time" is now selected and "Today" is unselected
      final updatedAllTimeChip = tester.widget<FilterChip>(allTimeFinder);
      final updatedTodayChip = tester.widget<FilterChip>(todayFinder);
      expect(updatedAllTimeChip.selected, isTrue);
      expect(updatedTodayChip.selected, isFalse);
    });

    testWidgets('10. Platform fee disclaimer accurately distinguishes standard policy from recorded transactions', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: ShopOwnerEarningsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text(
          'Standard platform fee: ₹8 per completed booking. Actual fees charged are shown in recorded transaction totals; historical or waived transactions may show ₹0.',
        ),
        findsOneWidget,
      );
    });
  });
}
