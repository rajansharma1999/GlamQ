import 'package:flutter/foundation.dart';
import '../../../../core/constants/app_constants.dart';
import 'shop_booking.dart';

/// Supported date range filters for Shop Owner earnings and financial ledgers.
enum EarningsDateFilter {
  today('Today'),
  sevenDays('7 Days'),
  thirtyDays('30 Days'),
  all('All Time');

  final String label;
  const EarningsDateFilter(this.label);
}

/// Calculation layer and financial summary for Shop Owner earnings.
///
/// Integer paise is used for all calculations to prevent floating point inaccuracies.
/// 1 INR = 100 paise.
///
/// Adheres strictly to GlamQ Financial Policy:
/// - ₹8 Platform Fee charged once per completed logical booking (regardless of service count).
/// - ₹2 Customer Cancellation Fee charged once per eligible cancellation after confirmation.
/// - Cancelled bookings incur ₹0 platform fee.
/// - Clear distinction between Direct-to-Shop counter collections and GlamQ Online digital collections.
@immutable
class ShopEarningsSummary {
  /// Number of successfully completed bookings.
  final int completedBookingsCount;

  /// Total count of individual service items across completed bookings.
  final int completedServiceItemsCount;

  /// Gross service value in paise (original service prices before discounts and taxes).
  final int grossServiceValuePaise;

  /// Gross completed revenue in paise (final price realized before platform fees).
  final int grossCompletedRevenuePaise;

  /// Total platform fees charged in paise (₹8 per completed booking less reversals).
  final int totalPlatformFeesPaise;

  /// Active platform fee per completed booking in paise (from configuration).
  final int platformFeePerBookingPaise;

  /// Total customer cancellation fees charged in paise (₹2 per eligible cancellation).
  final int cancellationFeesPaise;

  /// Number of cancellations incurring the ₹2 cancellation fee.
  final int cancellationFeesCount;

  /// Active cancellation fee per eligible cancelled booking in paise.
  final int cancellationFeePerBookingPaise;

  /// Revenue collected directly at shop counter (Cash/UPI) in paise.
  final int directToShopCollectedPaise;

  /// Platform fees owed to GlamQ from direct-to-shop payments in paise.
  final int platformFeeOwedByShopPaise;

  /// Revenue collected online by GlamQ in paise.
  final int glamQCollectedPaise;

  /// Net amount payable by GlamQ to the shop in paise (Online payout).
  final int netGlamQPayoutPaise;

  /// Total refunds issued in paise.
  final int totalRefundsPaise;

  /// Total platform fee refunded / reversed due to customer refunds in paise.
  final int totalPlatformFeeReversalsPaise;

  /// Total customer discounts applied in paise.
  final int totalDiscountsPaise;

  /// Total taxes separated from service revenue in paise.
  final int totalTaxesPaise;

  /// Net service sales in paise (Gross service value - discounts - refunds, excluding taxes).
  final int netServiceSalesPaise;

  /// Net shop earnings in paise (Net service sales - platform fees).
  final int netShopEarningsPaise;

  /// Estimated revenue from upcoming and active bookings (pending, confirmed, in-service).
  final int estimatedRevenuePaise;

  /// Count of upcoming and active bookings included in estimated revenue.
  final int estimatedBookingsCount;

  /// Active date range filter applied to this summary.
  final EarningsDateFilter dateFilter;

  /// Whether this summary was calculated from mock/demo data.
  final bool isMockData;

  const ShopEarningsSummary({
    required this.completedBookingsCount,
    required this.completedServiceItemsCount,
    required this.grossServiceValuePaise,
    required this.grossCompletedRevenuePaise,
    required this.totalPlatformFeesPaise,
    required this.platformFeePerBookingPaise,
    required this.cancellationFeesPaise,
    required this.cancellationFeesCount,
    required this.cancellationFeePerBookingPaise,
    required this.directToShopCollectedPaise,
    required this.platformFeeOwedByShopPaise,
    required this.glamQCollectedPaise,
    required this.netGlamQPayoutPaise,
    required this.totalRefundsPaise,
    required this.totalPlatformFeeReversalsPaise,
    required this.totalDiscountsPaise,
    required this.totalTaxesPaise,
    required this.netServiceSalesPaise,
    required this.netShopEarningsPaise,
    required this.estimatedRevenuePaise,
    required this.estimatedBookingsCount,
    this.dateFilter = EarningsDateFilter.today,
    this.isMockData = true,
  });

  /// Factory constructor to compute honest earnings directly from a list of [ShopBooking]s.
  factory ShopEarningsSummary.fromBookings({
    required List<ShopBooking> bookings,
    int? feePerBookingPaise,
    int? cancellationFeePaise,
    bool reversePlatformFeeOnRefund = true,
    EarningsDateFilter dateFilter = EarningsDateFilter.today,
    DateTime? referenceDate,
    bool isMockData = true,
  }) {
    final feePaise = feePerBookingPaise ?? (AppConstants.initialPlatformFee * 100).round();
    final cancelFeePaise =
        cancellationFeePaise ?? (AppConstants.initialCancellationFee * 100).round();
    final now = referenceDate ?? DateTime.now();

    // 1. Filter bookings according to the selected date range
    final filteredBookings = bookings.where((b) {
      return matchesDateFilter(b, dateFilter, now);
    }).toList();

    int completedCount = 0;
    int completedServiceItems = 0;
    int grossServiceValue = 0;
    int grossRevenuePaise = 0;
    int totalPlatformFees = 0;
    int directCollected = 0;
    int directFeeOwed = 0;
    int glamQCollected = 0;
    int glamQFeeDeducted = 0;
    int totalRefunds = 0;
    int totalFeeReversals = 0;
    int totalDiscounts = 0;
    int totalTaxes = 0;
    int totalCancellationFees = 0;
    int cancellationFeeCount = 0;
    int estimatedRevenue = 0;
    int estimatedCount = 0;

    for (final booking in filteredBookings) {
      // RULE: Completed bookings incur platform fee and finalize revenue.
      if (booking.bookingStatus == BookingLifecycleStatus.completed) {
        completedCount++;
        completedServiceItems += booking.serviceItemCount;
        grossServiceValue += booking.originalPricePaise;
        grossRevenuePaise += booking.finalPricePaise;
        totalDiscounts += booking.discountPaise;
        totalTaxes += booking.applicableTaxPaise;

        // Use actual recorded platform fee on the booking
        int feeForThisBooking = booking.platformFeePaise;

        // Handle refund adjustments if any
        if (booking.refundPaise > 0) {
          totalRefunds += booking.refundPaise;
          if (reversePlatformFeeOnRefund && booking.finalPricePaise > 0 && feeForThisBooking > 0) {
            final reversalRatio = booking.refundPaise / booking.finalPricePaise;
            final reversedFee = (feeForThisBooking * reversalRatio).clamp(0, feeForThisBooking).round();
            totalFeeReversals += reversedFee;
            feeForThisBooking = feeForThisBooking - reversedFee;
          }
        }

        totalPlatformFees += feeForThisBooking;

        if (booking.paymentMethod == PaymentCollectionMethod.directToShop) {
          directCollected += booking.finalPricePaise;
          directFeeOwed += feeForThisBooking;
        } else {
          glamQCollected += booking.finalPricePaise;
          glamQFeeDeducted += feeForThisBooking;
        }
      } else if (booking.bookingStatus == BookingLifecycleStatus.cancelled) {
        // RULE: Cancelled bookings NEVER incur platform completion fees.
        // Assess cancellation fee only if eligible (customer cancellation after confirmation).
        if (booking.cancellationFeeEligible || booking.cancellationFeePaise > 0) {
          totalCancellationFees += booking.cancellationFeePaise;
          cancellationFeeCount++;
        }
      } else if (booking.bookingStatus == BookingLifecycleStatus.confirmed ||
          booking.bookingStatus == BookingLifecycleStatus.pending) {
        // Estimated upcoming pipeline
        estimatedCount++;
        estimatedRevenue += booking.finalPricePaise;
      }
    }

    final netServiceSales = grossServiceValue - totalDiscounts - totalRefunds;
    final netShopAmount = netServiceSales - totalPlatformFees;
    final netGlamQPayout =
        (glamQCollected - glamQFeeDeducted - totalRefunds).clamp(0, double.infinity).toInt();

    return ShopEarningsSummary(
      completedBookingsCount: completedCount,
      completedServiceItemsCount: completedServiceItems,
      grossServiceValuePaise: grossServiceValue,
      grossCompletedRevenuePaise: grossRevenuePaise,
      totalPlatformFeesPaise: totalPlatformFees,
      platformFeePerBookingPaise: feePaise,
      cancellationFeesPaise: totalCancellationFees,
      cancellationFeesCount: cancellationFeeCount,
      cancellationFeePerBookingPaise: cancelFeePaise,
      directToShopCollectedPaise: directCollected,
      platformFeeOwedByShopPaise: directFeeOwed,
      glamQCollectedPaise: glamQCollected,
      netGlamQPayoutPaise: netGlamQPayout,
      totalRefundsPaise: totalRefunds,
      totalPlatformFeeReversalsPaise: totalFeeReversals,
      totalDiscountsPaise: totalDiscounts,
      totalTaxesPaise: totalTaxes,
      netServiceSalesPaise: netServiceSales,
      netShopEarningsPaise: netShopAmount,
      estimatedRevenuePaise: estimatedRevenue,
      estimatedBookingsCount: estimatedCount,
      dateFilter: dateFilter,
      isMockData: isMockData,
    );
  }

  /// Checks whether a [ShopBooking] falls within a specified [EarningsDateFilter].
  ///
  /// Uses calendar-day boundaries (midnight-to-midnight) to avoid timezone/hour truncation issues.
  /// For completed bookings, the primary accounting timestamp is the actual service completion time.
  /// If a completed booking lacks an actual completion timestamp, it is excluded from specific calendar-day
  /// filters (Today, 7D, 30D), but remains eligible for All Time.
  static bool matchesDateFilter(
    ShopBooking booking,
    EarningsDateFilter filter, [
    DateTime? referenceDate,
  ]) {
    if (filter == EarningsDateFilter.all) return true;
    final now = (referenceDate ?? DateTime.now()).toLocal();
    final todayStart = DateTime(now.year, now.month, now.day);
    final tomorrowStart = todayStart.add(const Duration(days: 1));

    if (booking.bookingStatus == BookingLifecycleStatus.completed) {
      final completionTime = booking.serviceEndTime?.toLocal();
      if (completionTime == null) return false;

      switch (filter) {
        case EarningsDateFilter.today:
          return !completionTime.isBefore(todayStart) && completionTime.isBefore(tomorrowStart);
        case EarningsDateFilter.sevenDays:
          final sevenDaysAgoStart = todayStart.subtract(const Duration(days: 6));
          return !completionTime.isBefore(sevenDaysAgoStart) && completionTime.isBefore(tomorrowStart);
        case EarningsDateFilter.thirtyDays:
          final thirtyDaysAgoStart = todayStart.subtract(const Duration(days: 29));
          return !completionTime.isBefore(thirtyDaysAgoStart) && completionTime.isBefore(tomorrowStart);
        case EarningsDateFilter.all:
          return true;
      }
    }

    final scheduled = booking.scheduledTime.toLocal();

    switch (filter) {
      case EarningsDateFilter.today:
        return !scheduled.isBefore(todayStart) && scheduled.isBefore(tomorrowStart);
      case EarningsDateFilter.sevenDays:
        final sevenDaysAgoStart = todayStart.subtract(const Duration(days: 6));
        return !scheduled.isBefore(sevenDaysAgoStart) && scheduled.isBefore(tomorrowStart);
      case EarningsDateFilter.thirtyDays:
        final thirtyDaysAgoStart = todayStart.subtract(const Duration(days: 29));
        return !scheduled.isBefore(thirtyDaysAgoStart) && scheduled.isBefore(tomorrowStart);
      case EarningsDateFilter.all:
        return true;
    }
  }

  // Formatting helpers in Indian Rupees (₹)
  static String formatPaise(int paise) => ShopBooking.formatPaise(paise);

  // Standardized GlamQ Financial Terminology Getters
  /// Gross service value: service prices before discounts and taxes.
  String get grossServiceValueFormatted => formatPaise(grossServiceValuePaise);

  /// Discounts: discounts applied on services.
  String get discountsFormatted => formatPaise(totalDiscountsPaise);

  /// Net service sales: gross service value minus discounts and refunds.
  String get netServiceSalesFormatted => formatPaise(netServiceSalesPaise);

  /// Platform fees: applicable ₹8 completion fees, less recorded reversals.
  String get platformFeesFormatted => formatPaise(totalPlatformFeesPaise);

  /// Cancellation fees: applicable ₹2 cancellation fees, recorded separately.
  String get cancellationFeesFormatted => formatPaise(cancellationFeesPaise);

  /// Net shop earnings: net service sales minus applicable platform fees.
  String get netShopEarningsFormatted => formatPaise(netShopEarningsPaise);

  /// Total revenue collected by GlamQ platform across completion fees and cancellation fees in paise.
  int get totalPlatformRevenuePaise => totalPlatformFeesPaise + cancellationFeesPaise;

  /// Formatted total platform revenue in INR.
  String get totalPlatformRevenueFormatted => formatPaise(totalPlatformRevenuePaise);

  /// Online payout: amount payable to the shop from GlamQ-collected payments.
  String get onlinePayoutFormatted => formatPaise(netGlamQPayoutPaise);

  /// Platform fees owed: outstanding platform fees associated with direct-to-shop transactions.
  String get platformFeesOwedFormatted => formatPaise(platformFeeOwedByShopPaise);

  /// Estimated revenue: forecast from upcoming/active bookings.
  String get estimatedRevenueFormatted => formatPaise(estimatedRevenuePaise);

  /// Finalized revenue: calculated only from eligible completed transactions.
  String get finalizedRevenueFormatted => formatPaise(grossCompletedRevenuePaise);

  // Backward-compatible aliases
  String get grossCompletedRevenueFormatted => formatPaise(grossCompletedRevenuePaise);
  String get totalPlatformFeesFormatted => formatPaise(totalPlatformFeesPaise);
  String get platformFeePerBookingFormatted => formatPaise(platformFeePerBookingPaise);
  String get directToShopCollectedFormatted => formatPaise(directToShopCollectedPaise);
  String get platformFeeOwedByShopFormatted => formatPaise(platformFeeOwedByShopPaise);
  String get glamQCollectedFormatted => formatPaise(glamQCollectedPaise);
  String get netGlamQPayoutFormatted => formatPaise(netGlamQPayoutPaise);
  String get totalRefundsFormatted => formatPaise(totalRefundsPaise);
  String get totalDiscountsFormatted => formatPaise(totalDiscountsPaise);
  String get totalTaxesFormatted => formatPaise(totalTaxesPaise);
  int get netShopAmountPaise => netShopEarningsPaise;
  String get netShopAmountFormatted => formatPaise(netShopAmountPaise);
}
