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

/// Model for date-specific schedule overrides (full-day closures or special operating hours).
@immutable
class ShopScheduleOverride {
  final DateTime overrideDate;
  final bool isClosed;
  final String? openingTime;
  final String? closingTime;
  final String? reason;

  const ShopScheduleOverride({
    required this.overrideDate,
    required this.isClosed,
    this.openingTime,
    this.closingTime,
    this.reason,
  });

  /// Format date strictly as YYYY-MM-DD without any timezone offset shift.
  String get formattedDateStr =>
      '${overrideDate.year.toString().padLeft(4, '0')}-${overrideDate.month.toString().padLeft(2, '0')}-${overrideDate.day.toString().padLeft(2, '0')}';

  static const List<String> months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
  ];

  /// Human-friendly display date (e.g. "15 Nov 2026").
  String get displayDate =>
      '${overrideDate.day} ${months[overrideDate.month - 1]} ${overrideDate.year}';

  /// Human-friendly display of opening hours.
  String get displayHours {
    if (isClosed) return 'Closed All Day';
    if (openingTime != null && closingTime != null) {
      return '$openingTime – $closingTime';
    }
    return 'Special Hours';
  }

  /// Parses date-only string (YYYY-MM-DD) avoiding local or UTC calendar day shifts.
  static DateTime parseDateOnly(dynamic dateVal) {
    if (dateVal is DateTime) {
      return DateTime(dateVal.year, dateVal.month, dateVal.day);
    }
    final s = dateVal.toString().trim();
    final parts = s.split('-');
    if (parts.length >= 3) {
      final y = int.tryParse(parts[0]) ?? 2026;
      final m = int.tryParse(parts[1]) ?? 1;
      final d = int.tryParse(parts[2].split('T')[0].split(' ')[0]) ?? 1;
      return DateTime(y, m, d);
    }
    final parsed = DateTime.parse(s);
    return DateTime(parsed.year, parsed.month, parsed.day);
  }

  /// Parses HH:mm string to minutes from midnight.
  static int parseTimeToMinutes(String val) {
    final parts = val.trim().split(':');
    final h = int.tryParse(parts[0]) ?? 0;
    final m = parts.length > 1 ? (int.tryParse(parts[1]) ?? 0) : 0;
    return h * 60 + m;
  }

  /// Validates whether an appointment with [durationMinutes] starting at [scheduledTime]
  /// fits cleanly within this override's permitted operating hours window.
  ///
  /// Returns null if valid, or a descriptive user-facing error message if invalid.
  String? validateAppointmentWindow({
    required DateTime scheduledTime,
    required int durationMinutes,
  }) {
    if (isClosed) {
      final reasonStr = (reason != null && reason!.trim().isNotEmpty) ? ' ($reason)' : '';
      return 'The salon is closed on this date$reasonStr. Please choose another date.';
    }

    if (openingTime == null || closingTime == null) return null;

    final openMinutes = parseTimeToMinutes(openingTime!);
    final closeMinutes = parseTimeToMinutes(closingTime!);
    final startMinutes = scheduledTime.hour * 60 + scheduledTime.minute;
    final endMinutes = startMinutes + durationMinutes;

    if (startMinutes < openMinutes) {
      return 'The salon opens at $openingTime on this date. Please choose a time within operating hours.';
    }

    if (endMinutes > closeMinutes) {
      return 'Appointment duration (${durationMinutes}m) extends past salon closing time ($closingTime). Please choose an earlier time.';
    }

    return null;
  }

  /// Validates appointment time against applicable override or standard operating hours.
  static String? validateBookingTime({
    required DateTime scheduledTime,
    required int durationMinutes,
    ShopScheduleOverride? override,
    String? standardOpeningTime,
    String? standardClosingTime,
    bool isStandardDayClosed = false,
  }) {
    if (override != null) {
      return override.validateAppointmentWindow(
        scheduledTime: scheduledTime,
        durationMinutes: durationMinutes,
      );
    }

    if (isStandardDayClosed) {
      return 'The salon is closed on this day. Please choose another date.';
    }

    if (standardOpeningTime == null || standardClosingTime == null) {
      return null;
    }

    final openMinutes = parseTimeToMinutes(standardOpeningTime);
    final closeMinutes = parseTimeToMinutes(standardClosingTime);
    final startMinutes = scheduledTime.hour * 60 + scheduledTime.minute;
    final endMinutes = startMinutes + durationMinutes;

    if (startMinutes < openMinutes) {
      return 'The salon opens at $standardOpeningTime on this date. Please choose a time within operating hours.';
    }

    if (endMinutes > closeMinutes) {
      return 'Appointment duration (${durationMinutes}m) extends past salon closing time ($standardClosingTime). Please choose an earlier time.';
    }

    return null;
  }

  /// Normalizes TIME strings to HH:mm.
  static String? normalizeTime(dynamic val) {
    if (val == null) return null;
    final s = val.toString().trim();
    if (s.isEmpty) return null;
    final parts = s.split(':');
    if (parts.length >= 2) {
      return '${parts[0].padLeft(2, '0')}:${parts[1].padLeft(2, '0')}';
    }
    return s;
  }

  factory ShopScheduleOverride.fromMap(Map<String, dynamic> map) {
    return ShopScheduleOverride(
      overrideDate: parseDateOnly(map['override_date']),
      isClosed: (map['is_closed'] as bool?) ?? true,
      openingTime: normalizeTime(map['opening_time']),
      closingTime: normalizeTime(map['closing_time']),
      reason: map['reason'] as String?,
    );
  }

  Map<String, dynamic> toMap() => {
    'override_date': formattedDateStr,
    'is_closed': isClosed,
    'opening_time': openingTime,
    'closing_time': closingTime,
    'reason': reason,
  };

  ShopScheduleOverride copyWith({
    DateTime? overrideDate,
    bool? isClosed,
    String? openingTime,
    String? closingTime,
    String? reason,
  }) {
    return ShopScheduleOverride(
      overrideDate: overrideDate ?? this.overrideDate,
      isClosed: isClosed ?? this.isClosed,
      openingTime: openingTime ?? this.openingTime,
      closingTime: closingTime ?? this.closingTime,
      reason: reason ?? this.reason,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is ShopScheduleOverride &&
        other.overrideDate.year == overrideDate.year &&
        other.overrideDate.month == overrideDate.month &&
        other.overrideDate.day == overrideDate.day &&
        other.isClosed == isClosed &&
        other.openingTime == openingTime &&
        other.closingTime == closingTime &&
        other.reason == reason;
  }

  @override
  int get hashCode => Object.hash(
        overrideDate.year,
        overrideDate.month,
        overrideDate.day,
        isClosed,
        openingTime,
        closingTime,
        reason,
      );

  @override
  String toString() =>
      'ShopScheduleOverride(date: $formattedDateStr, isClosed: $isClosed, hours: $openingTime-$closingTime, reason: $reason)';
}
