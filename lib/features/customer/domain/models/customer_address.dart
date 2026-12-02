import 'package:flutter/material.dart';

/// Semantic label types for saved customer addresses.
enum AddressLabelType {
  home('Home', Icons.home_outlined),
  work('Work', Icons.work_outline),
  other('Other', Icons.location_on_outlined);

  final String label;
  final IconData icon;
  const AddressLabelType(this.label, this.icon);
}

/// Represents a customer saved location or delivery address.
///
/// Note: Persistent Supabase storage schema for customer addresses is documented
/// and pending database rollout. This model serves active UI workflows with
/// explicit local session persistence.
@immutable
class CustomerAddress {
  final String id;
  final String label;
  final AddressLabelType type;
  final String recipientName;
  final String recipientPhone;
  final String addressLine1;
  final String? addressLine2;
  final String city;
  final String state;
  final String postalCode;
  final String? landmark;
  final String? deliveryInstructions;
  final bool isDefault;
  final DateTime createdAt;

  const CustomerAddress({
    required this.id,
    required this.label,
    required this.type,
    required this.recipientName,
    required this.recipientPhone,
    required this.addressLine1,
    this.addressLine2,
    required this.city,
    required this.state,
    required this.postalCode,
    this.landmark,
    this.deliveryInstructions,
    this.isDefault = false,
    required this.createdAt,
  });

  /// Formatted single-line summary of the address.
  String get formattedAddress {
    final parts = [
      addressLine1,
      if (addressLine2 != null && addressLine2!.isNotEmpty) addressLine2,
      if (landmark != null && landmark!.isNotEmpty) 'Near $landmark',
      '$city, $state $postalCode',
    ];
    return parts.join(', ');
  }

  CustomerAddress copyWith({
    String? id,
    String? label,
    AddressLabelType? type,
    String? recipientName,
    String? recipientPhone,
    String? addressLine1,
    String? addressLine2,
    String? city,
    String? state,
    String? postalCode,
    String? landmark,
    String? deliveryInstructions,
    bool? isDefault,
    DateTime? createdAt,
  }) {
    return CustomerAddress(
      id: id ?? this.id,
      label: label ?? this.label,
      type: type ?? this.type,
      recipientName: recipientName ?? this.recipientName,
      recipientPhone: recipientPhone ?? this.recipientPhone,
      addressLine1: addressLine1 ?? this.addressLine1,
      addressLine2: addressLine2 ?? this.addressLine2,
      city: city ?? this.city,
      state: state ?? this.state,
      postalCode: postalCode ?? this.postalCode,
      landmark: landmark ?? this.landmark,
      deliveryInstructions: deliveryInstructions ?? this.deliveryInstructions,
      isDefault: isDefault ?? this.isDefault,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  factory CustomerAddress.fromMap(Map<String, dynamic> map) {
    final typeStr = map['address_type']?.toString().toLowerCase() ?? 'home';
    final addressType = switch (typeStr) {
      'work' => AddressLabelType.work,
      'other' => AddressLabelType.other,
      _ => AddressLabelType.home,
    };

    DateTime parsedDate;
    if (map['created_at'] != null) {
      parsedDate = DateTime.tryParse(map['created_at'].toString()) ?? DateTime.now();
    } else {
      parsedDate = DateTime.now();
    }

    return CustomerAddress(
      id: map['id']?.toString() ?? '',
      label: map['label']?.toString() ?? 'Home',
      type: addressType,
      recipientName: map['recipient_name']?.toString() ?? '',
      recipientPhone: map['recipient_phone']?.toString() ?? '',
      addressLine1: map['address_line1']?.toString() ?? '',
      addressLine2: map['address_line2']?.toString(),
      city: map['city']?.toString() ?? '',
      state: map['state']?.toString() ?? '',
      postalCode: map['postal_code']?.toString() ?? '',
      landmark: map['landmark']?.toString(),
      deliveryInstructions: map['delivery_instructions']?.toString(),
      isDefault: map['is_default'] == true,
      createdAt: parsedDate,
    );
  }

  Map<String, dynamic> toMap({String? customerId}) {
    return {
      if (id.isNotEmpty && !id.startsWith('addr-mock-') && !id.startsWith('addr-temp-')) 'id': id,
      if (customerId != null && customerId.isNotEmpty) 'customer_id': customerId,
      'label': label,
      'address_type': type.name,
      'recipient_name': recipientName,
      'recipient_phone': recipientPhone,
      'address_line1': addressLine1,
      if (addressLine2 != null && addressLine2!.isNotEmpty) 'address_line2': addressLine2,
      'city': city,
      'state': state,
      'postal_code': postalCode,
      if (landmark != null && landmark!.isNotEmpty) 'landmark': landmark,
      if (deliveryInstructions != null && deliveryInstructions!.isNotEmpty)
        'delivery_instructions': deliveryInstructions,
      'is_default': isDefault,
    };
  }
}
