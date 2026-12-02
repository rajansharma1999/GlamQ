import 'package:flutter/material.dart';
import 'category_group.dart';
import 'customer_catalog.dart';

/// Representation of a single weekday's operating hours in shop-local time.
@immutable
class ShopOperatingHour {
  final int dayOfWeek; // 0 = Sunday, 1 = Monday, ..., 6 = Saturday
  final String? openingTime; // 'HH:MM:SS' or 'HH:MM'
  final String? closingTime; // 'HH:MM:SS' or 'HH:MM'
  final bool isClosed;

  const ShopOperatingHour({
    required this.dayOfWeek,
    this.openingTime,
    this.closingTime,
    required this.isClosed,
  });

  /// Human-readable day name.
  String get dayName {
    switch (dayOfWeek) {
      case 0:
        return 'Sunday';
      case 1:
        return 'Monday';
      case 2:
        return 'Tuesday';
      case 3:
        return 'Wednesday';
      case 4:
        return 'Thursday';
      case 5:
        return 'Friday';
      case 6:
        return 'Saturday';
      default:
        return 'Day $dayOfWeek';
    }
  }

  /// Short 3-letter abbreviation for weekday.
  String get dayShortName {
    switch (dayOfWeek) {
      case 0:
        return 'Sun';
      case 1:
        return 'Mon';
      case 2:
        return 'Tue';
      case 3:
        return 'Wed';
      case 4:
        return 'Thu';
      case 5:
        return 'Fri';
      case 6:
        return 'Sat';
      default:
        return '$dayOfWeek';
    }
  }

  /// Human-readable formatted hours representation.
  String get formattedHours {
    if (isClosed) return 'Closed';
    if (openingTime == null || closingTime == null) return 'Hours not set';
    return '${_formatTime12h(openingTime!)} – ${_formatTime12h(closingTime!)}';
  }

  static String _formatTime12h(String timeStr) {
    final parts = timeStr.trim().split(':');
    if (parts.isEmpty) return timeStr;
    final hour = int.tryParse(parts[0]);
    if (hour == null) return timeStr;
    final minute = parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0;
    final period = hour >= 12 ? 'PM' : 'AM';
    final displayHour = hour == 0 ? 12 : (hour > 12 ? hour - 12 : hour);
    final minuteStr = minute.toString().padLeft(2, '0');
    return '$displayHour:$minuteStr $period';
  }

  factory ShopOperatingHour.fromMap(Map<String, dynamic> map) {
    return ShopOperatingHour(
      dayOfWeek: (map['day_of_week'] as num?)?.toInt() ?? 0,
      openingTime: map['opening_time']?.toString(),
      closingTime: map['closing_time']?.toString(),
      isClosed: (map['is_closed'] as bool?) ?? false,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'day_of_week': dayOfWeek,
      'opening_time': openingTime,
      'closing_time': closingTime,
      'is_closed': isClosed,
    };
  }
}

/// Authoritative live storefront details for a specific shop.
///
/// Fetched individually by [customerShopStorefrontProvider] to keep the general
/// Home/Explore catalog query lightweight and fast.
@immutable
class ShopStorefrontDetails {
  final String id;
  final String name;
  final String address;
  final String rating;
  final bool hasRealRating;
  final String? description;
  final List<String> amenities;
  final List<String> categories;
  final String? serves;
  final bool operatingHoursConfirmed;
  final List<ShopOperatingHour> weeklySchedule;
  final List<ExploreServiceItem> activeServices;
  final String? timezone;
  final bool timezoneConfirmed;

  const ShopStorefrontDetails({
    required this.id,
    required this.name,
    required this.address,
    required this.rating,
    required this.hasRealRating,
    this.description,
    this.amenities = const [],
    this.categories = const [],
    this.serves,
    required this.operatingHoursConfirmed,
    this.weeklySchedule = const [],
    this.activeServices = const [],
    this.timezone,
    this.timezoneConfirmed = false,
  });

  /// Computes whether online bookings are currently available.
  /// Requires confirmed operating hours, confirmed valid timezone, and at least
  /// one genuine active service.
  bool get canAcceptBookings =>
      operatingHoursConfirmed &&
      timezoneConfirmed &&
      timezone != null &&
      timezone!.trim().isNotEmpty &&
      activeServices.any((s) => s.name.trim().isNotEmpty && s.effectiveId.trim().isNotEmpty);

  /// Authoritative weekly operating schedule for the default mock fixture Urban Gents Barber.
  /// Standardized hours: 09:00 AM – 08:30 PM (09:00 – 20:30) Monday through Sunday.
  static List<ShopOperatingHour> get urbanGentsBarberSchedule => List.unmodifiable(
        List.generate(
          7,
          (day) => ShopOperatingHour(
            dayOfWeek: day,
            openingTime: '09:00',
            closingTime: '20:30',
            isClosed: false,
          ),
        ),
      );

  /// Helper factory creating [ShopStorefrontDetails] from an [ExploreShopItem]
  /// for offline mock fixtures, tests, or fallback states.
  factory ShopStorefrontDetails.fromExploreShopItem(
    ExploreShopItem shop,
    List<ExploreServiceItem> services, {
    bool? isMockData,
  }) {
    final effectiveId = shop.effectiveId;
    final isUrbanGents = effectiveId == 'shop-1' ||
        effectiveId == 'urban_gents_barber' ||
        effectiveId == 'shop-urban' ||
        shop.id == 'shop-1' ||
        shop.id == 'urban_gents_barber' ||
        shop.name.toLowerCase().contains('urban gents');

    final List<ShopOperatingHour> schedule = isUrbanGents
        ? urbanGentsBarberSchedule
        : const [];
    final bool isHoursConfirmed = isUrbanGents;
    final String? tz = isUrbanGents ? 'Asia/Kolkata' : null;
    final bool isTzConfirmed = isUrbanGents;

    return ShopStorefrontDetails(
      id: shop.effectiveId,
      name: shop.name,
      address: shop.address,
      rating: shop.hasRealRating ? shop.rating : '',
      hasRealRating: shop.hasRealRating,
      description: shop.description,
      amenities: shop.amenities ?? const [],
      categories: shop.categories,
      serves: null,
      operatingHoursConfirmed: isHoursConfirmed,
      weeklySchedule: schedule,
      activeServices: services,
      timezone: tz,
      timezoneConfirmed: isTzConfirmed,
    );
  }

  /// Creates a [ShopStorefrontDetails] from live Supabase composite query rows.
  factory ShopStorefrontDetails.fromSupabase({
    required Map<String, dynamic> shopRow,
    required List<Map<String, dynamic>> serviceRows,
    required List<Map<String, dynamic>> operatingHoursRows,
  }) {
    final id = shopRow['id']?.toString() ?? '';
    final name = shopRow['name']?.toString() ?? 'Shop';
    final address = shopRow['address']?.toString() ?? '';

    // Unverified static ratings must not reach customer presentation until
    // genuine review aggregation infrastructure exists in the database.
    const bool hasRealRating = false;
    const String rating = '';
    const String? serves = null;
    final description = shopRow['description']?.toString();

    // Map amenities safely
    final rawAmenities = shopRow['amenities'];
    final List<String> amenities = rawAmenities is List
        ? rawAmenities.map((e) => e.toString().trim()).where((e) => e.isNotEmpty).toList()
        : const [];

    final bool operatingHoursConfirmed = (shopRow['operating_hours_confirmed'] as bool?) ?? false;
    final String? timezone = shopRow['timezone']?.toString();
    final bool timezoneConfirmed = (shopRow['timezone_confirmed'] as bool?) ?? false;

    // Map services
    final activeServices = serviceRows.map((row) {
      return ExploreServiceItem.fromSupabase(row, shopName: name);
    }).toList();

    // Map categories from active services
    final categories = activeServices
        .map((s) => s.category)
        .where((c) => c.isNotEmpty)
        .toSet()
        .toList();

    // Map weekly schedule
    final weeklySchedule = operatingHoursRows.map((row) {
      return ShopOperatingHour.fromMap(row);
    }).toList()
      ..sort((a, b) => a.dayOfWeek.compareTo(b.dayOfWeek));

    return ShopStorefrontDetails(
      id: id,
      name: name,
      address: address,
      rating: rating,
      hasRealRating: hasRealRating,
      description: description,
      amenities: amenities,
      categories: categories,
      serves: serves,
      operatingHoursConfirmed: operatingHoursConfirmed,
      weeklySchedule: weeklySchedule,
      activeServices: activeServices,
      timezone: timezone,
      timezoneConfirmed: timezoneConfirmed,
    );
  }
}

