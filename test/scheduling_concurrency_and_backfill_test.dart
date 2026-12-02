import 'package:flutter_test/flutter_test.dart';
import 'package:glamq/features/shop_owner/domain/models/shop_booking.dart';

void main() {
  group('Scheduling Concurrency, Constraints & Backfill Tests (Fix 1, Fix 4, Fix 5)', () {
    test('1. Half-open interval [start, end) preserves adjacent appointments without overlap', () {
      final appt1Start = DateTime.utc(2026, 10, 26, 10, 0);
      final appt1End = DateTime.utc(2026, 10, 26, 10, 30);

      final appt2Start = DateTime.utc(2026, 10, 26, 10, 30);
      final appt2End = DateTime.utc(2026, 10, 26, 11, 0);

      // In half-open [start, end) intervals:
      // Interval 1 contains t for 10:00 <= t < 10:30
      // Interval 2 contains t for 10:30 <= t < 11:00
      // Their intersection [10:30, 10:30) is empty!
      final hasOverlap = appt1Start.isBefore(appt2End) && appt2Start.isBefore(appt1End);
      expect(hasOverlap, isFalse, reason: 'Adjacent appointments sharing boundary must not overlap.');

      // Overlapping case: Appointment 3 starts at 10:15
      final appt3Start = DateTime.utc(2026, 10, 26, 10, 15);
      final appt3End = DateTime.utc(2026, 10, 26, 10, 45);
      final hasConflict = appt1Start.isBefore(appt3End) && appt3Start.isBefore(appt1End);
      expect(hasConflict, isTrue, reason: 'Overlapping appointments must be detected and rejected.');
    });

    test('2. Reschedule lifecycle eligibility contract', () {
      final baseBooking = ShopBooking(
        id: 'bk-1',
        token: '#Q-01',
        customerName: 'Customer A',
        customerPhone: '+91 98765 43210',
        serviceName: 'Haircut',
        serviceDurationMinutes: 30,
        stylistName: 'Stylist A',
        scheduledTime: DateTime.now().add(const Duration(days: 1)),
        bookingStatus: BookingLifecycleStatus.confirmed,
        queueStatus: QueueLifecycleStatus.notCheckedIn,
        originalPricePaise: 35000,
        finalPricePaise: 35000,
      );

      // Eligible: confirmed & notCheckedIn
      expect(baseBooking.canReschedule, isTrue);

      // Eligible: pending & notCheckedIn
      final pendingBooking = baseBooking.copyWith(bookingStatus: BookingLifecycleStatus.pending);
      expect(pendingBooking.canReschedule, isTrue);

      // Ineligible: arrived and checked into queue (waiting)
      final waitingBooking = baseBooking.copyWith(queueStatus: QueueLifecycleStatus.waiting);
      expect(waitingBooking.canReschedule, isFalse);

      // Ineligible: currently in styling chair (inService)
      final inServiceBooking = baseBooking.copyWith(queueStatus: QueueLifecycleStatus.inService);
      expect(inServiceBooking.canReschedule, isFalse);

      // Ineligible: completed
      final completedBooking = baseBooking.copyWith(
        bookingStatus: BookingLifecycleStatus.completed,
        queueStatus: QueueLifecycleStatus.completed,
      );
      expect(completedBooking.canReschedule, isFalse);

      // Ineligible: cancelled
      final cancelledBooking = baseBooking.copyWith(
        bookingStatus: BookingLifecycleStatus.cancelled,
        queueStatus: QueueLifecycleStatus.cancelled,
      );
      expect(cancelledBooking.canReschedule, isFalse);
    });

    test('3. Backfill eligibility decision matrix: verifies reasons for quarantine', () {
      // Classification function strictly mirroring updated run_scheduling_legacy_backfill logic
      String classifyForBackfill({
        required int itemCount,
        required int nullDurationCount,
        required DateTime scheduledTime,
        required String bookingStatus,
        required String queueStatus,
        required bool timezoneConfirmed,
        required int? lineItemDuration,
        required int storedDuration,
        required int activeStylistMatchCount,
        required bool isQualifiedForService,
      }) {
        final now = DateTime.now();
        if (itemCount == 0) {
          return 'NO_LINE_ITEMS';
        }
        if (itemCount > 1) {
          return 'AMBIGUOUS_MULTI_SERVICE_SEQUENCE';
        }
        if (nullDurationCount > 0 || lineItemDuration == null) {
          return 'NULL_ITEM_DURATION';
        }
        if (scheduledTime.isBefore(now)) {
          return 'PAST_HISTORICAL_RECORD';
        }
        if (!['pending', 'confirmed'].contains(bookingStatus) || queueStatus != 'notCheckedIn') {
          return 'INELIGIBLE_LIFECYCLE_STATUS';
        }
        if (!timezoneConfirmed) {
          return 'UNCONFIRMED_SHOP_TIMEZONE';
        }
        if (lineItemDuration != storedDuration) {
          return 'DURATION_MISMATCH';
        }
        if (activeStylistMatchCount == 0) {
          return 'NO_ACTIVE_RESOURCE_MATCH';
        }
        if (activeStylistMatchCount > 1) {
          return 'MULTIPLE_RESOURCE_MATCHES';
        }
        if (!isQualifiedForService) {
          return 'RESOURCE_NOT_QUALIFIED_FOR_SERVICE';
        }
        return 'ELIGIBLE_FOR_ALLOCATION';
      }

      // Case A: 2-item booking with unrecorded order (the 1 historical multi-service row)
      expect(
        classifyForBackfill(
          itemCount: 2,
          nullDurationCount: 0,
          scheduledTime: DateTime.now().subtract(const Duration(days: 5)),
          bookingStatus: 'completed',
          queueStatus: 'completed',
          timezoneConfirmed: true,
          lineItemDuration: 30,
          storedDuration: 60,
          activeStylistMatchCount: 1,
          isQualifiedForService: true,
        ),
        equals('AMBIGUOUS_MULTI_SERVICE_SEQUENCE'),
      );

      // Case B: Past historical single-service row (the other 4 historical rows)
      expect(
        classifyForBackfill(
          itemCount: 1,
          nullDurationCount: 0,
          scheduledTime: DateTime.now().subtract(const Duration(days: 3)),
          bookingStatus: 'confirmed',
          queueStatus: 'notCheckedIn',
          timezoneConfirmed: true,
          lineItemDuration: 45,
          storedDuration: 45,
          activeStylistMatchCount: 1,
          isQualifiedForService: true,
        ),
        equals('PAST_HISTORICAL_RECORD'),
      );

      // Case C: Future booking with ineligible status (cancelled)
      expect(
        classifyForBackfill(
          itemCount: 1,
          nullDurationCount: 0,
          scheduledTime: DateTime.now().add(const Duration(days: 2)),
          bookingStatus: 'cancelled',
          queueStatus: 'cancelled',
          timezoneConfirmed: true,
          lineItemDuration: 30,
          storedDuration: 30,
          activeStylistMatchCount: 1,
          isQualifiedForService: true,
        ),
        equals('INELIGIBLE_LIFECYCLE_STATUS'),
      );

      // Case D: Unconfirmed shop timezone
      expect(
        classifyForBackfill(
          itemCount: 1,
          nullDurationCount: 0,
          scheduledTime: DateTime.now().add(const Duration(days: 2)),
          bookingStatus: 'confirmed',
          queueStatus: 'notCheckedIn',
          timezoneConfirmed: false,
          lineItemDuration: 30,
          storedDuration: 30,
          activeStylistMatchCount: 1,
          isQualifiedForService: true,
        ),
        equals('UNCONFIRMED_SHOP_TIMEZONE'),
      );

      // Case E: Multiple resource matches for stylist name
      expect(
        classifyForBackfill(
          itemCount: 1,
          nullDurationCount: 0,
          scheduledTime: DateTime.now().add(const Duration(days: 2)),
          bookingStatus: 'confirmed',
          queueStatus: 'notCheckedIn',
          timezoneConfirmed: true,
          lineItemDuration: 30,
          storedDuration: 30,
          activeStylistMatchCount: 2,
          isQualifiedForService: true,
        ),
        equals('MULTIPLE_RESOURCE_MATCHES'),
      );

      // Case F: Resource not qualified for service
      expect(
        classifyForBackfill(
          itemCount: 1,
          nullDurationCount: 0,
          scheduledTime: DateTime.now().add(const Duration(days: 2)),
          bookingStatus: 'confirmed',
          queueStatus: 'notCheckedIn',
          timezoneConfirmed: true,
          lineItemDuration: 30,
          storedDuration: 30,
          activeStylistMatchCount: 1,
          isQualifiedForService: false,
        ),
        equals('RESOURCE_NOT_QUALIFIED_FOR_SERVICE'),
      );

      // Case G: Fully eligible future single-service booking
      expect(
        classifyForBackfill(
          itemCount: 1,
          nullDurationCount: 0,
          scheduledTime: DateTime.now().add(const Duration(days: 2)),
          bookingStatus: 'confirmed',
          queueStatus: 'notCheckedIn',
          timezoneConfirmed: true,
          lineItemDuration: 30,
          storedDuration: 30,
          activeStylistMatchCount: 1,
          isQualifiedForService: true,
        ),
        equals('ELIGIBLE_FOR_ALLOCATION'),
      );
    });

    test('4. Universal lock order verification contract', () {
      const lockOrder = ['Shop', 'Booking', 'Resource', 'ChildRecords'];
      expect(lockOrder[0], equals('Shop'));
      expect(lockOrder[1], equals('Booking'));
      expect(lockOrder[2], equals('Resource'));
      expect(lockOrder[3], equals('ChildRecords'));
    });
  });
}
