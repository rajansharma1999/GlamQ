import 'package:flutter/foundation.dart';

/// Explicit lifecycle status of a shop onboarding application.
enum ShopApplicationStatus {
  draft,
  submitted,
  underReview,
  approved,
  rejected;

  String get label => switch (this) {
        ShopApplicationStatus.draft => 'Draft',
        ShopApplicationStatus.submitted => 'Submitted',
        ShopApplicationStatus.underReview => 'Under Review',
        ShopApplicationStatus.approved => 'Approved',
        ShopApplicationStatus.rejected => 'Rejected',
      };

  static ShopApplicationStatus fromString(String? val) {
    return switch (val?.toLowerCase().trim()) {
      'draft' => ShopApplicationStatus.draft,
      'under_review' || 'underreview' => ShopApplicationStatus.underReview,
      'approved' => ShopApplicationStatus.approved,
      'rejected' => ShopApplicationStatus.rejected,
      _ => ShopApplicationStatus.submitted,
    };
  }

  String toDbString() => switch (this) {
        ShopApplicationStatus.draft => 'draft',
        ShopApplicationStatus.submitted => 'submitted',
        ShopApplicationStatus.underReview => 'under_review',
        ShopApplicationStatus.approved => 'approved',
        ShopApplicationStatus.rejected => 'rejected',
      };
}

/// Initial service offering declared in a shop application.
@immutable
class ShopApplicationService {
  final String name;
  final String category;
  final int pricePaise;
  final int durationMinutes;
  final String? description;

  const ShopApplicationService({
    required this.name,
    required this.category,
    required this.pricePaise,
    required this.durationMinutes,
    this.description,
  });

  double get priceRupees => pricePaise / 100.0;

  Map<String, dynamic> toMap() => {
        'name': name,
        'category': category,
        'price_paise': pricePaise,
        'duration_minutes': durationMinutes,
        if (description != null) 'description': description,
      };

  factory ShopApplicationService.fromMap(Map<String, dynamic> map) {
    return ShopApplicationService(
      name: map['name']?.toString() ?? '',
      category: map['category']?.toString() ?? '',
      pricePaise: (map['price_paise'] as num?)?.toInt() ?? 0,
      durationMinutes: (map['duration_minutes'] as num?)?.toInt() ?? 30,
      description: map['description']?.toString(),
    );
  }
}

/// Domain model representing a partner's shop registration and onboarding application.
@immutable
class ShopApplication {
  final String id;
  final String ownerId;
  final String applicantName;
  final String applicantEmail;
  final String applicantPhone;
  final String shopName;
  final String category;
  final String businessAddress;
  final String openingHours;
  final List<ShopApplicationService> services;
  final Map<String, dynamic> verificationDetails;
  final ShopApplicationStatus status;
  final String? rejectionReason;
  final String? reviewedBy;
  final DateTime? reviewedAt;
  final String? approvedShopId;
  final DateTime createdAt;
  final DateTime updatedAt;

  const ShopApplication({
    required this.id,
    required this.ownerId,
    required this.applicantName,
    required this.applicantEmail,
    required this.applicantPhone,
    required this.shopName,
    required this.category,
    required this.businessAddress,
    required this.openingHours,
    this.services = const [],
    this.verificationDetails = const {},
    this.status = ShopApplicationStatus.submitted,
    this.rejectionReason,
    this.reviewedBy,
    this.reviewedAt,
    this.approvedShopId,
    required this.createdAt,
    required this.updatedAt,
  });

  bool get isPending =>
      status == ShopApplicationStatus.submitted ||
      status == ShopApplicationStatus.underReview;

  bool get isApproved => status == ShopApplicationStatus.approved;
  bool get isRejected => status == ShopApplicationStatus.rejected;
  bool get isDraft => status == ShopApplicationStatus.draft;

  Map<String, dynamic> toMap() => {
        'id': id,
        'owner_id': ownerId,
        'applicant_name': applicantName,
        'applicant_email': applicantEmail,
        'applicant_phone': applicantPhone,
        'shop_name': shopName,
        'category': category,
        'business_address': businessAddress,
        'opening_hours': openingHours,
        'services': services.map((s) => s.toMap()).toList(),
        'verification_details': verificationDetails,
        'status': status.toDbString(),
        'rejection_reason': rejectionReason,
        'reviewed_by': reviewedBy,
        'reviewed_at': reviewedAt?.toIso8601String(),
        'approved_shop_id': approvedShopId,
        'created_at': createdAt.toIso8601String(),
        'updated_at': updatedAt.toIso8601String(),
      };

  factory ShopApplication.fromMap(Map<String, dynamic> map) {
    final rawServices = map['services'];
    final List<ShopApplicationService> parsedServices = [];
    if (rawServices is List) {
      for (final item in rawServices) {
        if (item is Map<String, dynamic>) {
          parsedServices.add(ShopApplicationService.fromMap(item));
        } else if (item is Map) {
          parsedServices.add(
            ShopApplicationService.fromMap(Map<String, dynamic>.from(item)),
          );
        }
      }
    }

    final rawVerification = map['verification_details'];
    final Map<String, dynamic> parsedVerification = rawVerification is Map
        ? Map<String, dynamic>.from(rawVerification)
        : {};

    return ShopApplication(
      id: map['id']?.toString() ?? '',
      ownerId: map['owner_id']?.toString() ?? '',
      applicantName: map['applicant_name']?.toString() ?? '',
      applicantEmail: map['applicant_email']?.toString() ?? '',
      applicantPhone: map['applicant_phone']?.toString() ?? '',
      shopName: map['shop_name']?.toString() ?? '',
      category: map['category']?.toString() ?? '',
      businessAddress: map['business_address']?.toString() ?? '',
      openingHours: map['opening_hours']?.toString() ?? '',
      services: parsedServices,
      verificationDetails: parsedVerification,
      status: ShopApplicationStatus.fromString(map['status']?.toString()),
      rejectionReason: map['rejection_reason']?.toString(),
      reviewedBy: map['reviewed_by']?.toString(),
      reviewedAt: map['reviewed_at'] != null
          ? DateTime.tryParse(map['reviewed_at'].toString())
          : null,
      approvedShopId: map['approved_shop_id']?.toString(),
      createdAt: map['created_at'] != null
          ? DateTime.tryParse(map['created_at'].toString()) ?? DateTime.now()
          : DateTime.now(),
      updatedAt: map['updated_at'] != null
          ? DateTime.tryParse(map['updated_at'].toString()) ?? DateTime.now()
          : DateTime.now(),
    );
  }

  ShopApplication copyWith({
    String? id,
    String? ownerId,
    String? applicantName,
    String? applicantEmail,
    String? applicantPhone,
    String? shopName,
    String? category,
    String? businessAddress,
    String? openingHours,
    List<ShopApplicationService>? services,
    Map<String, dynamic>? verificationDetails,
    ShopApplicationStatus? status,
    String? rejectionReason,
    String? reviewedBy,
    DateTime? reviewedAt,
    String? approvedShopId,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return ShopApplication(
      id: id ?? this.id,
      ownerId: ownerId ?? this.ownerId,
      applicantName: applicantName ?? this.applicantName,
      applicantEmail: applicantEmail ?? this.applicantEmail,
      applicantPhone: applicantPhone ?? this.applicantPhone,
      shopName: shopName ?? this.shopName,
      category: category ?? this.category,
      businessAddress: businessAddress ?? this.businessAddress,
      openingHours: openingHours ?? this.openingHours,
      services: services ?? this.services,
      verificationDetails: verificationDetails ?? this.verificationDetails,
      status: status ?? this.status,
      rejectionReason: rejectionReason ?? this.rejectionReason,
      reviewedBy: reviewedBy ?? this.reviewedBy,
      reviewedAt: reviewedAt ?? this.reviewedAt,
      approvedShopId: approvedShopId ?? this.approvedShopId,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
