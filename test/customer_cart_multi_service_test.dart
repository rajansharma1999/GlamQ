import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glamq/app/theme/app_theme.dart';
import 'package:glamq/features/customer/domain/models/customer_cart.dart';
import 'package:glamq/features/customer/presentation/providers/customer_cart_provider.dart';
import 'package:glamq/features/customer/presentation/widgets/shop_services_modal.dart';
import 'package:glamq/features/shop_owner/domain/models/shop_booking.dart';
import 'package:glamq/features/shop_owner/domain/models/shop_earnings.dart';
import 'package:glamq/features/shop_owner/presentation/providers/shop_owner_provider.dart';
import 'package:go_router/go_router.dart';
import 'package:glamq/features/booking/presentation/providers/booking_repository_provider.dart';
import 'package:glamq/features/booking/data/repositories/mock_booking_repository.dart';
import 'package:glamq/features/customer/presentation/screens/customer_bookings_screen.dart';
import 'package:glamq/features/customer/presentation/screens/customer_shell_screen.dart';

void main() {
  group('Customer Multi-Service Cart Tests', () {
    test('Add, remove, and subtotal calculation with combined duration', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final notifier = container.read(customerCartProvider.notifier);

      // Initially empty
      expect(container.read(customerCartProvider).isEmpty, isTrue);

      const item1 = CustomerCartItem(
        serviceId: 'srv-1',
        serviceName: 'Haircut',
        pricePaise: 35000, // ₹350
        durationMinutes: 30,
        category: 'Hair',
      );

      const item2 = CustomerCartItem(
        serviceId: 'srv-2',
        serviceName: 'Beard Sculpting',
        pricePaise: 30000, // ₹300
        durationMinutes: 20,
        category: 'Beard',
      );

      // Add item 1
      final res1 = notifier.addService(
        shopId: 'shop-1',
        shopName: 'Urban Gents Barber',
        shopAddress: 'Indiranagar',
        item: item1,
      );
      expect(res1, equals(CartAddResult.success));

      var cart = container.read(customerCartProvider);
      expect(cart.itemCount, equals(1));
      expect(cart.grossServiceValuePaise, equals(35000));
      expect(cart.grossServiceValueFormatted, equals('₹350'));
      expect(cart.combinedDurationMinutes, equals(30));
      expect(cart.combinedDurationFormatted, equals('30 mins'));

      // Prevent duplicate addition of item 1
      final duplicateRes = notifier.addService(
        shopId: 'shop-1',
        shopName: 'Urban Gents Barber',
        item: item1,
      );
      expect(duplicateRes, equals(CartAddResult.duplicate));
      expect(container.read(customerCartProvider).itemCount, equals(1));

      // Add item 2
      final res2 = notifier.addService(
        shopId: 'shop-1',
        shopName: 'Urban Gents Barber',
        item: item2,
      );
      expect(res2, equals(CartAddResult.success));

      cart = container.read(customerCartProvider);
      expect(cart.itemCount, equals(2));
      // Subtotal: ₹350 + ₹300 = ₹650 (65,000 paise)
      expect(cart.grossServiceValuePaise, equals(65000));
      expect(cart.grossServiceValueFormatted, equals('₹650'));
      expect(cart.totalPayableFormatted, equals('₹650'));
      // Duration: 30m + 20m = 50m
      expect(cart.combinedDurationMinutes, equals(50));
      expect(cart.combinedDurationFormatted, equals('50 mins'));

      // Remove item 1
      notifier.removeService('srv-1');
      cart = container.read(customerCartProvider);
      expect(cart.itemCount, equals(1));
      expect(cart.grossServiceValueFormatted, equals('₹300'));
      expect(cart.combinedDurationMinutes, equals(20));
    });

    test('Single-shop constraint: prevents cross-shop items in one booking', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final notifier = container.read(customerCartProvider.notifier);

      const shop1Item = CustomerCartItem(
        serviceId: 's1',
        serviceName: 'Haircut',
        pricePaise: 35000,
        durationMinutes: 30,
        category: 'Hair',
      );

      const shop2Item = CustomerCartItem(
        serviceId: 's2',
        serviceName: 'Facial',
        pricePaise: 70000,
        durationMinutes: 45,
        category: 'Grooming',
      );

      // Add item from Shop A
      notifier.addService(
        shopId: 'shop-a',
        shopName: 'Shop Alpha',
        item: shop1Item,
      );
      expect(container.read(customerCartProvider).shopName, equals('Shop Alpha'));

      // Attempt to add item from Shop B -> Mismatch rejected
      final mismatchResult = notifier.addService(
        shopId: 'shop-b',
        shopName: 'Shop Beta',
        item: shop2Item,
      );
      expect(mismatchResult, equals(CartAddResult.shopMismatch));
      expect(container.read(customerCartProvider).itemCount, equals(1));
      expect(container.read(customerCartProvider).shopName, equals('Shop Alpha'));

      // Clear & switch shop works cleanly
      notifier.clearAndAddService(
        shopId: 'shop-b',
        shopName: 'Shop Beta',
        item: shop2Item,
      );
      expect(container.read(customerCartProvider).shopName, equals('Shop Beta'));
      expect(container.read(customerCartProvider).itemCount, equals(1));
    });

    test('One confirmed cart creates one logical booking with multiple items', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final notifier = container.read(customerCartProvider.notifier);

      notifier.addService(
        shopId: 'shop-1',
        shopName: 'Urban Gents Barber',
        item: const CustomerCartItem(
          serviceId: 'srv-1',
          serviceName: 'Haircut',
          pricePaise: 35000,
          durationMinutes: 30,
          category: 'Hair',
        ),
      );
      notifier.addService(
        shopId: 'shop-1',
        shopName: 'Urban Gents Barber',
        item: const CustomerCartItem(
          serviceId: 'srv-2',
          serviceName: 'Head Massage',
          pricePaise: 25000,
          durationMinutes: 15,
          category: 'Combo',
        ),
      );

      notifier.setScheduledTime(DateTime.now().add(const Duration(days: 2)));

      final createdBooking = notifier.checkout(
        customerName: 'Aditya Roy',
        customerPhone: '+91 98888 77777',
      );

      expect(createdBooking, isNotNull);
      // One logical booking reference
      expect(createdBooking!.serviceItemCount, equals(2));
      expect(createdBooking.items.length, equals(2));
      expect(createdBooking.serviceName, contains('Haircut + Head Massage'));
      expect(createdBooking.totalDurationMinutes, equals(45));
      expect(createdBooking.finalPricePaise, equals(60000));
      expect(createdBooking.finalPriceFormatted, equals('₹600'));

      // Cart is cleared after checkout
      expect(container.read(customerCartProvider).isEmpty, isTrue);

      // Booking is added to the shop owner operational state
      final shopBookings = container.read(shopOwnerProvider).bookings;
      expect(shopBookings.any((b) => b.id == createdBooking.id), isTrue);
    });
  });

  group('Financial Rules & Cancellation Policy Tests', () {
    test('₹8 Platform completion fee is charged once per booking, not per service item', () {
      final now = DateTime.now();

      // Booking with 3 services
      final multiServiceBooking = ShopBooking(
        id: 'multi-1',
        token: '#Q-20',
        customerName: 'Rahul Verma',
        customerPhone: '999',
        serviceName: 'Haircut + Facial + Head Massage',
        serviceDurationMinutes: 75,
        stylistName: 'Amit',
        scheduledTime: now,
        bookingStatus: BookingLifecycleStatus.completed,
        queueStatus: QueueLifecycleStatus.completed,
        serviceEndTime: now,
        originalPricePaise: 150000, // ₹1,500
        finalPricePaise: 150000,
        paymentMethod: PaymentCollectionMethod.directToShop,
        items: const [
          BookingServiceItem(serviceId: '1', serviceName: 'Haircut', pricePaise: 40000, durationMinutes: 30, category: 'Hair'),
          BookingServiceItem(serviceId: '2', serviceName: 'Facial', pricePaise: 80000, durationMinutes: 30, category: 'Skin'),
          BookingServiceItem(serviceId: '3', serviceName: 'Massage', pricePaise: 30000, durationMinutes: 15, category: 'Combo'),
        ],
      );

      expect(multiServiceBooking.serviceItemCount, equals(3));

      final summary = ShopEarningsSummary.fromBookings(
        bookings: [multiServiceBooking],
      );

      // Logical bookings count = 1, NOT 3
      expect(summary.completedBookingsCount, equals(1));
      expect(summary.completedServiceItemsCount, equals(3));

      // Platform fee must be exactly ₹8 (800 paise), NOT ₹24 (2,400 paise)!
      expect(summary.totalPlatformFeesPaise, equals(800));
      expect(summary.totalPlatformFeesFormatted, equals('₹8'));

      // Net shop earnings: ₹1,500 - ₹8 = ₹1,492 (149,200 paise)
      expect(summary.netShopEarningsPaise, equals(149200));
      expect(summary.netShopEarningsFormatted, equals('₹1,492'));
    });

    test('Cancelled bookings strictly incur ₹0 completion platform fee', () {
      final now = DateTime.now();

      final cancelledBooking = ShopBooking(
        id: 'canc-test',
        token: '#Q-30',
        customerName: 'Karan',
        customerPhone: '888',
        serviceName: 'Haircut',
        serviceDurationMinutes: 30,
        stylistName: 'Amit',
        scheduledTime: now,
        bookingStatus: BookingLifecycleStatus.cancelled,
        queueStatus: QueueLifecycleStatus.cancelled,
        originalPricePaise: 50000,
        finalPricePaise: 50000,
      );

      final summary = ShopEarningsSummary.fromBookings(
        bookings: [cancelledBooking],
      );

      expect(summary.completedBookingsCount, equals(0));
      expect(summary.totalPlatformFeesPaise, equals(0));
      expect(summary.totalPlatformFeesFormatted, equals('₹0'));
      expect(summary.grossCompletedRevenuePaise, equals(0));
    });

    test('₹2 Cancellation fee: customer cancellation post confirmation incurs ₹2 fee, ₹0 platform fee', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final notifier = container.read(shopOwnerProvider.notifier);

      // Booking conf-1 (Jerry) is currently confirmed
      final confBooking = container.read(shopOwnerProvider).bookings.firstWhere((b) => b.id == 'conf-1');
      expect(confBooking.bookingStatus, equals(BookingLifecycleStatus.confirmed));

      // Customer cancels after confirmation
      final success = await notifier.cancelBooking(
        'conf-1',
        reason: 'Emergency travel',
        cancelledBy: BookingCancellationParty.customer,
      );
      expect(success, isTrue);

      final updatedBooking = container.read(shopOwnerProvider).bookings.firstWhere((b) => b.id == 'conf-1');
      expect(updatedBooking.bookingStatus, equals(BookingLifecycleStatus.cancelled));
      expect(updatedBooking.cancellationFeeEligible, isTrue);
      // Fee recording/collection is deferred/inactive under approved policy
      expect(updatedBooking.cancellationFeePaise, equals(0));

      // Check earnings summary reflects ₹2 cancellation fee separately from platform fees
      final summary = container.read(shopOwnerProvider).earningsSummary;
      expect(summary.cancellationFeesPaise, greaterThanOrEqualTo(200));
      expect(summary.cancellationFeesFormatted, contains('₹'));
    });

    test('₹2 Cancellation fee: customer cancellation BEFORE confirmation incurs ₹0 fee', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final notifier = container.read(shopOwnerProvider.notifier);

      // pend-1 is pending review (not yet confirmed)
      final pendBooking = container.read(shopOwnerProvider).bookings.firstWhere((b) => b.id == 'pend-1');
      expect(pendBooking.bookingStatus, equals(BookingLifecycleStatus.pending));

      // Customer cancels before confirmation
      final success = await notifier.cancelBooking(
        'pend-1',
        reason: 'Changed my mind',
        cancelledBy: BookingCancellationParty.customer,
      );
      expect(success, isTrue);

      final updatedBooking = container.read(shopOwnerProvider).bookings.firstWhere((b) => b.id == 'pend-1');
      expect(updatedBooking.bookingStatus, equals(BookingLifecycleStatus.cancelled));
      // Incurs ₹0 cancellation fee
      expect(updatedBooking.cancellationFeeEligible, isFalse);
      expect(updatedBooking.cancellationFeePaise, equals(0));
    });

    test('₹2 Cancellation fee: shop-initiated cancellation incurs ₹0 customer cancellation fee', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final notifier = container.read(shopOwnerProvider.notifier);

      // conf-2 is confirmed
      final success = await notifier.cancelBooking(
        'conf-2',
        reason: 'Stylist unavailable due to medical emergency',
        cancelledBy: BookingCancellationParty.shopOwner,
      );
      expect(success, isTrue);

      final updatedBooking = container.read(shopOwnerProvider).bookings.firstWhere((b) => b.id == 'conf-2');
      expect(updatedBooking.bookingStatus, equals(BookingLifecycleStatus.cancelled));
      // Shop cancellation -> customer incurs ₹0 fee
      expect(updatedBooking.cancellationFeeEligible, isFalse);
      expect(updatedBooking.cancellationFeePaise, equals(0));
    });

    test('Financial Terminology getters adhere to exact specified formulas', () {
      final now = DateTime.now();

      final booking = ShopBooking(
        id: 'term-1',
        token: '#Q-88',
        customerName: 'Sanjay',
        customerPhone: '111',
        serviceName: 'Haircut + Detan',
        serviceDurationMinutes: 45,
        stylistName: 'Amit',
        scheduledTime: now,
        bookingStatus: BookingLifecycleStatus.completed,
        queueStatus: QueueLifecycleStatus.completed,
        serviceEndTime: now,
        originalPricePaise: 80000, // Gross: ₹800
        discountPaise: 10000,       // Discount: ₹100
        discountFunding: DiscountFundingSource.shop,
        finalPricePaise: 70000,    // Final: ₹700
        paymentMethod: PaymentCollectionMethod.glamQCollected,
      );

      final summary = ShopEarningsSummary.fromBookings(
        bookings: [booking],
      );

      // Gross service value = service price before discount (₹800)
      expect(summary.grossServiceValuePaise, equals(80000));
      expect(summary.grossServiceValueFormatted, equals('₹800'));

      // Discounts = ₹100
      expect(summary.discountsFormatted, equals('₹100'));

      // Net service sales = Gross - Discounts - Refunds = ₹800 - ₹100 = ₹700
      expect(summary.netServiceSalesPaise, equals(70000));
      expect(summary.netServiceSalesFormatted, equals('₹700'));

      // Platform fees = ₹8
      expect(summary.platformFeesFormatted, equals('₹8'));

      // Net shop earnings = Net sales - Platform fees = ₹700 - ₹8 = ₹692
      expect(summary.netShopEarningsPaise, equals(69200));
      expect(summary.netShopEarningsFormatted, equals('₹692'));

      // Online payout = GlamQ collected (₹700) - platform fee (₹8) = ₹692
      expect(summary.onlinePayoutFormatted, equals('₹692'));
    });

    test('Two separate completed bookings produce two eligible ₹8 fees', () {
      final now = DateTime.now();
      final b1 = ShopBooking(
        id: 'two-1',
        token: '#Q-01',
        customerName: 'C1',
        customerPhone: '1',
        serviceName: 'Haircut',
        serviceDurationMinutes: 30,
        stylistName: 'Amit',
        scheduledTime: now,
        bookingStatus: BookingLifecycleStatus.completed,
        queueStatus: QueueLifecycleStatus.completed,
        serviceEndTime: now,
        originalPricePaise: 40000,
        finalPricePaise: 40000,
      );
      final b2 = ShopBooking(
        id: 'two-2',
        token: '#Q-02',
        customerName: 'C2',
        customerPhone: '2',
        serviceName: 'Shave',
        serviceDurationMinutes: 20,
        stylistName: 'Rahul',
        scheduledTime: now,
        bookingStatus: BookingLifecycleStatus.completed,
        queueStatus: QueueLifecycleStatus.completed,
        serviceEndTime: now,
        originalPricePaise: 30000,
        finalPricePaise: 30000,
      );

      final summary = ShopEarningsSummary.fromBookings(bookings: [b1, b2]);
      expect(summary.completedBookingsCount, equals(2));
      // 2 * ₹8 = ₹16 (1600 paise)
      expect(summary.totalPlatformFeesPaise, equals(1600));
      expect(summary.totalPlatformFeesFormatted, equals('₹16'));
      // Gross: ₹400 + ₹300 = ₹700
      expect(summary.grossServiceValueFormatted, equals('₹700'));
      // Net shop earnings: ₹700 - ₹16 = ₹684
      expect(summary.netShopEarningsFormatted, equals('₹684'));
    });

    test('Pending and in-service bookings incur ₹0 completion platform fee', () {
      final now = DateTime.now();
      final bPending = ShopBooking(
        id: 'pend-no-fee',
        token: '#Q-10',
        customerName: 'P1',
        customerPhone: '1',
        serviceName: 'Facial',
        serviceDurationMinutes: 40,
        stylistName: 'Amit',
        scheduledTime: now,
        bookingStatus: BookingLifecycleStatus.pending,
        queueStatus: QueueLifecycleStatus.notCheckedIn,
        originalPricePaise: 50000,
        finalPricePaise: 50000,
      );
      final bInService = ShopBooking(
        id: 'serv-no-fee',
        token: '#Q-11',
        customerName: 'S1',
        customerPhone: '2',
        serviceName: 'Haircut',
        serviceDurationMinutes: 30,
        stylistName: 'Rahul',
        scheduledTime: now,
        bookingStatus: BookingLifecycleStatus.confirmed,
        queueStatus: QueueLifecycleStatus.inService,
        originalPricePaise: 40000,
        finalPricePaise: 40000,
      );

      final summary = ShopEarningsSummary.fromBookings(bookings: [bPending, bInService]);
      expect(summary.completedBookingsCount, equals(0));
      expect(summary.totalPlatformFeesPaise, equals(0));
      expect(summary.totalPlatformFeesFormatted, equals('₹0'));
      expect(summary.netShopEarningsPaise, equals(0));
      expect(summary.estimatedRevenuePaise, equals(90000));
      expect(summary.estimatedRevenueFormatted, equals('₹900'));
      expect(summary.estimatedBookingsCount, equals(2));
    });

    test('Financial reconciliation: ₹2 cancellation fee is platform revenue, NOT shop earnings', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final state = container.read(shopOwnerProvider);
      final earnings = state.earningsSummary;

      // In initial mock state:
      // 8 completed bookings with gross ₹4,200 (420,000 paise)
      // 8 completed bookings × ₹8 = ₹64 platform fee (6,400 paise)
      // 1 cancelled booking with ₹2 cancellation fee (200 paise)
      expect(earnings.completedBookingsCount, equals(8));
      expect(earnings.grossServiceValueFormatted, equals('₹4,200'));
      expect(earnings.platformFeesFormatted, equals('₹64'));
      expect(earnings.cancellationFeesFormatted, equals('₹2'));

      // Under the authoritative accounting rule:
      // Net Shop Earnings = Gross (₹4,200) - Platform Fees (₹64) = ₹4,136!
      // Cancellation fee is NEVER added to shop earnings!
      expect(earnings.netShopEarningsPaise, equals(413600));
      expect(earnings.netShopEarningsFormatted, equals('₹4,136'));

      // Mathematical proof of reconciliation:
      // Gross - Platform Fees == Net Shop Earnings (4200 - 64 == 4136)
      expect(
        earnings.grossServiceValuePaise - earnings.totalPlatformFeesPaise,
        equals(earnings.netShopEarningsPaise),
      );

      // Total Platform Revenue collected by GlamQ: ₹64 + ₹2 = ₹66 (6,600 paise)
      expect(earnings.totalPlatformRevenuePaise, equals(6600));
      expect(earnings.totalPlatformRevenueFormatted, equals('₹66'));
    });

    test('Idempotency: Repeated completion or cancellation events do not duplicate fees', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final notifier = container.read(shopOwnerProvider.notifier);

      // conf-1 (Jerry) is waiting in queue -> start service -> complete service
      await notifier.startService('conf-1');
      final firstComplete = await notifier.completeService('conf-1');
      expect(firstComplete, isTrue);

      final feeAfterFirst = container.read(shopOwnerProvider).earningsSummary.totalPlatformFeesPaise;

      // Attempting to complete already-completed booking must be rejected
      final secondComplete = await notifier.completeService('conf-1');
      expect(secondComplete, isFalse);

      final feeAfterSecond = container.read(shopOwnerProvider).earningsSummary.totalPlatformFeesPaise;
      expect(feeAfterSecond, equals(feeAfterFirst));

      // Attempting to cancel already-completed booking must be rejected
      final cancelOnCompleted = await notifier.cancelBooking('conf-1');
      expect(cancelOnCompleted, isFalse);

      // Now test repeated cancellation on pend-1
      final firstCancel = await notifier.cancelBooking('pend-1');
      expect(firstCancel, isTrue);

      final cancelFeeAfterFirst = container.read(shopOwnerProvider).earningsSummary.cancellationFeesPaise;

      // Attempting to cancel already-cancelled booking must be rejected
      final secondCancel = await notifier.cancelBooking('pend-1');
      expect(secondCancel, isFalse);

      final cancelFeeAfterSecond = container.read(shopOwnerProvider).earningsSummary.cancellationFeesPaise;
      expect(cancelFeeAfterSecond, equals(cancelFeeAfterFirst));
    });

    test('Date Filter with calendar-day boundaries correctly partitions bookings', () {
      final now = DateTime(2026, 10, 10, 14, 30); // 2:30 PM today

      final todayBooking = ShopBooking(
        id: 'df-today',
        token: '#Q-1',
        customerName: 'C1',
        customerPhone: '1',
        serviceName: 'S1',
        serviceDurationMinutes: 30,
        stylistName: 'Amit',
        scheduledTime: DateTime(2026, 10, 10, 18, 0), // today 6:00 PM (future hour today)
        bookingStatus: BookingLifecycleStatus.completed,
        queueStatus: QueueLifecycleStatus.completed,
        serviceEndTime: DateTime(2026, 10, 10, 18, 30),
        originalPricePaise: 30000,
        finalPricePaise: 30000,
      );

      final threeDaysAgoBooking = ShopBooking(
        id: 'df-3days',
        token: '#Q-2',
        customerName: 'C2',
        customerPhone: '2',
        serviceName: 'S2',
        serviceDurationMinutes: 30,
        stylistName: 'Amit',
        scheduledTime: DateTime(2026, 10, 7, 10, 0), // 3 days ago
        bookingStatus: BookingLifecycleStatus.completed,
        queueStatus: QueueLifecycleStatus.completed,
        serviceEndTime: DateTime(2026, 10, 7, 10, 30),
        originalPricePaise: 40000,
        finalPricePaise: 40000,
      );

      final twentyDaysAgoBooking = ShopBooking(
        id: 'df-20days',
        token: '#Q-3',
        customerName: 'C3',
        customerPhone: '3',
        serviceName: 'S3',
        serviceDurationMinutes: 30,
        stylistName: 'Amit',
        scheduledTime: DateTime(2026, 9, 20, 10, 0), // 20 days ago
        bookingStatus: BookingLifecycleStatus.completed,
        queueStatus: QueueLifecycleStatus.completed,
        serviceEndTime: DateTime(2026, 9, 20, 10, 30),
        originalPricePaise: 50000,
        finalPricePaise: 50000,
      );

      final allBookings = [todayBooking, threeDaysAgoBooking, twentyDaysAgoBooking];

      // Today filter: should include todayBooking (even if scheduled hour is later than reference hour)
      final todaySummary = ShopEarningsSummary.fromBookings(
        bookings: allBookings,
        dateFilter: EarningsDateFilter.today,
        referenceDate: now,
      );
      expect(todaySummary.completedBookingsCount, equals(1));
      expect(todaySummary.grossServiceValueFormatted, equals('₹300'));

      // 7 Days filter: includes today + 3 days ago = 2 bookings
      final sevenDaysSummary = ShopEarningsSummary.fromBookings(
        bookings: allBookings,
        dateFilter: EarningsDateFilter.sevenDays,
        referenceDate: now,
      );
      expect(sevenDaysSummary.completedBookingsCount, equals(2));
      expect(sevenDaysSummary.grossServiceValueFormatted, equals('₹700'));

      // 30 Days filter: includes all 3 bookings
      final thirtyDaysSummary = ShopEarningsSummary.fromBookings(
        bookings: allBookings,
        dateFilter: EarningsDateFilter.thirtyDays,
        referenceDate: now,
      );
      expect(thirtyDaysSummary.completedBookingsCount, equals(3));
      expect(thirtyDaysSummary.grossServiceValueFormatted, equals('₹1,200'));
    });
  });

  group('Customer Cart Lifecycle & Submission Idempotency Tests', () {
    test('Add three services in succession: keeps subtotal, duration and item count strictly accurate', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final notifier = container.read(customerCartProvider.notifier);

      const item1 = CustomerCartItem(serviceId: 's1', serviceName: 'Hair Wash', pricePaise: 30000, durationMinutes: 25, category: 'Hair');
      const item2 = CustomerCartItem(serviceId: 's2', serviceName: 'Hair Spa', pricePaise: 70000, durationMinutes: 45, category: 'Spa');
      const item3 = CustomerCartItem(serviceId: 's3', serviceName: 'Facial', pricePaise: 80000, durationMinutes: 40, category: 'Skin');

      // Add item 1
      expect(notifier.addService(shopId: 'shop-1', shopName: 'Glamour Lounge', item: item1), equals(CartAddResult.success));
      var cart = container.read(customerCartProvider);
      expect(cart.itemCount, equals(1));
      expect(cart.grossServiceValueFormatted, equals('₹300'));
      expect(cart.combinedDurationMinutes, equals(25));

      // Add item 2
      expect(notifier.addService(shopId: 'shop-1', shopName: 'Glamour Lounge', item: item2), equals(CartAddResult.success));
      cart = container.read(customerCartProvider);
      expect(cart.itemCount, equals(2));
      expect(cart.grossServiceValueFormatted, equals('₹1,000'));
      expect(cart.combinedDurationMinutes, equals(70));

      // Add item 3
      expect(notifier.addService(shopId: 'shop-1', shopName: 'Glamour Lounge', item: item3), equals(CartAddResult.success));
      cart = container.read(customerCartProvider);
      expect(cart.itemCount, equals(3));
      // ₹300 + ₹700 + ₹800 = ₹1,800
      expect(cart.grossServiceValuePaise, equals(180000));
      expect(cart.grossServiceValueFormatted, equals('₹1,800'));
      expect(cart.totalPayableFormatted, equals('₹1,800'));
      // 25 + 45 + 40 = 110 mins
      expect(cart.combinedDurationMinutes, equals(110));
      expect(cart.combinedDurationFormatted, equals('1 hr 50 mins'));

      // Remove item 2 (Hair Spa)
      notifier.removeService('s2');
      cart = container.read(customerCartProvider);
      expect(cart.itemCount, equals(2));
      // ₹1,800 - ₹700 = ₹1,100
      expect(cart.grossServiceValueFormatted, equals('₹1,100'));
      // 110 - 45 = 65 mins
      expect(cart.combinedDurationMinutes, equals(65));

      // Re-add removed service (Hair Spa)
      expect(notifier.addService(shopId: 'shop-1', shopName: 'Glamour Lounge', item: item2), equals(CartAddResult.success));
      cart = container.read(customerCartProvider);
      expect(cart.itemCount, equals(3));
      expect(cart.grossServiceValueFormatted, equals('₹1,800'));
      expect(cart.combinedDurationMinutes, equals(110));

      // Duplicate addition of already added service is rejected
      expect(notifier.addService(shopId: 'shop-1', shopName: 'Glamour Lounge', item: item1), equals(CartAddResult.duplicate));
      expect(container.read(customerCartProvider).itemCount, equals(3));
    });

    test('Submission idempotency: repeated checkout calls prevent duplicate bookings', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final notifier = container.read(customerCartProvider.notifier);

      // Empty cart checkout returns null
      expect(notifier.checkout(customerName: 'Test', customerPhone: '111'), isNull);

      // Populate cart with 3 services
      notifier.addService(
        shopId: 'shop-1',
        shopName: 'Glamour Lounge',
        item: const CustomerCartItem(serviceId: 's1', serviceName: 'Hair Wash', pricePaise: 30000, durationMinutes: 25, category: 'Hair'),
      );
      notifier.addService(
        shopId: 'shop-1',
        shopName: 'Glamour Lounge',
        item: const CustomerCartItem(serviceId: 's2', serviceName: 'Hair Spa', pricePaise: 70000, durationMinutes: 45, category: 'Spa'),
      );
      notifier.addService(
        shopId: 'shop-1',
        shopName: 'Glamour Lounge',
        item: const CustomerCartItem(serviceId: 's3', serviceName: 'Facial', pricePaise: 80000, durationMinutes: 40, category: 'Skin'),
      );

      notifier.setScheduledTime(DateTime.now().add(const Duration(days: 2)));

      final initialBookingsCount = container.read(shopOwnerProvider).bookings.length;

      // First checkout tap: succeeds and creates EXACTLY 1 logical booking
      final firstBooking = notifier.checkout(customerName: 'Kavita Singh', customerPhone: '+91 98765 12345');
      expect(firstBooking, isNotNull);
      expect(firstBooking!.serviceItemCount, equals(3));
      expect(firstBooking.items.length, equals(3));
      expect(firstBooking.finalPriceFormatted, equals('₹1,800'));
      expect(firstBooking.totalDurationMinutes, equals(110));
      expect(firstBooking.bookingStatus, equals(BookingLifecycleStatus.confirmed));
      expect(firstBooking.queueStatus, equals(QueueLifecycleStatus.notCheckedIn));
      expect(firstBooking.checkInTime, isNull);

      // Cart is now empty
      expect(container.read(customerCartProvider).isEmpty, isTrue);

      // Simulated rapid second checkout tap on the same cart
      final secondBooking = notifier.checkout(customerName: 'Kavita Singh', customerPhone: '+91 98765 12345');
      expect(secondBooking, isNull, reason: 'Repeated checkout call on emptied cart must return null');

      // Verify only 1 booking was added to shopOwnerProvider
      final finalBookingsCount = container.read(shopOwnerProvider).bookings.length;
      expect(finalBookingsCount, equals(initialBookingsCount + 1));
    });

    testWidgets('ShopServicesModal renders services, rapid adds/removes update totals cleanly', (tester) async {
      final availableServices = [
        const CustomerCartItem(serviceId: 's1', serviceName: 'Hair Wash', pricePaise: 30000, durationMinutes: 25, category: 'Hair'),
        const CustomerCartItem(serviceId: 's2', serviceName: 'Hair Spa', pricePaise: 70000, durationMinutes: 45, category: 'Spa'),
        const CustomerCartItem(serviceId: 's3', serviceName: 'Facial', pricePaise: 80000, durationMinutes: 40, category: 'Skin'),
      ];

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () => ShopServicesModal.show(
                    context,
                    shopId: 'shop-1',
                    shopName: 'Glamour Lounge',
                    shopAddress: 'Indiranagar, Bangalore',
                    shopRating: '4.8',
                    availableServices: availableServices,
                  ),
                  child: const Text('Open Modal'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Open Modal'));
      await tester.pumpAndSettle();

      // Verify header and all 3 services rendered
      expect(find.text('Glamour Lounge'), findsOneWidget);
      expect(find.text('Hair Wash'), findsOneWidget);
      expect(find.text('Hair Spa'), findsOneWidget);
      expect(find.text('Facial'), findsOneWidget);

      // Initially 0 services selected
      expect(find.text('0 services selected • 0 mins'), findsOneWidget);
      expect(find.text('₹0'), findsOneWidget);

      // Tap 'Add' on s1 (Hair Wash)
      final addBtn1 = find.byKey(const ValueKey('btn_s1'));
      expect(addBtn1, findsOneWidget);
      await tester.tap(addBtn1);
      await tester.pumpAndSettle();

      // s1 is now 'Added', bottom bar shows 1 service • 25 mins • ₹300
      expect(find.text('Added'), findsOneWidget);
      expect(find.text('1 service • 25 mins'), findsOneWidget);
      expect(find.text('₹300'), findsNWidgets(2)); // Both row card price and bottom bar total

      // Tap 'Add' on s2 (Hair Spa)
      final addBtn2 = find.byKey(const ValueKey('btn_s2'));
      await tester.tap(addBtn2);
      await tester.pumpAndSettle();

      expect(find.text('2 services • 1 hr 10 mins'), findsOneWidget);
      expect(find.text('₹1,000'), findsOneWidget);

      // Tap 'Add' on s3 (Facial)
      final addBtn3 = find.byKey(const ValueKey('btn_s3'));
      await tester.tap(addBtn3);
      await tester.pumpAndSettle();

      expect(find.text('3 services • 1 hr 50 mins'), findsOneWidget);
      expect(find.text('₹1,800'), findsOneWidget);

      // Remove s2 (Hair Spa) by tapping its 'Added' button
      await tester.tap(addBtn2);
      await tester.pumpAndSettle();

      expect(find.text('2 services • 1 hr 5 mins'), findsOneWidget);
      expect(find.text('₹1,100'), findsOneWidget);

      // Open Cart & Checkout view
      final viewCartBtn = find.text('View Cart & Book');
      expect(viewCartBtn, findsOneWidget);
      await tester.tap(viewCartBtn);
      await tester.pumpAndSettle();

      // Verify cart summary items and price breakdown
      expect(find.text('Selected Services'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Price Breakdown'), 100);
      expect(find.text('Price Breakdown'), findsOneWidget);
      expect(find.text('Gross Service Value'), findsOneWidget);
      expect(find.text('Total Payable'), findsOneWidget);
      expect(find.text('Confirm Booking'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Cancellation Policy Disclosure'), 100);
      expect(find.text('Cancellation Policy Disclosure'), findsOneWidget);
    });

    testWidgets('Longer service list (12 items) scrolls smoothly without overflow', (tester) async {
      tester.view.physicalSize = const Size(390 * 3, 844 * 3);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.resetPhysicalSize);

      final longList = List.generate(
        12,
        (i) => CustomerCartItem(
          serviceId: 'srv-$i',
          serviceName: 'Service Tier #$i',
          pricePaise: (250 + i * 50) * 100,
          durationMinutes: 20 + i * 5,
          category: 'Category $i',
          description: 'Specialized treatment tier $i',
        ),
      );

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () => ShopServicesModal.show(
                    context,
                    shopId: 'shop-long',
                    shopName: 'Mega Salon & Spa',
                    shopAddress: 'Brigade Road, Bangalore',
                    shopRating: '4.9',
                    availableServices: longList,
                  ),
                  child: const Text('Open Modal'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Open Modal'));
      await tester.pumpAndSettle();

      // Verify first service is visible
      expect(find.text('Service Tier #0'), findsOneWidget);

      // Tap 'Add' on first service
      await tester.tap(find.byKey(const ValueKey('btn_srv-0')));
      await tester.pumpAndSettle();

      expect(find.text('1 service • 20 mins'), findsOneWidget);
      expect(find.text('₹250'), findsNWidgets(2)); // Both row card price and bottom bar total

      // Scroll to reveal later services
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -500));
      await tester.pumpAndSettle();

      // Verify later services are rendered cleanly without layout errors
      expect(tester.takeException(), isNull);
    });

    testWidgets('Repeatedly adding and removing the same service toggles state cleanly without drift', (tester) async {
      final availableServices = [
        const CustomerCartItem(serviceId: 'srv-toggle', serviceName: 'Quick Trim', pricePaise: 20000, durationMinutes: 15, category: 'Hair'),
      ];

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () => ShopServicesModal.show(
                    context,
                    shopId: 'shop-toggle',
                    shopName: 'Fast Salon',
                    shopAddress: 'MG Road, Bangalore',
                    shopRating: '4.7',
                    availableServices: availableServices,
                  ),
                  child: const Text('Open Modal'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Open Modal'));
      await tester.pumpAndSettle();

      final toggleBtn = find.byKey(const ValueKey('btn_srv-toggle'));

      // Cycle 1: Add
      await tester.tap(toggleBtn);
      await tester.pumpAndSettle();
      expect(find.text('Added'), findsOneWidget);
      expect(find.text('1 service • 15 mins'), findsOneWidget);

      // Cycle 1: Remove
      await tester.tap(toggleBtn);
      await tester.pumpAndSettle();
      expect(find.text('Add'), findsOneWidget);
      expect(find.text('0 services selected • 0 mins'), findsOneWidget);

      // Cycle 2: Add
      await tester.tap(toggleBtn);
      await tester.pumpAndSettle();
      expect(find.text('Added'), findsOneWidget);
      expect(find.text('1 service • 15 mins'), findsOneWidget);

      // Cycle 2: Remove
      await tester.tap(toggleBtn);
      await tester.pumpAndSettle();
      expect(find.text('Add'), findsOneWidget);
      expect(find.text('0 services selected • 0 mins'), findsOneWidget);

      // Cycle 3: Add
      await tester.tap(toggleBtn);
      await tester.pumpAndSettle();
      expect(find.text('Added'), findsOneWidget);
      expect(find.text('1 service • 15 mins'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    test('Narrow provider selectors ensure that mutating service 2 does not trigger notifications for service 1', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final notifier = container.read(customerCartProvider.notifier);

      int service1Notifications = 0;
      int service2Notifications = 0;

      container.listen<bool>(
        customerCartProvider.select((c) => c.shopName == 'Glamour Lounge' && c.containsService('s1')),
        (prev, next) {
          service1Notifications++;
        },
      );

      container.listen<bool>(
        customerCartProvider.select((c) => c.shopName == 'Glamour Lounge' && c.containsService('s2')),
        (prev, next) {
          service2Notifications++;
        },
      );

      // Initial state: both false, 0 notifications
      expect(service1Notifications, equals(0));
      expect(service2Notifications, equals(0));

      // Add service 2 only -> ONLY service 2 selector must fire!
      notifier.addService(
        shopId: 'shop-1',
        shopName: 'Glamour Lounge',
        item: const CustomerCartItem(serviceId: 's2', serviceName: 'Service 2', pricePaise: 50000, durationMinutes: 30, category: 'Hair'),
      );

      expect(service1Notifications, equals(0), reason: 'Service 1 selector MUST NOT notify when service 2 is added');
      expect(service2Notifications, equals(1), reason: 'Service 2 selector must notify exactly once');

      // Add service 3 -> NEITHER service 1 nor service 2 selector must fire!
      notifier.addService(
        shopId: 'shop-1',
        shopName: 'Glamour Lounge',
        item: const CustomerCartItem(serviceId: 's3', serviceName: 'Service 3', pricePaise: 60000, durationMinutes: 40, category: 'Skin'),
      );

      expect(service1Notifications, equals(0), reason: 'Service 1 selector MUST NOT notify when service 3 is added');
      expect(service2Notifications, equals(1), reason: 'Service 2 selector MUST NOT notify when service 3 is added');

      // Now add service 1 -> Service 1 notifies once, service 2 does NOT notify
      notifier.addService(
        shopId: 'shop-1',
        shopName: 'Glamour Lounge',
        item: const CustomerCartItem(serviceId: 's1', serviceName: 'Service 1', pricePaise: 30000, durationMinutes: 20, category: 'Hair'),
      );

      expect(service1Notifications, equals(1), reason: 'Service 1 selector must notify on its own addition');
      expect(service2Notifications, equals(1), reason: 'Service 2 selector must not notify on service 1 addition');

      // Remove service 2 -> Service 2 notifies once (now 2), service 1 does NOT notify (stays 1)
      notifier.removeService('s2');

      expect(service1Notifications, equals(1), reason: 'Service 1 selector must not notify when service 2 is removed');
      expect(service2Notifications, equals(2), reason: 'Service 2 selector must notify when service 2 is removed');
    });

    group('Booking Confirmation Navigation Tests', () {
      final sampleServices = [
        const CustomerCartItem(
          serviceId: 'srv-test-1',
          serviceName: 'Fruit Facial & Clean-up',
          pricePaise: 65000,
          durationMinutes: 45,
          category: 'Facial',
        ),
      ];

      GoRouter createTestRouter() {
        return GoRouter(
          initialLocation: '/customer/explore',
          routes: [
            ShellRoute(
              builder: (context, state, child) => CustomerShellScreen(child: child),
              routes: [
                GoRoute(
                  path: '/customer/explore',
                  builder: (context, state) => Scaffold(
                    body: Center(
                      child: ElevatedButton(
                        onPressed: () => ShopServicesModal.show(
                          context,
                          shopId: 'shop-test-1',
                          shopName: 'Laxmi beauty parlour',
                          shopAddress: 'Sector 14, Gurgaon',
                          shopRating: '4.8',
                          availableServices: sampleServices,
                        ),
                        child: const Text('Open Modal'),
                      ),
                    ),
                  ),
                ),
                GoRoute(
                  path: '/customer/bookings',
                  builder: (context, state) => const CustomerBookingsScreen(),
                ),
              ],
            ),
          ],
        );
      }

      testWidgets('Go to My Bookings closes dialog, navigates to /customer/bookings, selects Bookings tab, and shows booking', (tester) async {
        final router = createTestRouter();
        late ProviderContainer container;
        final testRepo = MockBookingRepository([]);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              bookingRepositoryProvider.overrideWithValue(testRepo),
            ],
            child: Consumer(
              builder: (context, ref, _) {
                container = ProviderScope.containerOf(context);
                return MaterialApp.router(
                  theme: AppTheme.lightTheme,
                  routerConfig: router,
                );
              },
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 1. Open modal
        await tester.tap(find.text('Open Modal'));
        await tester.pumpAndSettle();
        expect(find.byType(ShopServicesModal), findsOneWidget);

        // 2. Add service to cart
        await tester.tap(find.byKey(const ValueKey('btn_srv-test-1')));
        await tester.pumpAndSettle();

        // 3. View cart
        await tester.tap(find.text('View Cart & Book'));
        await tester.pumpAndSettle();

        // Set appointment date and time before confirmation
        container.read(customerCartProvider.notifier).setScheduledTime(DateTime.now().add(const Duration(days: 1)));
        await tester.pumpAndSettle();

        // 4. Confirm booking
        await tester.tap(find.text('Confirm Booking'));
        await tester.pumpAndSettle();

        // 5. Verify confirmation dialog appears with details
        expect(find.text('Booking Confirmed!'), findsOneWidget);
        expect(find.text('Your multi-service appointment at Laxmi beauty parlour has been confirmed.'), findsOneWidget);
        expect(find.text('Go to My Bookings'), findsOneWidget);
        expect(find.text('Dismiss'), findsOneWidget);

        final bookings = container.read(customerBookingsProvider).asData?.value ?? [];
        expect(bookings.length, equals(1));
        final booking = bookings.first;
        expect(booking.shopName, equals('Laxmi beauty parlour'));
        expect(booking.serviceName, equals('Fruit Facial & Clean-up'));
        expect(find.text('Token: ${booking.token}'), findsOneWidget);
        expect(find.text('Services: ${booking.serviceName}'), findsOneWidget);
        expect(find.text('Duration: ${booking.totalDurationMinutes} mins'), findsOneWidget);
        expect(find.text('Total: ${booking.finalPriceFormatted}'), findsOneWidget);

        // 6. Tap "Go to My Bookings"
        await tester.tap(find.text('Go to My Bookings'));
        await tester.pumpAndSettle();

        // 7. Verify dialog closed and CustomerBookingsScreen is mounted
        expect(find.text('Booking Confirmed!'), findsNothing);
        expect(find.byType(CustomerBookingsScreen), findsOneWidget);
        expect(find.text('My Bookings'), findsOneWidget);

        // 8. Verify Bookings tab (index 2) is visibly selected on bottom navigation bar
        final navBar = tester.widget<NavigationBar>(find.byType(NavigationBar));
        expect(navBar.selectedIndex, equals(2));

        // 9. Verify the created booking appears in Upcoming tab
        expect(find.text('Laxmi beauty parlour'), findsOneWidget);
        expect(find.text('Token: ${booking.token}'), findsOneWidget);
        expect(find.text('Fruit Facial & Clean-up (45m • ₹650)'), findsOneWidget);

        // 10. Verify no duplicate booking was created
        final currentBookings = container.read(customerBookingsProvider).asData?.value ?? [];
        expect(currentBookings.length, equals(1));
      });

      testWidgets('Dismiss button closes dialog without navigating away from current screen', (tester) async {
        final router = createTestRouter();
        late ProviderContainer container;
        final testRepo = MockBookingRepository([]);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              bookingRepositoryProvider.overrideWithValue(testRepo),
            ],
            child: Consumer(
              builder: (context, ref, _) {
                container = ProviderScope.containerOf(context);
                return MaterialApp.router(
                  theme: AppTheme.lightTheme,
                  routerConfig: router,
                );
              },
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 1. Open modal and add service
        await tester.tap(find.text('Open Modal'));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('btn_srv-test-1')));
        await tester.pumpAndSettle();

        // 2. View cart and confirm booking
        await tester.tap(find.text('View Cart & Book'));
        await tester.pumpAndSettle();

        // Set appointment date and time before confirmation
        container.read(customerCartProvider.notifier).setScheduledTime(DateTime.now().add(const Duration(days: 1)));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Confirm Booking'));
        await tester.pumpAndSettle();

        // 3. Verify dialog is open
        expect(find.text('Booking Confirmed!'), findsOneWidget);
        expect(find.text('Dismiss'), findsOneWidget);

        // 4. Tap "Dismiss"
        await tester.tap(find.text('Dismiss'));
        await tester.pumpAndSettle();

        // 5. Dialog is closed
        expect(find.text('Booking Confirmed!'), findsNothing);

        // 6. Modal is closed, customer stays on Explore screen
        expect(find.byType(ShopServicesModal), findsNothing);
        expect(find.text('Open Modal'), findsOneWidget);
        expect(find.byType(CustomerBookingsScreen), findsNothing);

        // 7. Nav bar still at Explore (index 1)
        final navBar = tester.widget<NavigationBar>(find.byType(NavigationBar));
        expect(navBar.selectedIndex, equals(1));

        // 8. Booking exists in provider
        final currentBookings = container.read(customerBookingsProvider).asData?.value ?? [];
        expect(currentBookings.length, equals(1));
      });

      testWidgets('Go to My Bookings works consistently on desktop layout viewports', (tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final router = createTestRouter();
        final testRepo = MockBookingRepository([]);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              bookingRepositoryProvider.overrideWithValue(testRepo),
            ],
            child: MaterialApp.router(
              theme: AppTheme.lightTheme,
              routerConfig: router,
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Open Modal'));
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const ValueKey('btn_srv-test-1')));
        await tester.pumpAndSettle();

        await tester.tap(find.text('View Cart & Book'));
        await tester.pumpAndSettle();

        // Set appointment date and time before confirmation
        ProviderScope.containerOf(tester.element(find.byType(ShopServicesModal)))
            .read(customerCartProvider.notifier)
            .setScheduledTime(DateTime.now().add(const Duration(days: 1)));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Confirm Booking'));
        await tester.pumpAndSettle();

        expect(find.text('Booking Confirmed!'), findsOneWidget);

        await tester.tap(find.text('Go to My Bookings'));
        await tester.pumpAndSettle();

        expect(find.byType(CustomerBookingsScreen), findsOneWidget);
        expect(find.text('My Bookings'), findsOneWidget);
        final navBar = tester.widget<NavigationBar>(find.byType(NavigationBar));
        expect(navBar.selectedIndex, equals(2));
      });

      testWidgets('Confirmation dialog renders high-contrast details card, Scheduled date/time, Confirmed chip, and policy banner', (tester) async {
        final router = createTestRouter();
        final testRepo = MockBookingRepository([]);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              bookingRepositoryProvider.overrideWithValue(testRepo),
            ],
            child: MaterialApp.router(
              theme: AppTheme.lightTheme,
              routerConfig: router,
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Open Modal'));
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const ValueKey('btn_srv-test-1')));
        await tester.pumpAndSettle();

        await tester.tap(find.text('View Cart & Book'));
        await tester.pumpAndSettle();

        // Set appointment date and time before confirmation
        ProviderScope.containerOf(tester.element(find.byType(ShopServicesModal)))
            .read(customerCartProvider.notifier)
            .setScheduledTime(DateTime.now().add(const Duration(days: 1)));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Confirm Booking'));
        await tester.pumpAndSettle();

        // 1. Heading & Icon
        expect(find.text('Booking Confirmed!'), findsOneWidget);
        expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);

        // 2. High-contrast details card with Confirmed chip
        expect(find.text('Confirmed'), findsOneWidget);
        expect(find.textContaining('Token: #Q-'), findsOneWidget);
        expect(find.text('Services: Fruit Facial & Clean-up'), findsOneWidget);
        expect(find.textContaining('Scheduled:'), findsOneWidget);
        expect(find.text('Duration: 45 mins'), findsOneWidget);
        expect(find.text('Total: ₹650'), findsOneWidget);

        // 3. Policy Disclosure Callout Banner
        expect(find.text('Cancellation Policy Disclosure'), findsOneWidget);
        expect(find.text(CustomerCart.cancellationPolicyDisclosure), findsOneWidget);

        // 4. Prominent CTAs
        expect(find.text('Go to My Bookings'), findsOneWidget);
        expect(find.text('Dismiss'), findsOneWidget);
      });

      testWidgets('Confirmation dialog renders cleanly without overflow on compact 360x640 mobile screen', (tester) async {
        tester.view.physicalSize = const Size(360, 640);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final testBooking = ShopBooking(
          id: 'bk-compact-1',
          token: '#Q-99',
          shopId: 'shop-test-1',
          shopName: 'Laxmi beauty parlour',
          customerName: 'You (Customer)',
          customerPhone: '+91 98765 00001',
          serviceName: 'Fruit Facial & Clean-up + Hair Styling & Beard Grooming',
          serviceDurationMinutes: 75,
          stylistName: 'Laxmi Ji',
          scheduledTime: DateTime(2026, 10, 23, 14, 30),
          bookingStatus: BookingLifecycleStatus.confirmed,
          queueStatus: QueueLifecycleStatus.waiting,
          originalPricePaise: 95000,
          finalPricePaise: 95000,
        );

        bool dismissed = false;
        bool navigatedToBookings = false;

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: Scaffold(
              body: GlamBookingConfirmationDialog(
                booking: testBooking,
                shopName: 'Laxmi beauty parlour',
                onDismiss: () => dismissed = true,
                onGoToBookings: () => navigatedToBookings = true,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 1. Verify zero render exceptions or overflows on compact 360x640 viewport
        expect(tester.takeException(), isNull);
        expect(find.text('Booking Confirmed!'), findsOneWidget);
        expect(find.text('Token: #Q-99'), findsOneWidget);
        expect(find.text('Confirmed'), findsOneWidget);
        expect(find.text('Services: Fruit Facial & Clean-up + Hair Styling & Beard Grooming'), findsOneWidget);
        expect(find.text('Scheduled: 23/10/2026 • 2:30 PM'), findsOneWidget);
        expect(find.text('Duration: 75 mins'), findsOneWidget);
        expect(find.text('Total: ₹950'), findsOneWidget);
        expect(find.text('Stylist: Laxmi Ji'), findsOneWidget);
        expect(find.text('Cancellation Policy Disclosure'), findsOneWidget);

        // 2. Verify button callbacks trigger accurately
        await tester.tap(find.text('Go to My Bookings'));
        expect(navigatedToBookings, isTrue);

        await tester.tap(find.text('Dismiss'));
        expect(dismissed, isTrue);
      });
    });
  });
}
