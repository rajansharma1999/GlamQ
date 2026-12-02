import 'package:flutter/material.dart';
import '../../../../core/utils/catalog_identifiers.dart';
import 'category_group.dart';

/// Supported Service Modes and Customer-Friendly CTAs for GlamQ.
enum ServiceMode {
  service('Book Service', Icons.calendar_today_outlined),
  queue('Join Queue', Icons.queue_outlined),
  checkAvailability('Request Inspection', Icons.search_outlined),
  consultation('Book Consultation', Icons.handshake_outlined),
  dropOff('Drop-Off', Icons.local_laundry_service_outlined),
  order('Order Ahead', Icons.shopping_bag_outlined),
  appointment('Book Appointment', Icons.calendar_month_outlined);

  final String actionLabel;
  final IconData actionIcon;
  const ServiceMode(this.actionLabel, this.actionIcon);
}

/// Service Item representation for flexible exploration and progressive discovery.
@immutable
class ExploreServiceItem {
  final String id;
  final String shopId;
  final String name;
  final String shopName;
  final String category;
  final String group;
  final String duration;
  final String price;
  final int pricePaise;
  final int durationMinutes;
  final String queueState;
  final ServiceMode serviceMode;
  final IconData icon;
  final String? description;

  const ExploreServiceItem({
    String? id,
    String? shopId,
    required this.name,
    required this.shopName,
    required this.category,
    required this.group,
    required this.duration,
    required this.price,
    this.pricePaise = 0,
    this.durationMinutes = 0,
    required this.queueState,
    required this.serviceMode,
    required this.icon,
    this.description,
  })  : id = id ?? '',
        shopId = shopId ?? '';

  /// Computes the effective service ID, defaulting to canonical ID for mock items if missing.
  String get effectiveId =>
      id.isNotEmpty ? id : CatalogIdentifiers.canonicalServiceId(shopName, name);

  /// Computes the effective shop ID, defaulting to canonical ID for mock items if missing.
  String get effectiveShopId =>
      shopId.isNotEmpty ? shopId : CatalogIdentifiers.canonicalShopId(shopName);

  /// Creates an [ExploreServiceItem] from a live Supabase database row.
  factory ExploreServiceItem.fromSupabase(
    Map<String, dynamic> row, {
    String shopName = '',
  }) {
    final id = row['id']?.toString() ?? '';
    final sId = row['shop_id']?.toString() ?? '';
    final name = row['name']?.toString() ?? 'Service';
    final category = row['category']?.toString() ?? 'General';
    final pricePaise = (row['price_paise'] as num?)?.toInt() ?? 0;
    final durationMinutes = (row['duration_minutes'] as num?)?.toInt() ?? 30;
    final description = row['description']?.toString();

    final parentGroup = CategoryGroupData.findGroupByChildCategory(category)?.title ?? 'Hair & Skin';
    final serviceMode = _resolveServiceMode(category);
    final icon = _resolveServiceIcon(category, name);

    final rupees = (pricePaise / 100).round();
    final priceStr = pricePaise > 0 ? '₹$rupees' : '₹350';
    final durationStr = '$durationMinutes mins';

    return ExploreServiceItem(
      id: id,
      shopId: sId,
      name: name,
      shopName: shopName,
      category: category,
      group: parentGroup,
      duration: durationStr,
      price: priceStr,
      pricePaise: pricePaise,
      durationMinutes: durationMinutes,
      queueState: 'Available',
      serviceMode: serviceMode,
      icon: icon,
      description: description,
    );
  }

  static ServiceMode _resolveServiceMode(String category) {
    final cat = category.toLowerCase();
    if (cat.contains('wash')) return ServiceMode.queue;
    if (cat.contains('spa')) return ServiceMode.appointment;
    if (cat.contains('repair')) return ServiceMode.checkAvailability;
    if (cat.contains('modif')) return ServiceMode.consultation;
    if (cat.contains('dry clean')) return ServiceMode.dropOff;
    return ServiceMode.service;
  }

  static IconData _resolveServiceIcon(String category, String serviceName) {
    final cat = category.toLowerCase();
    final name = serviceName.toLowerCase();
    if (cat.contains('massage') || cat == 'spa' || name.contains('massage')) {
      return Icons.spa_outlined;
    }
    if (name.contains('wash') || cat.contains('washing')) {
      return Icons.water_drop_outlined;
    }
    if (name.contains('cut') || name.contains('hair') || cat.contains('barber')) {
      return Icons.content_cut_outlined;
    }
    if (name.contains('beard') || name.contains('shav')) {
      return Icons.clean_hands_outlined;
    }
    if (name.contains('facial') || cat.contains('parlour') || cat.contains('salon')) {
      return Icons.face_outlined;
    }
    if (cat.contains('boutique') || cat.contains('clothing')) {
      return Icons.checkroom_outlined;
    }
    if (cat.contains('dry clean')) {
      return Icons.local_laundry_service_outlined;
    }
    if (cat.contains('auto') || cat.contains('car') || cat.contains('bike')) {
      return Icons.build_outlined;
    }
    return Icons.storefront_outlined;
  }
}

/// Shop Item representation for discovery and filtering.
@immutable
class ExploreShopItem {
  final String id;
  final String name;
  final String address;
  final String rating;
  final String group;
  final List<String> categories;
  final String availability;
  final String queueInfo;
  final List<String> servicesOffered;
  final String? startingPrice;
  final String? duration;
  final String? serves;
  final bool hasTherapistPreference;
  final bool hasRealRating;
  final String? description;
  final List<String>? photos;
  final List<String>? amenities;
  final String? operatingHours;

  const ExploreShopItem({
    String? id,
    required this.name,
    required this.address,
    required this.rating,
    required this.group,
    required this.categories,
    required this.availability,
    required this.queueInfo,
    this.servicesOffered = const [],
    this.startingPrice,
    this.duration,
    this.serves,
    this.hasTherapistPreference = false,
    this.hasRealRating = false,
    this.description,
    this.photos,
    this.amenities,
    this.operatingHours,
  }) : id = id ?? '';

  /// Computes the effective shop ID, defaulting to canonical ID for mock items if missing.
  String get effectiveId =>
      id.isNotEmpty ? id : CatalogIdentifiers.canonicalShopId(name);

  /// Creates an [ExploreShopItem] from a live Supabase database row and its related services.
  factory ExploreShopItem.fromSupabase(
    Map<String, dynamic> row,
    List<ExploreServiceItem> shopServices,
  ) {
    final id = row['id']?.toString() ?? '';
    final name = row['name']?.toString() ?? 'Shop';
    final address = row['address']?.toString() ?? '';

    // Unverified static ratings must not reach customer presentation until
    // genuine review aggregation infrastructure exists in the database.
    const bool hasRealRating = false;
    const String rating = '';
    const String? serves = null;
    final description = row['description']?.toString();

    final categories = shopServices
        .map((s) => s.category)
        .where((c) => c.isNotEmpty)
        .toSet()
        .toList();

    String group = 'General';
    if (shopServices.isNotEmpty) {
      group = shopServices.first.group;
    } else if (categories.isNotEmpty) {
      group = CategoryGroupData.findGroupByChildCategory(categories.first)?.title ?? 'General';
    }

    final servicesOffered = shopServices.map((s) => s.name).toList();

    int minPaise = 0;
    int minDuration = 0;
    int maxDuration = 0;
    if (shopServices.isNotEmpty) {
      final validPrices = shopServices.map((s) => s.pricePaise).where((p) => p > 0).toList();
      if (validPrices.isNotEmpty) {
        validPrices.sort();
        minPaise = validPrices.first;
      }
      final validDurations = shopServices.map((s) => s.durationMinutes).where((d) => d > 0).toList();
      if (validDurations.isNotEmpty) {
        validDurations.sort();
        minDuration = validDurations.first;
        maxDuration = validDurations.last;
      }
    }

    final startingPrice = minPaise > 0 ? '₹${(minPaise / 100).round()}' : null;
    final duration = minDuration > 0
        ? (minDuration == maxDuration ? '$minDuration mins' : '$minDuration–$maxDuration mins')
        : null;

    final isSpa = group == 'SPA' || categories.any((c) => c.toLowerCase() == 'spa');

    return ExploreShopItem(
      id: id,
      name: name,
      address: address,
      rating: rating,
      group: group,
      categories: categories.isNotEmpty ? categories : const ['Service Partner'],
      availability: 'Open • Accepting Bookings',
      queueInfo: 'Appointments Available',
      servicesOffered: servicesOffered,
      startingPrice: startingPrice,
      duration: duration,
      serves: serves,
      hasTherapistPreference: isSpa,
      hasRealRating: hasRealRating,
      description: description,
    );
  }
}

/// Composite catalog snapshot holding shops and services.
@immutable
class CustomerCatalog {
  final List<ExploreShopItem> shops;
  final List<ExploreServiceItem> services;
  final bool isMockData;

  const CustomerCatalog({
    required this.shops,
    required this.services,
    this.isMockData = false,
  });

  bool get isEmpty => shops.isEmpty && services.isEmpty;
  bool get isNotEmpty => !isEmpty;
}
