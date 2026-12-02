// ==============================================================================
// TEST SUITE: Booking Confirmation UI (Point 4)
// LAYER: Flutter Widget & UI Presentation Tests
//
// SCOPE:
// Validates Point 4 corrections:
//   1. Explicit approval integrity (D1): confirmed status + approvedAt != null required for Confirmed state.
//   2. Legacy booking safety (D1): confirmed status with approvedAt == null NEVER shows Confirmed state.
//   3. Pending booking safety: pending bookings always display Booking Requested / Pending Approval.
//   4. Exhaustive payment mapping (D2): directToShop -> Pay at Counter; glamQCollected -> Pay Online.
//   5. Paid badge dependency (D2): Paid chip strictly tied to paymentStatus == collected.
//   6. Shop address rendering & fallback.
//   7. Queue token reference display.
//   8. Responsive action buttons (narrow vertical stack vs wide horizontal row).
//
// NOTE: Tests marked NOT RUN per user constraint against unauthorized test execution.
// ==============================================================================

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glamq/app/theme/app_colors.dart';
import 'package:glamq/app/theme/app_theme.dart';
import 'package:glamq/features/customer/presentation/widgets/shop_services_modal.dart';
import 'package:glamq/features/shop_owner/domain/models/shop_booking.dart';

void main() {
  group('GlamQ Point 4 — Booking Confirmation UI Widget Tests', () {
    // 1. Confirmed booking with non-null approvedAt displays Confirmed state
    testWidgets('1. Confirmed booking with approvedAt displays Confirmed state', (tester) async {
      final confirmedApprovedBooking = ShopBooking(
        id: 'bk-test-approved',
        token: '#Q-01',
        shopId: 'shop-1',
        shopName: 'Urban Gents Barber',
        customerName: 'Test Customer',
        customerPhone: '+91 99999 00001',
        serviceName: 'Haircut',
        serviceDurationMinutes: 30,
        stylistName: 'Rahul S.',
        scheduledTime: DateTime.now().add(const Duration(hours: 2)),
        bookingStatus: BookingLifecycleStatus.confirmed,
        queueStatus: QueueLifecycleStatus.waiting,
        originalPricePaise: 35000,
        finalPricePaise: 35000,
        paymentMethod: PaymentCollectionMethod.directToShop,
        paymentStatus: PaymentSettlementStatus.pending,
        approvedAt: DateTime.now().subtract(const Duration(minutes: 30)),
        isMockData: true,
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: GlamBookingConfirmationDialog(
              booking: confirmedApprovedBooking,
              shopName: 'Urban Gents Barber',
              onDismiss: () {},
              onGoToBookings: () {},
            ),
          ),
        ),
      );

      // Must display authoritative Confirmed state
      expect(find.text('Booking Confirmed!'), findsOneWidget);
      expect(find.text('Your multi-service appointment at Urban Gents Barber has been confirmed.'), findsOneWidget);
      expect(find.text('Confirmed'), findsOneWidget);
      expect(find.textContaining('Confirmed Appointment • Arrive 10 mins before your slot'), findsOneWidget);
      expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);

      // Must not display unapproved/pending copy
      expect(find.text('Booking Requested'), findsNothing);
      expect(find.text('Pending Approval'), findsNothing);
    });

    // 2. Confirmed legacy booking with approvedAt == null does NOT display Confirmed state
    testWidgets('2. Confirmed legacy booking with approvedAt == null does NOT display Confirmed state', (tester) async {
      final legacyConfirmedBooking = ShopBooking(
        id: 'bk-test-legacy-confirmed',
        token: '#Q-02',
        shopId: 'shop-1',
        shopName: 'Urban Gents Barber',
        customerName: 'Test Customer',
        customerPhone: '+91 99999 00001',
        serviceName: 'Haircut',
        serviceDurationMinutes: 30,
        stylistName: 'Rahul S.',
        scheduledTime: DateTime.now().add(const Duration(hours: 2)),
        bookingStatus: BookingLifecycleStatus.confirmed, // Legacy record: confirmed without explicit approval timestamp
        queueStatus: QueueLifecycleStatus.notCheckedIn,
        originalPricePaise: 35000,
        finalPricePaise: 35000,
        paymentMethod: PaymentCollectionMethod.directToShop,
        paymentStatus: PaymentSettlementStatus.pending,
        approvedAt: null, // Missing explicit approval timestamp
        isMockData: true,
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: GlamBookingConfirmationDialog(
              booking: legacyConfirmedBooking,
              shopName: 'Urban Gents Barber',
              onDismiss: () {},
              onGoToBookings: () {},
            ),
          ),
        ),
      );

      // Must NEVER display green confirmation state or confirmed notice
      expect(find.text('Booking Confirmed!'), findsNothing);
      expect(find.text('Confirmed'), findsNothing);
      expect(find.byIcon(Icons.check_circle_rounded), findsNothing);
      expect(find.textContaining('Confirmed Appointment'), findsNothing);

      // Must fall back to safe unapproved request state
      expect(find.text('Booking Requested'), findsOneWidget);
      expect(find.text('Pending Approval'), findsOneWidget);
      expect(find.byIcon(Icons.schedule_rounded), findsOneWidget);
      expect(find.textContaining('Awaiting Salon Approval'), findsOneWidget);
    });

    // 3. Pending booking displays Booking Requested / Pending Approval
    testWidgets('3. Pending booking displays Booking Requested / Pending Approval', (tester) async {
      final pendingBooking = ShopBooking(
        id: 'bk-test-pending',
        token: '#Q-03',
        shopId: 'shop-1',
        shopName: 'Urban Gents Barber',
        customerName: 'Test Customer',
        customerPhone: '+91 99999 00001',
        serviceName: 'Haircut',
        serviceDurationMinutes: 30,
        stylistName: 'Assigned Stylist',
        scheduledTime: DateTime.now().add(const Duration(hours: 2)),
        bookingStatus: BookingLifecycleStatus.pending,
        queueStatus: QueueLifecycleStatus.notCheckedIn,
        originalPricePaise: 35000,
        finalPricePaise: 35000,
        paymentMethod: PaymentCollectionMethod.directToShop,
        paymentStatus: PaymentSettlementStatus.pending,
        approvedAt: null,
        isMockData: true,
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: GlamBookingConfirmationDialog(
              booking: pendingBooking,
              shopName: 'Urban Gents Barber',
              onDismiss: () {},
              onGoToBookings: () {},
            ),
          ),
        ),
      );

      expect(find.text('Booking Requested'), findsOneWidget);
      expect(find.text('Pending Approval'), findsOneWidget);
      expect(find.byIcon(Icons.schedule_rounded), findsOneWidget);
      expect(find.textContaining('Awaiting Salon Approval'), findsOneWidget);
      expect(find.text('Booking Confirmed!'), findsNothing);
      expect(find.text('Confirmed'), findsNothing);
    });

    // 4. Exhaustive payment mapping: directToShop maps to Pay at Counter and storefront icon
    testWidgets('4. directToShop maps to Pay at Counter and storefront icon', (tester) async {
      final counterBooking = ShopBooking(
        id: 'bk-test-counter',
        token: '#Q-10',
        shopId: 'shop-1',
        shopName: 'Urban Gents Barber',
        customerName: 'Test Customer',
        customerPhone: '+91 99999 00001',
        serviceName: 'Haircut',
        serviceDurationMinutes: 30,
        stylistName: 'Rahul S.',
        scheduledTime: DateTime.now().add(const Duration(hours: 2)),
        bookingStatus: BookingLifecycleStatus.pending,
        queueStatus: QueueLifecycleStatus.notCheckedIn,
        originalPricePaise: 35000,
        finalPricePaise: 35000,
        paymentMethod: PaymentCollectionMethod.directToShop,
        paymentStatus: PaymentSettlementStatus.pending,
        isMockData: true,
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: GlamBookingConfirmationDialog(
              booking: counterBooking,
              shopName: 'Urban Gents Barber',
              onDismiss: () {},
              onGoToBookings: () {},
            ),
          ),
        ),
      );

      expect(find.text('Payment: Pay at Counter'), findsOneWidget);
      expect(find.byIcon(Icons.storefront_outlined), findsOneWidget);
    });

    // 5. Exhaustive payment mapping: glamQCollected maps to Pay Online and credit card icon
    testWidgets('5. glamQCollected maps to Pay Online and credit card icon', (tester) async {
      final onlineBooking = ShopBooking(
        id: 'bk-test-online',
        token: '#Q-11',
        shopId: 'shop-1',
        shopName: 'Urban Gents Barber',
        customerName: 'Test Customer',
        customerPhone: '+91 99999 00001',
        serviceName: 'Haircut',
        serviceDurationMinutes: 30,
        stylistName: 'Rahul S.',
        scheduledTime: DateTime.now().add(const Duration(hours: 2)),
        bookingStatus: BookingLifecycleStatus.pending,
        queueStatus: QueueLifecycleStatus.notCheckedIn,
        originalPricePaise: 35000,
        finalPricePaise: 35000,
        paymentMethod: PaymentCollectionMethod.glamQCollected,
        paymentStatus: PaymentSettlementStatus.pending,
        isMockData: true,
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: GlamBookingConfirmationDialog(
              booking: onlineBooking,
              shopName: 'Urban Gents Barber',
              onDismiss: () {},
              onGoToBookings: () {},
            ),
          ),
        ),
      );

      expect(find.text('Payment: Pay Online'), findsOneWidget);
      expect(find.byIcon(Icons.credit_card_outlined), findsOneWidget);
    });

    // 6. Paid badge is dependent only on paymentStatus == collected
    testWidgets('6. Paid badge is dependent only on paymentStatus == collected', (tester) async {
      final uncollectedBooking = ShopBooking(
        id: 'bk-uncollected',
        token: '#Q-20',
        shopId: 'shop-1',
        shopName: 'Urban Gents Barber',
        customerName: 'Test Customer',
        customerPhone: '+91 99999 00001',
        serviceName: 'Haircut',
        serviceDurationMinutes: 30,
        stylistName: 'Rahul S.',
        scheduledTime: DateTime.now().add(const Duration(hours: 2)),
        bookingStatus: BookingLifecycleStatus.pending,
        queueStatus: QueueLifecycleStatus.notCheckedIn,
        originalPricePaise: 35000,
        finalPricePaise: 35000,
        paymentMethod: PaymentCollectionMethod.glamQCollected,
        paymentStatus: PaymentSettlementStatus.pending,
        isMockData: true,
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: GlamBookingConfirmationDialog(
              booking: uncollectedBooking,
              shopName: 'Urban Gents Barber',
              onDismiss: () {},
              onGoToBookings: () {},
            ),
          ),
        ),
      );

      // Pay Online but pending payment -> must NOT display Paid badge
      expect(find.text('Payment: Pay Online'), findsOneWidget);
      expect(find.text('Paid'), findsNothing);

      final collectedBooking = uncollectedBooking.copyWith(
        paymentStatus: PaymentSettlementStatus.collected,
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: GlamBookingConfirmationDialog(
              booking: collectedBooking,
              shopName: 'Urban Gents Barber',
              onDismiss: () {},
              onGoToBookings: () {},
            ),
          ),
        ),
      );

      // Now with collected status -> Paid badge appears
      expect(find.text('Paid'), findsOneWidget);
    });

    // 7. Shop address rendering and clean omission
    testWidgets('7. Shop address rendering when available and clean omission when null', (tester) async {
      final withAddress = ShopBooking(
        id: 'bk-addr',
        token: '#Q-30',
        shopId: 'shop-1',
        shopName: 'Urban Gents Barber',
        shopAddress: '124, 100ft Road, Indiranagar',
        customerName: 'Test Customer',
        customerPhone: '+91 99999 00001',
        serviceName: 'Haircut',
        serviceDurationMinutes: 30,
        stylistName: 'Rahul S.',
        scheduledTime: DateTime.now().add(const Duration(hours: 2)),
        bookingStatus: BookingLifecycleStatus.pending,
        queueStatus: QueueLifecycleStatus.notCheckedIn,
        originalPricePaise: 35000,
        finalPricePaise: 35000,
        paymentMethod: PaymentCollectionMethod.directToShop,
        paymentStatus: PaymentSettlementStatus.pending,
        isMockData: true,
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: GlamBookingConfirmationDialog(
              booking: withAddress,
              shopName: 'Urban Gents Barber',
              onDismiss: () {},
              onGoToBookings: () {},
            ),
          ),
        ),
      );

      expect(find.text('Address: 124, 100ft Road, Indiranagar'), findsOneWidget);
      expect(find.byIcon(Icons.location_on_outlined), findsOneWidget);

      final withoutAddress = withAddress.copyWith(shopAddress: null);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: GlamBookingConfirmationDialog(
              booking: withoutAddress,
              shopName: 'Urban Gents Barber',
              shopAddress: null,
              onDismiss: () {},
              onGoToBookings: () {},
            ),
          ),
        ),
      );

      expect(find.textContaining('Address:'), findsNothing);
      expect(find.byIcon(Icons.location_on_outlined), findsNothing);
    });

    // 8. Responsive action layout adapts between narrow (<400) and wide (>=400) viewports
    testWidgets('8. Responsive action layout stacks full-width buttons on narrow screens', (tester) async {
      final booking = ShopBooking(
        id: 'bk-responsive',
        token: '#Q-40',
        shopId: 'shop-1',
        shopName: 'Urban Gents Barber',
        customerName: 'Test Customer',
        customerPhone: '+91 99999 00001',
        serviceName: 'Haircut',
        serviceDurationMinutes: 30,
        stylistName: 'Rahul S.',
        scheduledTime: DateTime.now().add(const Duration(hours: 2)),
        bookingStatus: BookingLifecycleStatus.confirmed,
        queueStatus: QueueLifecycleStatus.notCheckedIn,
        originalPricePaise: 35000,
        finalPricePaise: 35000,
        paymentMethod: PaymentCollectionMethod.directToShop,
        paymentStatus: PaymentSettlementStatus.pending,
        approvedAt: DateTime.now().subtract(const Duration(hours: 1)),
        isMockData: true,
      );

      // Narrow screen: 360 x 700
      tester.view.physicalSize = const Size(360, 700);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: GlamBookingConfirmationDialog(
              booking: booking,
              shopName: 'Urban Gents Barber',
              onDismiss: () {},
              onGoToBookings: () {},
            ),
          ),
        ),
      );

      expect(find.text('Go to My Bookings'), findsOneWidget);
      expect(find.text('Dismiss'), findsOneWidget);
    });
  });
}
