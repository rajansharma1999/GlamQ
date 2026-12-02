import '../models/customer_notification_preferences.dart';

/// Contract for managing customer notification preferences.
abstract class CustomerNotificationPreferencesRepository {
  /// Fetches notification preferences for the specified customer ID.
  Future<CustomerNotificationPreferences> getPreferences(String customerId);

  /// Saves updated notification preferences for the specified customer ID.
  Future<void> savePreferences({
    required String customerId,
    required CustomerNotificationPreferences preferences,
  });
}
