import 'package:flutter/foundation.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../shop_owner/domain/models/shop_booking.dart';

/// Single selected service item in the customer's cart.
@immutable
class CustomerCartItem {
  final String serviceId;
  final String serviceName;
  final int pricePaise;
  final int durationMinutes;
  final String category;
  final String? description;

  const CustomerCartItem({
    required this.serviceId,
    required this.serviceName,
    required this.pricePaise,
    required this.durationMinutes,
    required this.category,
    this.description,
  });

  String get priceFormatted => ShopBooking.formatPaise(pricePaise);

  BookingServiceItem toBookingServiceItem({String? stylist}) {
    return BookingServiceItem(
      serviceId: serviceId,
      serviceName: serviceName,
      pricePaise: pricePaise,
      durationMinutes: durationMinutes,
      category: category,
      stylistName: stylist,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CustomerCartItem &&
          runtimeType == other.runtimeType &&
          serviceId == other.serviceId;

  @override
  int get hashCode => serviceId.hashCode;
}

/// Logical Customer Cart representing multiple services from one shop.
///
/// Rules:
/// - One cart belongs to exactly one shop. Services across different shops cannot be mixed.
/// - Calculates running subtotal and combined duration dynamically from item records.
/// - Clearly discloses the ₹2 cancellation-fee policy before confirmation.
@immutable
class CustomerCart {
  final String? shopId;
  final String? shopName;
  final String? shopAddress;
  final List<CustomerCartItem> items;
  final PaymentCollectionMethod paymentMethod;
  final String? selectedStylist;
  final DateTime? scheduledTime;
  final int discountPaise;
  final DiscountFundingSource discountSource;
  final int applicableTaxPaise;
  final String? checkoutToken;

  const CustomerCart({
    this.shopId,
    this.shopName,
    this.shopAddress,
    this.items = const [],
    this.paymentMethod = PaymentCollectionMethod.directToShop,
    this.selectedStylist,
    this.scheduledTime,
    this.discountPaise = 0,
    this.discountSource = DiscountFundingSource.none,
    this.applicableTaxPaise = 0,
    this.checkoutToken,
  });

  bool get isEmpty => items.isEmpty;
  bool get isNotEmpty => items.isNotEmpty;
  int get itemCount => items.length;

  /// Combined estimated duration in minutes across all selected services.
  int get combinedDurationMinutes =>
      items.fold<int>(0, (sum, item) => sum + item.durationMinutes);

  /// Human-readable combined duration (e.g., "45 mins" or "1 hr 15 mins").
  String get combinedDurationFormatted {
    final total = combinedDurationMinutes;
    if (total <= 0) return '0 mins';
    final hours = total ~/ 60;
    final mins = total % 60;
    if (hours > 0 && mins > 0) {
      return '$hours hr $mins mins';
    } else if (hours > 0) {
      return '$hours hr';
    }
    return '$mins mins';
  }

  /// Gross service value (sum of service prices before discounts and taxes).
  int get grossServiceValuePaise =>
      items.fold<int>(0, (sum, item) => sum + item.pricePaise);

  /// Final payable amount by the customer.
  int get totalPayablePaise {
    final net = grossServiceValuePaise - discountPaise + applicableTaxPaise;
    return net < 0 ? 0 : net;
  }

  String get grossServiceValueFormatted =>
      ShopBooking.formatPaise(grossServiceValuePaise);

  String get discountFormatted => ShopBooking.formatPaise(discountPaise);

  String get applicableTaxFormatted => ShopBooking.formatPaise(applicableTaxPaise);

  String get totalPayableFormatted => ShopBooking.formatPaise(totalPayablePaise);

  /// Mandatory disclosed cancellation policy for GlamQ.
  static String get cancellationPolicyDisclosure =>
      'Cancellation Policy: Free cancellation before the shop confirms your slot. '
      'A ₹${AppConstants.initialCancellationFee.toInt()} cancellation fee applies if cancelled after confirmation.';

  bool containsService(String serviceId) =>
      items.any((item) => item.serviceId == serviceId);

  CustomerCart copyWith({
    String? shopId,
    String? shopName,
    String? shopAddress,
    List<CustomerCartItem>? items,
    PaymentCollectionMethod? paymentMethod,
    String? selectedStylist,
    DateTime? scheduledTime,
    int? discountPaise,
    DiscountFundingSource? discountSource,
    int? applicableTaxPaise,
    String? checkoutToken,
    bool resetCheckoutToken = false,
  }) {
    return CustomerCart(
      shopId: shopId ?? this.shopId,
      shopName: shopName ?? this.shopName,
      shopAddress: shopAddress ?? this.shopAddress,
      items: items ?? this.items,
      paymentMethod: paymentMethod ?? this.paymentMethod,
      selectedStylist: selectedStylist ?? this.selectedStylist,
      scheduledTime: scheduledTime ?? this.scheduledTime,
      discountPaise: discountPaise ?? this.discountPaise,
      discountSource: discountSource ?? this.discountSource,
      applicableTaxPaise: applicableTaxPaise ?? this.applicableTaxPaise,
      checkoutToken: resetCheckoutToken ? null : (checkoutToken ?? this.checkoutToken),
    );
  }
}
