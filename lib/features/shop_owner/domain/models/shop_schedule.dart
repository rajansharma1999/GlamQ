import 'package:flutter/material.dart';

/// Staff member model with shift and duty status.
@immutable
class ShopStaffMember {
  final String id;
  final String name;
  final String role;
  final bool isOnDuty;
  final TimeOfDay shiftStart;
  final TimeOfDay shiftEnd;
  final TimeOfDay? breakStart;
  final TimeOfDay? breakEnd;

  const ShopStaffMember({
    required this.id,
    required this.name,
    required this.role,
    this.isOnDuty = true,
    this.shiftStart = const TimeOfDay(hour: 9, minute: 0),
    this.shiftEnd = const TimeOfDay(hour: 20, minute: 30),
    this.breakStart = const TimeOfDay(hour: 13, minute: 30),
    this.breakEnd = const TimeOfDay(hour: 14, minute: 30),
  });

  ShopStaffMember copyWith({
    String? id,
    String? name,
    String? role,
    bool? isOnDuty,
    TimeOfDay? shiftStart,
    TimeOfDay? shiftEnd,
    TimeOfDay? breakStart,
    TimeOfDay? breakEnd,
  }) {
    return ShopStaffMember(
      id: id ?? this.id,
      name: name ?? this.name,
      role: role ?? this.role,
      isOnDuty: isOnDuty ?? this.isOnDuty,
      shiftStart: shiftStart ?? this.shiftStart,
      shiftEnd: shiftEnd ?? this.shiftEnd,
      breakStart: breakStart ?? this.breakStart,
      breakEnd: breakEnd ?? this.breakEnd,
    );
  }
}

/// A service definition with explicit duration and pricing.
@immutable
class ShopServiceConfig {
  final String id;
  final String name;
  final int durationMinutes;
  final int pricePaise;
  final String category;

  const ShopServiceConfig({
    required this.id,
    required this.name,
    required this.durationMinutes,
    required this.pricePaise,
    required this.category,
  });

  String get priceFormatted =>
      '₹${(pricePaise / 100).toStringAsFixed(pricePaise % 100 == 0 ? 0 : 2)}';
}

/// Model for a blocked time period by the shop owner (e.g. equipment maintenance or walk-in surge).
@immutable
class BlockedTimeSlot {
  final String id;
  final DateTime startTime;
  final int durationMinutes;
  final String? reason;
  final String? staffId;

  const BlockedTimeSlot({
    required this.id,
    required this.startTime,
    required this.durationMinutes,
    this.reason,
    this.staffId,
  });

  DateTime get endTime => startTime.add(Duration(minutes: durationMinutes));
}

/// Slot availability status in schedule.
enum SlotAvailabilityStatus {
  available,
  inService,
  bookedWaiting,
  bookedScheduled,
  blocked,
  staffBreak;

  String get displayName {
    switch (this) {
      case SlotAvailabilityStatus.available:
        return 'Available';
      case SlotAvailabilityStatus.inService:
        return 'In Service';
      case SlotAvailabilityStatus.bookedWaiting:
        return 'Waiting';
      case SlotAvailabilityStatus.bookedScheduled:
        return 'Scheduled';
      case SlotAvailabilityStatus.blocked:
        return 'Blocked';
      case SlotAvailabilityStatus.staffBreak:
        return 'Staff Break';
    }
  }
}

/// View model representing an explicit schedule slot with service duration.
@immutable
class ShopScheduleSlot {
  final DateTime startTime;
  final int durationMinutes;
  final String displayTime;
  final String title;
  final String subtitle;
  final SlotAvailabilityStatus status;
  final String? customerName;
  final String? stylistName;
  final String? bookingId;
  final String? token;

  const ShopScheduleSlot({
    required this.startTime,
    required this.durationMinutes,
    required this.displayTime,
    required this.title,
    required this.subtitle,
    required this.status,
    this.customerName,
    this.stylistName,
    this.bookingId,
    this.token,
  });

  DateTime get endTime => startTime.add(Duration(minutes: durationMinutes));

  bool get isBooked =>
      status == SlotAvailabilityStatus.inService ||
      status == SlotAvailabilityStatus.bookedWaiting ||
      status == SlotAvailabilityStatus.bookedScheduled;

  bool get isBlocked => status == SlotAvailabilityStatus.blocked;
  bool get isAvailable => status == SlotAvailabilityStatus.available;
}
