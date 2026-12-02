import 'package:flutter/foundation.dart';

/// Customer preferences for transactional and promotional notifications.
///
/// Distinguishes between critical appointment/turn tracking updates
/// and optional promotional marketing content.
@immutable
class CustomerNotificationPreferences {
  /// Essential transactional booking confirmations and status changes.
  final bool bookingConfirmations;

  /// Upcoming appointment reminders (e.g. 2 hours before scheduled time).
  final bool appointmentReminders;

  /// Real-time live queue progression and "your turn is approaching" alerts.
  final bool turnApproachingAlerts;

  /// Optional promotional salon deals, festival offers, and seasonal discounts.
  final bool promotionalUpdates;

  /// Digital booking receipts sent to registered email address.
  final bool emailReceipts;

  const CustomerNotificationPreferences({
    this.bookingConfirmations = true,
    this.appointmentReminders = true,
    this.turnApproachingAlerts = true,
    this.promotionalUpdates = false,
    this.emailReceipts = true,
  });

  CustomerNotificationPreferences copyWith({
    bool? bookingConfirmations,
    bool? appointmentReminders,
    bool? turnApproachingAlerts,
    bool? promotionalUpdates,
    bool? emailReceipts,
  }) {
    return CustomerNotificationPreferences(
      bookingConfirmations: bookingConfirmations ?? this.bookingConfirmations,
      appointmentReminders: appointmentReminders ?? this.appointmentReminders,
      turnApproachingAlerts: turnApproachingAlerts ?? this.turnApproachingAlerts,
      promotionalUpdates: promotionalUpdates ?? this.promotionalUpdates,
      emailReceipts: emailReceipts ?? this.emailReceipts,
    );
  }

  factory CustomerNotificationPreferences.fromMap(Map<String, dynamic> map) {
    return CustomerNotificationPreferences(
      bookingConfirmations: map['booking_confirmations'] ?? true,
      appointmentReminders: map['appointment_reminders'] ?? true,
      turnApproachingAlerts: map['turn_approaching_alerts'] ?? true,
      promotionalUpdates: map['promotional_updates'] ?? false,
      emailReceipts: map['email_receipts'] ?? true,
    );
  }

  Map<String, dynamic> toMap({String? customerId}) {
    return {
      if (customerId != null && customerId.isNotEmpty) 'customer_id': customerId,
      'booking_confirmations': bookingConfirmations,
      'appointment_reminders': appointmentReminders,
      'turn_approaching_alerts': turnApproachingAlerts,
      'promotional_updates': promotionalUpdates,
      'email_receipts': emailReceipts,
      'updated_at': DateTime.now().toIso8601String(),
    };
  }
}
