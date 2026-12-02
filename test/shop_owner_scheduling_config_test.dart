import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:glamq/core/services/supabase_service.dart';
import 'package:glamq/features/shop_owner/domain/models/shop_schedule.dart';
import 'package:glamq/features/shop_owner/presentation/providers/shop_owner_provider.dart';
import 'package:glamq/features/shop_owner/presentation/screens/shop_owner_dashboard_screen.dart';
import 'package:glamq/features/shop_owner/presentation/screens/shop_owner_slots_screen.dart';

void main() {
  group('Shop Owner Scheduling Configuration & Timezone Confirmation (Blocker 2, Blocker 4)', () {
    test('1. Initial unconfirmed shop state preserves unconfirmed flag', () {
      final state = ShopOwnerState(
        bookings: const [],
        staffMembers: const [],
        serviceConfigs: const [],
        blockedSlots: const [],
        platformFeePaise: 800,
        activeShopId: 'shop-1',
        activeShopName: 'Downtown Salon',
        timezone: 'Asia/Kolkata',
        timezoneConfirmed: false, // Unconfirmed
      );

      expect(state.timezoneConfirmed, isFalse);
      expect(state.timezone, equals('Asia/Kolkata'));
    });

    test('2. confirmShopTimezone validates identifier and updates confirmed state', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final notifier = container.read(shopOwnerProvider.notifier);

      // Confirming with invalid zone throws FormatException
      expect(
        () => notifier.confirmShopTimezone('Invalid/Nowhere'),
        throwsA(isA<FormatException>()),
      );

      expect(
        () => notifier.confirmShopTimezone('+05:30'),
        throwsA(isA<FormatException>()),
      );

      // Confirming with valid IANA timezone updates state
      await notifier.confirmShopTimezone('America/New_York');
      final updatedState = container.read(shopOwnerProvider);
      expect(updatedState.timezone, equals('America/New_York'));
      expect(updatedState.timezoneConfirmed, isTrue);
    });

    testWidgets('3. Timezone confirmation banner renders when timezoneConfirmed is false', (tester) async {
      final container = ProviderContainer(
        overrides: [
          shopOwnerProvider.overrideWith(() => _FakeShopOwnerNotifier(
                ShopOwnerState(
                  bookings: const [],
                  staffMembers: const [],
                  serviceConfigs: const [],
                  blockedSlots: const [],
                  platformFeePaise: 800,
                  activeShopId: 'shop-test-1',
                  activeShopName: 'Test Salon',
                  timezone: 'Asia/Kolkata',
                  timezoneConfirmed: false, // Unconfirmed!
                ),
              )),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: ShopOwnerDashboardScreen(),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Verify the confirmation banner is rendered
      expect(find.text('Action Required: Confirm Salon Timezone'), findsOneWidget);
      expect(find.text('Confirm Timezone'), findsOneWidget);
    });

    testWidgets('4. Timezone confirmation banner is hidden when timezoneConfirmed is true', (tester) async {
      final container = ProviderContainer(
        overrides: [
          shopOwnerProvider.overrideWith(() => _FakeShopOwnerNotifier(
                ShopOwnerState(
                  bookings: const [],
                  staffMembers: const [],
                  serviceConfigs: const [],
                  blockedSlots: const [],
                  platformFeePaise: 800,
                  activeShopId: 'shop-test-1',
                  activeShopName: 'Test Salon',
                  timezone: 'Asia/Kolkata',
                  timezoneConfirmed: true, // Confirmed!
                ),
              )),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: ShopOwnerDashboardScreen(),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Verify the confirmation banner is NOT rendered
      expect(find.text('Action Required: Confirm Salon Timezone'), findsNothing);
    });

    testWidgets('5. Tapping Confirm Timezone opens dialog with preview and disclaimers', (tester) async {
      final container = ProviderContainer(
        overrides: [
          shopOwnerProvider.overrideWith(() => _FakeShopOwnerNotifier(
                ShopOwnerState(
                  bookings: const [],
                  staffMembers: const [],
                  serviceConfigs: const [],
                  blockedSlots: const [],
                  platformFeePaise: 800,
                  activeShopId: 'shop-test-1',
                  activeShopName: 'Test Salon',
                  timezone: 'Asia/Kolkata',
                  timezoneConfirmed: false,
                ),
              )),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: ShopOwnerDashboardScreen(),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Tap Confirm Timezone
      await tester.tap(find.text('Confirm Timezone'));
      await tester.pumpAndSettle();

      // Verify dialog appears
      expect(find.text('Confirm Salon Timezone'), findsOneWidget);
      expect(find.textContaining('Select your salon\'s physical location timezone'), findsOneWidget);
      expect(find.textContaining('Current salon time:'), findsOneWidget);
      expect(find.text('Confirm & Activate'), findsOneWidget);
    });

    test('6. setScheduleOverride RPC argument mapping strictly matches SQL contract', () async {
      final fakeClient = _RecordingSupabaseClient();
      final container = ProviderContainer(
        overrides: [
          supabaseClientProvider.overrideWithValue(fakeClient),
          shopOwnerProvider.overrideWith(() => _FakeShopOwnerNotifier(
                ShopOwnerState(
                  bookings: const [],
                  staffMembers: const [],
                  serviceConfigs: const [],
                  blockedSlots: const [],
                  platformFeePaise: 800,
                  activeShopId: 'shop-test-1',
                  activeShopName: 'Test Salon',
                  timezone: 'Asia/Kolkata',
                  timezoneConfirmed: true,
                  isMockData: false,
                ),
              )),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(shopOwnerProvider.notifier);
      await notifier.setScheduleOverride(
        overrideDate: DateTime(2026, 11, 15),
        isClosed: false,
        openTime: '10:00',
        closeTime: '19:00',
        reason: 'Extended Diwali Hours',
        resourceId: 'res-should-be-omitted',
      );

      expect(fakeClient.recordedRpcName, equals('set_shop_schedule_override'));
      expect(fakeClient.recordedParams, isNotNull);
      final params = fakeClient.recordedParams!;

      // Verify exact parameter names expected by SQL
      expect(params['p_shop_id'], equals('shop-test-1'));
      expect(params['p_override_date'], equals('2026-11-15'));
      expect(params['p_is_closed'], isFalse);
      expect(params['p_opening_time'], equals('10:00'));
      expect(params['p_closing_time'], equals('19:00'));
      expect(params['p_reason'], equals('Extended Diwali Hours'));

      // Verify obsolete/unsupported parameters are strictly omitted
      expect(params.containsKey('p_open_time'), isFalse);
      expect(params.containsKey('p_close_time'), isFalse);
      expect(params.containsKey('p_resource_id'), isFalse);
    });

    test('7. deleteScheduleOverride RPC argument mapping strictly matches SQL contract', () async {
      final fakeClient = _RecordingSupabaseClient();
      final container = ProviderContainer(
        overrides: [
          supabaseClientProvider.overrideWithValue(fakeClient),
          shopOwnerProvider.overrideWith(() => _FakeShopOwnerNotifier(
                ShopOwnerState(
                  bookings: const [],
                  staffMembers: const [],
                  serviceConfigs: const [],
                  blockedSlots: const [],
                  platformFeePaise: 800,
                  activeShopId: 'shop-test-1',
                  activeShopName: 'Test Salon',
                  timezone: 'Asia/Kolkata',
                  timezoneConfirmed: true,
                  isMockData: false,
                ),
              )),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(shopOwnerProvider.notifier);
      await notifier.deleteScheduleOverride(
        overrideDate: DateTime(2026, 11, 15),
        resourceId: 'res-should-be-omitted',
      );

      expect(fakeClient.recordedRpcName, equals('delete_shop_schedule_override'));
      expect(fakeClient.recordedParams, isNotNull);
      final params = fakeClient.recordedParams!;

      // Verify exact parameter names expected by SQL
      expect(params['p_shop_id'], equals('shop-test-1'));
      expect(params['p_override_date'], equals('2026-11-15'));

      // Verify unsupported parameter is strictly omitted
      expect(params.containsKey('p_resource_id'), isFalse);
      expect(params.length, equals(2));
    });

    test('8. ShopScheduleOverride model serialization and date-only parsing', () {
      final override = ShopScheduleOverride.fromMap({
        'override_date': '2026-11-20',
        'is_closed': false,
        'opening_time': '09:30:00',
        'closing_time': '16:00:00',
        'reason': 'Special Morning Session',
      });

      expect(override.overrideDate.year, equals(2026));
      expect(override.overrideDate.month, equals(11));
      expect(override.overrideDate.day, equals(20));
      expect(override.isClosed, isFalse);
      expect(override.openingTime, equals('09:30'));
      expect(override.closingTime, equals('16:00'));
      expect(override.reason, equals('Special Morning Session'));
      expect(override.formattedDateStr, equals('2026-11-20'));
      expect(override.displayDate, equals('20 Nov 2026'));
      expect(override.displayHours, equals('09:30 – 16:00'));

      final map = override.toMap();
      expect(map['override_date'], equals('2026-11-20'));
      expect(map['is_closed'], isFalse);
      expect(map['opening_time'], equals('09:30'));
      expect(map['closing_time'], equals('16:00'));
      expect(map['reason'], equals('Special Morning Session'));

      final closed = ShopScheduleOverride(
        overrideDate: DateTime(2026, 11, 21),
        isClosed: true,
        reason: 'Holiday',
      );
      expect(closed.displayHours, equals('Closed All Day'));
    });

    test('9. setScheduleOverride in mock mode updates state in-memory', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final notifier = container.read(shopOwnerProvider.notifier);
      final testDate = DateTime.now().add(const Duration(days: 10));

      final success = await notifier.setScheduleOverride(
        overrideDate: testDate,
        isClosed: true,
        reason: 'Staff Offsite Day',
      );

      expect(success, isTrue);
      final state = container.read(shopOwnerProvider);
      final match = state.scheduleOverrides.where(
        (o) => o.overrideDate.year == testDate.year &&
               o.overrideDate.month == testDate.month &&
               o.overrideDate.day == testDate.day,
      );
      expect(match.length, equals(1));
      expect(match.first.isClosed, isTrue);
      expect(match.first.reason, equals('Staff Offsite Day'));
    });

    test('10. setScheduleOverride validates that opening time is before closing time', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final notifier = container.read(shopOwnerProvider.notifier);
      final testDate = DateTime.now().add(const Duration(days: 12));

      // Invalid: opening time later than closing time
      final success = await notifier.setScheduleOverride(
        overrideDate: testDate,
        isClosed: false,
        openTime: '18:00',
        closeTime: '10:00',
        reason: 'Invalid Hours',
      );

      expect(success, isFalse);
      final state = container.read(shopOwnerProvider);
      expect(state.errorMessage, contains('Opening time must be strictly before closing time.'));
    });

    test('11. deleteScheduleOverride in mock mode removes override from state', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final notifier = container.read(shopOwnerProvider.notifier);
      final testDate = DateTime.now().add(const Duration(days: 14));

      await notifier.setScheduleOverride(
        overrideDate: testDate,
        isClosed: true,
        reason: 'Temporary Closure',
      );

      final before = container.read(shopOwnerProvider).scheduleOverrides;
      expect(before.any((o) => o.overrideDate.day == testDate.day), isTrue);

      final deleteSuccess = await notifier.deleteScheduleOverride(overrideDate: testDate);
      expect(deleteSuccess, isTrue);

      final after = container.read(shopOwnerProvider).scheduleOverrides;
      expect(after.any((o) => o.overrideDate.day == testDate.day), isFalse);
    });

    test('12. setScheduleOverride handles RPC failure gracefully', () async {
      final throwingClient = _ThrowingSupabaseClient(
        const PostgrestException(message: 'Database connection failed', code: '500'),
      );
      final container = ProviderContainer(
        overrides: [
          supabaseClientProvider.overrideWithValue(throwingClient),
          shopOwnerProvider.overrideWith(() => _FakeShopOwnerNotifier(
                ShopOwnerState(
                  bookings: const [],
                  staffMembers: const [],
                  serviceConfigs: const [],
                  blockedSlots: const [],
                  platformFeePaise: 800,
                  activeShopId: 'shop-test-1',
                  activeShopName: 'Test Salon',
                  timezone: 'Asia/Kolkata',
                  timezoneConfirmed: true,
                  isMockData: false,
                ),
              )),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(shopOwnerProvider.notifier);
      final success = await notifier.setScheduleOverride(
        overrideDate: DateTime(2026, 11, 25),
        isClosed: true,
        reason: 'Holiday',
      );

      expect(success, isFalse);
      final state = container.read(shopOwnerProvider);
      expect(state.isLoading, isFalse);
      expect(state.errorMessage, isNotNull);
      expect(state.errorMessage, contains('Database connection failed'));
    });

    test('13. deleteScheduleOverride handles RPC failure gracefully', () async {
      final throwingClient = _ThrowingSupabaseClient(
        const PostgrestException(message: 'Permission denied', code: '403'),
      );
      final container = ProviderContainer(
        overrides: [
          supabaseClientProvider.overrideWithValue(throwingClient),
          shopOwnerProvider.overrideWith(() => _FakeShopOwnerNotifier(
                ShopOwnerState(
                  bookings: const [],
                  staffMembers: const [],
                  serviceConfigs: const [],
                  blockedSlots: const [],
                  platformFeePaise: 800,
                  activeShopId: 'shop-test-1',
                  activeShopName: 'Test Salon',
                  timezone: 'Asia/Kolkata',
                  timezoneConfirmed: true,
                  isMockData: false,
                ),
              )),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(shopOwnerProvider.notifier);
      final success = await notifier.deleteScheduleOverride(
        overrideDate: DateTime(2026, 11, 25),
      );

      expect(success, isFalse);
      final state = container.read(shopOwnerProvider);
      expect(state.isLoading, isFalse);
      expect(state.errorMessage, isNotNull);
      expect(state.errorMessage, contains('Permission denied'));
    });

    testWidgets('14. ShopOwnerSlotsScreen renders Schedule Overrides section and cards', (tester) async {
      final testDate = DateTime.now().add(const Duration(days: 3));
      final container = ProviderContainer(
        overrides: [
          shopOwnerProvider.overrideWith(() => _FakeShopOwnerNotifier(
                ShopOwnerState(
                  bookings: const [],
                  staffMembers: const [],
                  serviceConfigs: const [],
                  blockedSlots: const [],
                  scheduleOverrides: [
                    ShopScheduleOverride(
                      overrideDate: testDate,
                      isClosed: true,
                      reason: 'National Holiday',
                    ),
                  ],
                  platformFeePaise: 800,
                  activeShopId: 'shop-test-1',
                  activeShopName: 'Test Salon',
                  timezone: 'Asia/Kolkata',
                  timezoneConfirmed: true,
                ),
              )),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: ShopOwnerSlotsScreen(),
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('Schedule Overrides & Closures'), findsOneWidget);
      expect(find.byKey(const Key('btn_add_schedule_override')), findsOneWidget);
      expect(find.text('Full-Day Closed'), findsOneWidget);
      expect(find.text('National Holiday'), findsOneWidget);
    });

    testWidgets('15. ShopOwnerSlotsScreen renders empty state when no overrides exist', (tester) async {
      final container = ProviderContainer(
        overrides: [
          shopOwnerProvider.overrideWith(() => _FakeShopOwnerNotifier(
                ShopOwnerState(
                  bookings: const [],
                  staffMembers: const [],
                  serviceConfigs: const [],
                  blockedSlots: const [],
                  scheduleOverrides: const [],
                  platformFeePaise: 800,
                  activeShopId: 'shop-test-1',
                  activeShopName: 'Test Salon',
                  timezone: 'Asia/Kolkata',
                  timezoneConfirmed: true,
                ),
              )),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: ShopOwnerSlotsScreen(),
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(
        find.text('No upcoming schedule overrides. Your salon follows standard operating hours.'),
        findsOneWidget,
      );
    });

    testWidgets('16. Delete button opens confirmation dialog', (tester) async {
      final testDate = DateTime.now().add(const Duration(days: 5));
      final dateStr = '${testDate.year.toString().padLeft(4, '0')}-${testDate.month.toString().padLeft(2, '0')}-${testDate.day.toString().padLeft(2, '0')}';

      final container = ProviderContainer(
        overrides: [
          shopOwnerProvider.overrideWith(() => _FakeShopOwnerNotifier(
                ShopOwnerState(
                  bookings: const [],
                  staffMembers: const [],
                  serviceConfigs: const [],
                  blockedSlots: const [],
                  scheduleOverrides: [
                    ShopScheduleOverride(
                      overrideDate: testDate,
                      isClosed: true,
                      reason: 'Renovation Day',
                    ),
                  ],
                  platformFeePaise: 800,
                  activeShopId: 'shop-test-1',
                  activeShopName: 'Test Salon',
                  timezone: 'Asia/Kolkata',
                  timezoneConfirmed: true,
                ),
              )),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: ShopOwnerSlotsScreen(),
          ),
        ),
      );

      await tester.pumpAndSettle();

      final deleteBtn = find.byKey(Key('btn_delete_override_$dateStr'));
      expect(deleteBtn, findsOneWidget);

      await tester.tap(deleteBtn);
      await tester.pumpAndSettle();

      expect(find.text('Delete Schedule Override?'), findsOneWidget);
      expect(find.text('Cancel'), findsOneWidget);
      expect(find.text('Delete'), findsOneWidget);
    });
  });
}

class _FakeShopOwnerNotifier extends ShopOwnerNotifier {
  final ShopOwnerState _initialState;
  _FakeShopOwnerNotifier(this._initialState);

  @override
  ShopOwnerState build() => _initialState;
}

class _RecordingSupabaseClient extends Fake implements SupabaseClient {
  String? recordedRpcName;
  Map<String, dynamic>? recordedParams;

  @override
  PostgrestFilterBuilder<T> rpc<T>(
    String fn, {
    Map<String, dynamic>? params,
    dynamic get,
  }) {
    recordedRpcName = fn;
    recordedParams = params;
    return _FakePostgrestFilterBuilder<T>(null);
  }
}

class _FakePostgrestFilterBuilder<T> extends Fake
    implements PostgrestFilterBuilder<T>, Future<T> {
  final dynamic _result;
  _FakePostgrestFilterBuilder(this._result);

  @override
  Future<R> then<R>(FutureOr<R> Function(T value) onValue,
      {Function? onError}) {
    return Future<T>.value(_result as T).then(onValue, onError: onError);
  }
}

class _ThrowingSupabaseClient extends Fake implements SupabaseClient {
  final Exception error;
  _ThrowingSupabaseClient(this.error);

  @override
  PostgrestFilterBuilder<T> rpc<T>(
    String fn, {
    Map<String, dynamic>? params,
    dynamic get,
  }) {
    return _ThrowingPostgrestFilterBuilder<T>(error);
  }
}

class _ThrowingPostgrestFilterBuilder<T> extends Fake
    implements PostgrestFilterBuilder<T>, Future<T> {
  final Exception _error;
  _ThrowingPostgrestFilterBuilder(this._error);

  @override
  Future<R> then<R>(FutureOr<R> Function(T value) onValue,
      {Function? onError}) {
    return Future<T>.error(_error).then(onValue, onError: onError);
  }
}

