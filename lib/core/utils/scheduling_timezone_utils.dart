import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

/// Comprehensive utility for IANA timezone management, daylight-saving transitions,
/// shop-local scheduling calculations, and midnight boundary resolution.
///
/// Backed by the official IANA Time Zone Database (tzdb) via the `timezone` package.
class SchedulingTimezoneUtils {
  SchedulingTimezoneUtils._();

  /// Default compatibility timezone proposed for Indian salon partners.
  static const String defaultShopTimezone = 'Asia/Kolkata';

  static bool _initialized = false;

  /// Ensures the IANA timezone database is initialized.
  static void ensureInitialized() {
    if (!_initialized) {
      tz_data.initializeTimeZones();
      _initialized = true;
    }
  }

  /// Validates whether a timezone identifier is a supported, valid IANA timezone in tzdb.
  static bool isValidIanaTimezone(String? tzName) {
    if (tzName == null) return false;
    final trimmed = tzName.trim();
    if (trimmed.isEmpty) return false;

    // Strict structural convention: reject numeric offsets (+05:30, 0, GMT+5) and bare words
    if (!RegExp(r'^[A-Za-z][A-Za-z0-9_\-]+(/[A-Za-z0-9_+\-]+)+$').hasMatch(trimmed) &&
        trimmed != 'UTC' &&
        trimmed != 'GMT') {
      return false;
    }

    ensureInitialized();
    return tz.timeZoneDatabase.locations.containsKey(trimmed);
  }

  /// Backward-compatible alias for [isValidIanaTimezone].
  static bool isValidTimezone(String? tzName) => isValidIanaTimezone(tzName);

  /// Returns the canonical timezone or falls back safely to [defaultShopTimezone].
  static String resolveShopTimezone(String? configuredTimezone) {
    if (configuredTimezone != null && isValidIanaTimezone(configuredTimezone)) {
      return configuredTimezone.trim();
    }
    return defaultShopTimezone;
  }

  /// Returns the authoritative [tz.Location] for a timezone identifier.
  static tz.Location getLocation(String timezone) {
    ensureInitialized();
    final resolved = resolveShopTimezone(timezone);
    return tz.getLocation(resolved);
  }

  /// Calculates the exact UTC offset for a target timezone at a specific UTC instant,
  /// taking into account daylight saving time (DST) transitions.
  static Duration getOffsetAt(String timezone, DateTime instantUtc) {
    ensureInitialized();
    final location = getLocation(timezone);
    final utc = instantUtc.toUtc();
    final tzDateTime = tz.TZDateTime.from(utc, location);
    return tzDateTime.timeZoneOffset;
  }

  /// Converts a UTC instant to local date/time in the shop's timezone.
  static DateTime toShopLocalTime(DateTime instantUtc, String shopTimezone) {
    ensureInitialized();
    final location = getLocation(shopTimezone);
    final utc = instantUtc.toUtc();
    final tzDateTime = tz.TZDateTime.from(utc, location);
    return DateTime(
      tzDateTime.year,
      tzDateTime.month,
      tzDateTime.day,
      tzDateTime.hour,
      tzDateTime.minute,
      tzDateTime.second,
      tzDateTime.millisecond,
    );
  }

  /// Converts a shop-local DateTime to an absolute UTC instant.
  ///
  /// Correctly resolves daylight-saving boundaries:
  /// - Nonexistent local times during spring-forward: advances to the valid post-transition time.
  /// - Ambiguous local times during fall-back: resolves deterministically to the standard time offset.
  static DateTime toUtcInstant(DateTime localTime, String shopTimezone) {
    ensureInitialized();
    final location = getLocation(shopTimezone);
    final tzDateTime = tz.TZDateTime(
      location,
      localTime.year,
      localTime.month,
      localTime.day,
      localTime.hour,
      localTime.minute,
      localTime.second,
      localTime.millisecond,
    );
    return tzDateTime.toUtc();
  }

  /// Accurately computes the operational queue date in the shop's local timezone.
  ///
  /// Prevents date shifts across midnight boundaries where UTC date differs
  /// from the shop's local business day.
  static DateTime calculateQueueDate(DateTime scheduledTime, String shopTimezone) {
    final shopLocal = toShopLocalTime(scheduledTime, shopTimezone);
    return DateTime(shopLocal.year, shopLocal.month, shopLocal.day);
  }

  /// Formats a time instant into a shop-local time string (e.g. "10:30 AM (Asia/Kolkata)").
  static String formatShopScheduleTime(DateTime instant, String shopTimezone) {
    final local = toShopLocalTime(instant, shopTimezone);
    final hour = local.hour;
    final minute = local.minute.toString().padLeft(2, '0');
    final period = hour >= 12 ? 'PM' : 'AM';
    final displayHour = hour == 0 ? 12 : (hour > 12 ? hour - 12 : hour);
    return '$displayHour:$minute $period ($shopTimezone)';
  }

  /// Formats an instant for customer-facing display in the customer's device timezone,
  /// with optional shop context disclosure if the shop local time differs.
  static String formatCustomerDisplayTime(DateTime instant, {String? shopTimezone}) {
    final local = instant.toLocal();
    final hour = local.hour;
    final minute = local.minute.toString().padLeft(2, '0');
    final period = hour >= 12 ? 'PM' : 'AM';
    final displayHour = hour == 0 ? 12 : (hour > 12 ? hour - 12 : hour);
    final formatted = '$displayHour:$minute $period';

    if (shopTimezone != null && isValidIanaTimezone(shopTimezone)) {
      final shopLocal = toShopLocalTime(instant, shopTimezone);
      if (shopLocal.hour != local.hour || shopLocal.day != local.day) {
        final shopHour = shopLocal.hour == 0 ? 12 : (shopLocal.hour > 12 ? shopLocal.hour - 12 : shopLocal.hour);
        final shopPeriod = shopLocal.hour >= 12 ? 'PM' : 'AM';
        return '$formatted ($shopHour:${shopLocal.minute.toString().padLeft(2, '0')} $shopPeriod salon time)';
      }
    }
    return formatted;
  }
}
