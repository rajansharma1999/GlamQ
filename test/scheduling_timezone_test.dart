import 'package:flutter_test/flutter_test.dart';
import 'package:glamq/core/utils/scheduling_timezone_utils.dart';

void main() {
  group('SchedulingTimezoneUtils — Complete IANA tzdb Tests (Fix 2, Blocker 3)', () {
    test('1. India Standard Time (IST) offset and round-trip conversion', () {
      final utcInstant = DateTime.utc(2026, 10, 25, 10, 0, 0); // 10:00 UTC
      final offset = SchedulingTimezoneUtils.getOffsetAt('Asia/Kolkata', utcInstant);

      // IST is fixed UTC+05:30 (330 minutes)
      expect(offset.inMinutes, equals(330));
      expect(offset.inHours, equals(5));

      final shopLocal = SchedulingTimezoneUtils.toShopLocalTime(utcInstant, 'Asia/Kolkata');
      expect(shopLocal.hour, equals(15)); // 15:30 IST
      expect(shopLocal.minute, equals(30));

      final backToUtc = SchedulingTimezoneUtils.toUtcInstant(shopLocal, 'Asia/Kolkata');
      expect(backToUtc, equals(utcInstant));
    });

    test('2. US Daylight Saving Time (DST) for America/New_York', () {
      // Summer (EDT, UTC-4): July 15, 2026
      final summerUtc = DateTime.utc(2026, 7, 15, 12, 0, 0);
      final summerOffset = SchedulingTimezoneUtils.getOffsetAt('America/New_York', summerUtc);
      expect(summerOffset.inHours, equals(-4));

      final summerLocal = SchedulingTimezoneUtils.toShopLocalTime(summerUtc, 'America/New_York');
      expect(summerLocal.hour, equals(8)); // 12:00 UTC - 4h = 08:00 EDT

      // Winter (EST, UTC-5): December 15, 2026
      final winterUtc = DateTime.utc(2026, 12, 15, 12, 0, 0);
      final winterOffset = SchedulingTimezoneUtils.getOffsetAt('America/New_York', winterUtc);
      expect(winterOffset.inHours, equals(-5));

      final winterLocal = SchedulingTimezoneUtils.toShopLocalTime(winterUtc, 'America/New_York');
      expect(winterLocal.hour, equals(7)); // 12:00 UTC - 5h = 07:00 EST
    });

    test('3. European DST for Europe/London', () {
      // Summer (BST, UTC+1): June 20, 2026
      final summerUtc = DateTime.utc(2026, 6, 20, 10, 0, 0);
      final summerOffset = SchedulingTimezoneUtils.getOffsetAt('Europe/London', summerUtc);
      expect(summerOffset.inHours, equals(1));

      // Winter (GMT, UTC+0): January 20, 2026
      final winterUtc = DateTime.utc(2026, 1, 20, 10, 0, 0);
      final winterOffset = SchedulingTimezoneUtils.getOffsetAt('Europe/London', winterUtc);
      expect(winterOffset.inHours, equals(0));
    });

    test('4. Southern-hemisphere DST for Australia/Sydney', () {
      // Sydney summer (AEDT, UTC+11): January 15, 2026
      final summerUtc = DateTime.utc(2026, 1, 15, 12, 0, 0);
      final summerOffset = SchedulingTimezoneUtils.getOffsetAt('Australia/Sydney', summerUtc);
      expect(summerOffset.inHours, equals(11));

      // Sydney winter (AEST, UTC+10): July 15, 2026
      final winterUtc = DateTime.utc(2026, 7, 15, 12, 0, 0);
      final winterOffset = SchedulingTimezoneUtils.getOffsetAt('Australia/Sydney', winterUtc);
      expect(winterOffset.inHours, equals(10));
    });

    test('5. Non-hour offset timezone with DST: Australia/Adelaide', () {
      // Adelaide winter (ACST, UTC+9:30 = 570 mins): July 1, 2026
      final winterUtc = DateTime.utc(2026, 7, 1, 12, 0, 0);
      final winterOffset = SchedulingTimezoneUtils.getOffsetAt('Australia/Adelaide', winterUtc);
      expect(winterOffset.inMinutes, equals(570)); // 9h 30m

      // Adelaide summer (ACDT, UTC+10:30 = 630 mins): January 1, 2026
      final summerUtc = DateTime.utc(2026, 1, 1, 12, 0, 0);
      final summerOffset = SchedulingTimezoneUtils.getOffsetAt('Australia/Adelaide', summerUtc);
      expect(summerOffset.inMinutes, equals(630)); // 10h 30m
    });

    test('6. Non-hour fixed offset timezone: Asia/Kathmandu (UTC+5:45)', () {
      final utc = DateTime.utc(2026, 5, 1, 12, 0, 0);
      final offset = SchedulingTimezoneUtils.getOffsetAt('Asia/Kathmandu', utc);
      expect(offset.inMinutes, equals(345)); // 5h 45m
    });

    test('7. Midnight boundary crossing and accurate queue-date calculation', () {
      // 19:30 UTC on Oct 25 is 01:00 AM on Oct 26 in India (IST)
      final instantNearMidnightUtc = DateTime.utc(2026, 10, 25, 19, 30, 0);

      // In UTC, date is Oct 25
      expect(instantNearMidnightUtc.day, equals(25));

      // In Asia/Kolkata, the operational queue date MUST be Oct 26
      final queueDate = SchedulingTimezoneUtils.calculateQueueDate(instantNearMidnightUtc, 'Asia/Kolkata');
      expect(queueDate.year, equals(2026));
      expect(queueDate.month, equals(10));
      expect(queueDate.day, equals(26)); // Next calendar day!
    });

    test('8. Year boundary crossing (Dec 31 to Jan 1)', () {
      // 20:00 UTC on Dec 31, 2026 is 01:30 AM on Jan 1, 2027 in India
      final yearEndUtc = DateTime.utc(2026, 12, 31, 20, 0, 0);
      final local = SchedulingTimezoneUtils.toShopLocalTime(yearEndUtc, 'Asia/Kolkata');
      expect(local.year, equals(2027));
      expect(local.month, equals(1));
      expect(local.day, equals(1));
      expect(local.hour, equals(1));
      expect(local.minute, equals(30));

      final queueDate = SchedulingTimezoneUtils.calculateQueueDate(yearEndUtc, 'Asia/Kolkata');
      expect(queueDate.year, equals(2027));
      expect(queueDate.month, equals(1));
      expect(queueDate.day, equals(1));
    });

    test('9. Spring-forward nonexistent local time resolution', () {
      // In New York, at 2:00 AM on March 8, 2026, clocks spring forward to 3:00 AM.
      // 2:30 AM local time does not exist.
      // tz.TZDateTime advances to a valid deterministic instant (07:30 UTC = 3:30 AM EDT).
      final nonexistentLocal = DateTime(2026, 3, 8, 2, 30, 0);
      final utc = SchedulingTimezoneUtils.toUtcInstant(nonexistentLocal, 'America/New_York');

      // Convert back to local
      final resolvedLocal = SchedulingTimezoneUtils.toShopLocalTime(utc, 'America/New_York');
      expect(resolvedLocal.hour, equals(3));
      expect(resolvedLocal.minute, equals(30));
    });

    test('10. Strict IANA validation rejects numeric offsets, empty strings, and invalid zones', () {
      // Valid geographic zones
      expect(SchedulingTimezoneUtils.isValidIanaTimezone('Asia/Kolkata'), isTrue);
      expect(SchedulingTimezoneUtils.isValidIanaTimezone('America/New_York'), isTrue);
      expect(SchedulingTimezoneUtils.isValidIanaTimezone('Europe/London'), isTrue);
      expect(SchedulingTimezoneUtils.isValidIanaTimezone('Australia/Sydney'), isTrue);
      expect(SchedulingTimezoneUtils.isValidIanaTimezone('Australia/Adelaide'), isTrue);
      expect(SchedulingTimezoneUtils.isValidIanaTimezone('Asia/Kathmandu'), isTrue);
      expect(SchedulingTimezoneUtils.isValidIanaTimezone('UTC'), isTrue);
      expect(SchedulingTimezoneUtils.isValidIanaTimezone('GMT'), isTrue);

      // Invalid identifiers
      expect(SchedulingTimezoneUtils.isValidIanaTimezone(''), isFalse);
      expect(SchedulingTimezoneUtils.isValidIanaTimezone('   '), isFalse);
      expect(SchedulingTimezoneUtils.isValidIanaTimezone('Invalid/Nowhere'), isFalse);
      expect(SchedulingTimezoneUtils.isValidIanaTimezone('+05:30'), isFalse);
      expect(SchedulingTimezoneUtils.isValidIanaTimezone('0'), isFalse);
      expect(SchedulingTimezoneUtils.isValidIanaTimezone('GMT+5'), isFalse);
      expect(SchedulingTimezoneUtils.isValidIanaTimezone('12345'), isFalse);
      expect(SchedulingTimezoneUtils.isValidIanaTimezone(null), isFalse);
    });

    test('11. Customer display formatting with shop context disclosure', () {
      final utcInstant = DateTime.utc(2026, 10, 25, 5, 30, 0); // 11:00 AM IST
      final formatted = SchedulingTimezoneUtils.formatShopScheduleTime(utcInstant, 'Asia/Kolkata');
      expect(formatted, contains('11:00 AM'));
      expect(formatted, contains('Asia/Kolkata'));
    });
  });
}
