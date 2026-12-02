import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../../core/errors/failure.dart';
import '../../../../core/services/supabase_service.dart';
import '../../../../core/utils/scheduling_timezone_utils.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';
import '../../../booking/data/datasources/booking_remote_data_source.dart';
import '../../../booking/presentation/providers/booking_repository_provider.dart';
import '../../../customer/domain/models/shop_storefront_details.dart';
import '../../domain/models/shop_booking.dart';
import '../../domain/models/shop_earnings.dart';
import '../../domain/models/shop_schedule.dart';

/// State of the Shop Owner workspace.
@immutable
class ShopOwnerState {
  final List<ShopBooking> bookings;
  final List<ShopStaffMember> staffMembers;
  final List<ShopServiceConfig> serviceConfigs;
  final List<BlockedTimeSlot> blockedSlots;
  final List<ShopScheduleOverride> scheduleOverrides;
  final int platformFeePaise;
  final bool reversePlatformFeeOnRefund;
  final EarningsDateFilter earningsDateFilter;
  final bool isMockData;
  final bool isLoading;
  final String? errorMessage;
  final String? activeShopId;
  final String? activeShopName;
  final String? activeShopAddress;
  final String activeShopRating;
  final String? activeShopDescription;
  final List<String> activeShopAmenities;
  final String timezone;
  final bool timezoneConfirmed;
  final bool operatingHoursConfirmed;
  final List<ShopOperatingHour> weeklyOperatingHours;

  const ShopOwnerState({
    required this.bookings,
    required this.staffMembers,
    required this.serviceConfigs,
    required this.blockedSlots,
    this.scheduleOverrides = const [],
    required this.platformFeePaise,
    this.reversePlatformFeeOnRefund = true,
    this.earningsDateFilter = EarningsDateFilter.today,
    this.isMockData = true,
    this.isLoading = false,
    this.errorMessage,
    this.activeShopId,
    this.activeShopName,
    this.activeShopAddress,
    this.activeShopRating = '4.8',
    this.activeShopDescription,
    this.activeShopAmenities = const [],
    this.timezone = 'Asia/Kolkata',
    this.timezoneConfirmed = true,
    this.operatingHoursConfirmed = false,
    this.weeklyOperatingHours = const [],
  });

  /// Computed: Schedule overrides for today and future dates based on local calendar day.
  List<ShopScheduleOverride> get upcomingScheduleOverrides {
    final now = DateTime.now().toLocal();
    final todayStart = DateTime(now.year, now.month, now.day);
    return scheduleOverrides.where((o) {
      final d = DateTime(o.overrideDate.year, o.overrideDate.month, o.overrideDate.day);
      return !d.isBefore(todayStart);
    }).toList()
      ..sort((a, b) => a.overrideDate.compareTo(b.overrideDate));
  }

  /// Computed: Bookings scheduled for today based on local calendar day.
  List<ShopBooking> get todayBookings {
    final now = DateTime.now().toLocal();
    final todayStart = DateTime(now.year, now.month, now.day);
    final tomorrowStart = todayStart.add(const Duration(days: 1));

    return bookings.where((b) {
      final scheduled = b.scheduledTime.toLocal();
      return !scheduled.isBefore(todayStart) && scheduled.isBefore(tomorrowStart);
    }).toList();
  }

  /// Computed: Customers currently in the waiting queue.
  int get waitingCount =>
      bookings.where((b) => b.queueStatus == QueueLifecycleStatus.waiting).length;

  /// Computed: Bookings currently active in service.
  int get inServiceCount =>
      bookings.where((b) => b.queueStatus == QueueLifecycleStatus.inService).length;

  /// Computed: Bookings completed today based on service completion timestamp in local calendar day.
  List<ShopBooking> get completedTodayBookings {
    final now = DateTime.now().toLocal();
    final todayStart = DateTime(now.year, now.month, now.day);
    final tomorrowStart = todayStart.add(const Duration(days: 1));

    return bookings.where((b) {
      if (b.bookingStatus != BookingLifecycleStatus.completed) return false;
      final completionTime = b.serviceEndTime?.toLocal();
      if (completionTime == null) return false;
      return !completionTime.isBefore(todayStart) && completionTime.isBefore(tomorrowStart);
    }).toList();
  }

  /// Computed: Logical bookings completed today.
  int get completedTodayCount => completedTodayBookings.length;

  /// Computed: Total individual service items completed today across all bookings.
  int get todayCompletedServiceItemsCount =>
      completedTodayBookings.fold<int>(0, (sum, b) => sum + b.serviceItemCount);

  /// Computed: All-time completed bookings count.
  int get allTimeCompletedCount =>
      bookings.where((b) => b.bookingStatus == BookingLifecycleStatus.completed).length;

  /// Computed: All-time completed service items volume.
  int get allTimeCompletedServiceItemsCount => bookings
      .where((b) => b.bookingStatus == BookingLifecycleStatus.completed)
      .fold<int>(0, (sum, b) => sum + b.serviceItemCount);

  /// Computed: Bookings in confirmed state.
  int get confirmedCount =>
      bookings.where((b) => b.bookingStatus == BookingLifecycleStatus.confirmed).length;

  /// Computed: Bookings in pending state.
  int get pendingCount =>
      bookings.where((b) => b.bookingStatus == BookingLifecycleStatus.pending).length;

  /// Computed: Bookings in cancelled state.
  int get cancelledCount =>
      bookings.where((b) => b.bookingStatus == BookingLifecycleStatus.cancelled).length;

  /// Computed: Next eligible customer for immediate operational action.
  ///
  /// Priority:
  /// 1. Arrived & waiting in queue (needs "Start Service" button).
  /// 2. Currently in service (needs "Complete Service" button).
  /// 3. Confirmed upcoming appointment (needs "Check In" button).
  ShopBooking? get nextEligibleCustomer {
    // 1. Any waiting in queue?
    final waiting = bookings.where((b) => b.queueStatus == QueueLifecycleStatus.waiting);
    if (waiting.isNotEmpty) {
      return waiting.first;
    }

    // 2. Any currently in service?
    final inService = bookings.where((b) => b.queueStatus == QueueLifecycleStatus.inService);
    if (inService.isNotEmpty) {
      return inService.first;
    }

    // 3. Any confirmed upcoming?
    final confirmed = bookings.where((b) =>
        b.bookingStatus == BookingLifecycleStatus.confirmed &&
        b.queueStatus == QueueLifecycleStatus.notCheckedIn);
    if (confirmed.isNotEmpty) {
      return confirmed.first;
    }

    return null;
  }

  /// Computed: Mathematical earnings summary based on currently completed bookings and active date filter.
  ShopEarningsSummary get earningsSummary => ShopEarningsSummary.fromBookings(
        bookings: bookings,
        feePerBookingPaise: platformFeePaise,
        reversePlatformFeeOnRefund: reversePlatformFeeOnRefund,
        dateFilter: earningsDateFilter,
        isMockData: isMockData,
      );

  /// Computed: Today's schedule slots combining bookings, blocked slots, and staff shifts.
  List<ShopScheduleSlot> get scheduleSlots {
    final shopTz = SchedulingTimezoneUtils.resolveShopTimezone(timezone);
    final nowLocal = SchedulingTimezoneUtils.toShopLocalTime(DateTime.now(), shopTz);
    final today = DateTime(nowLocal.year, nowLocal.month, nowLocal.day);

    // Dynamic slot list representing the schedule, including any custom emergency blocked slots
    final defaultSlotTimes = [
      DateTime(today.year, today.month, today.day, 15, 30),
      DateTime(today.year, today.month, today.day, 16, 0),
      DateTime(today.year, today.month, today.day, 16, 30),
      DateTime(today.year, today.month, today.day, 17, 0),
      DateTime(today.year, today.month, today.day, 17, 30),
      DateTime(today.year, today.month, today.day, 18, 0),
      DateTime(today.year, today.month, today.day, 18, 30),
      DateTime(today.year, today.month, today.day, 19, 0),
    ];

    final customBlockedTimes = <DateTime>[];
    for (final b in blockedSlots) {
      final bStartLocal = SchedulingTimezoneUtils.toShopLocalTime(b.startTime, shopTz);
      if (bStartLocal.year == today.year &&
          bStartLocal.month == today.month &&
          bStartLocal.day == today.day) {
        var t = DateTime(today.year, today.month, today.day, bStartLocal.hour, bStartLocal.minute);
        final bEndLocal = bStartLocal.add(Duration(minutes: b.durationMinutes));
        while (t.isBefore(bEndLocal)) {
          customBlockedTimes.add(t);
          t = t.add(const Duration(minutes: 30));
        }
      }
    }

    final slotTimes = <DateTime>{...defaultSlotTimes, ...customBlockedTimes}.toList()
      ..sort((a, b) => a.compareTo(b));

    return slotTimes.map((slotTime) {
      final hour = slotTime.hour > 12 ? slotTime.hour - 12 : (slotTime.hour == 0 ? 12 : slotTime.hour);
      final minute = slotTime.minute == 0 ? '00' : '${slotTime.minute}'.padLeft(2, '0');
      final amPm = slotTime.hour >= 12 ? 'PM' : 'AM';
      final displayTime = '${hour.toString().padLeft(2, '0')}:$minute $amPm';
      final slotEnd = slotTime.add(const Duration(minutes: 30));

      // Check if blocked on this exact calendar date and time interval in shop-local timezone
      final matchingBlocked = blockedSlots.where((b) {
        final bStartLocal = SchedulingTimezoneUtils.toShopLocalTime(b.startTime, shopTz);
        final bEndLocal = bStartLocal.add(Duration(minutes: b.durationMinutes));
        return bStartLocal.year == today.year &&
            bStartLocal.month == today.month &&
            bStartLocal.day == today.day &&
            slotTime.isBefore(bEndLocal) &&
            slotEnd.isAfter(bStartLocal);
      });
      if (matchingBlocked.isNotEmpty) {
        final block = matchingBlocked.first;
        return ShopScheduleSlot(
          startTime: slotTime,
          durationMinutes: block.durationMinutes,
          displayTime: displayTime,
          title: 'Blocked Period',
          subtitle: block.reason ?? 'Unavailable for booking',
          status: SlotAvailabilityStatus.blocked,
        );
      }

      // Check if an active booking matches this scheduled calendar date and time interval in the shop's timezone
      final matchingBooking = bookings.where((b) {
        if (b.bookingStatus == BookingLifecycleStatus.cancelled) return false;
        final bLocal = SchedulingTimezoneUtils.toShopLocalTime(b.scheduledTime, shopTz);
        final bEndLocal = bLocal.add(Duration(minutes: b.totalDurationMinutes));
        return bLocal.year == slotTime.year &&
            bLocal.month == slotTime.month &&
            bLocal.day == slotTime.day &&
            slotTime.isBefore(bEndLocal) &&
            slotEnd.isAfter(bLocal);
      });

      if (matchingBooking.isNotEmpty) {
        final b = matchingBooking.first;
        SlotAvailabilityStatus status;
        if (b.queueStatus == QueueLifecycleStatus.inService) {
          status = SlotAvailabilityStatus.inService;
        } else if (b.queueStatus == QueueLifecycleStatus.waiting) {
          status = SlotAvailabilityStatus.bookedWaiting;
        } else {
          status = SlotAvailabilityStatus.bookedScheduled;
        }

        return ShopScheduleSlot(
          startTime: slotTime,
          durationMinutes: b.serviceDurationMinutes,
          displayTime: displayTime,
          title: '${b.customerName} (${b.token})',
          subtitle: '${b.serviceName} • ${b.serviceDurationMinutes}m • ${b.stylistName}',
          status: status,
          customerName: b.customerName,
          stylistName: b.stylistName,
          bookingId: b.id,
          token: b.token,
        );
      }

      // Default: available slot
      return ShopScheduleSlot(
        startTime: slotTime,
        durationMinutes: 30,
        displayTime: displayTime,
        title: 'Available Slot',
        subtitle: 'Open for appointment or walk-in',
        status: SlotAvailabilityStatus.available,
      );
    }).toList();
  }

  ShopOwnerState copyWith({
    List<ShopBooking>? bookings,
    List<ShopStaffMember>? staffMembers,
    List<ShopServiceConfig>? serviceConfigs,
    List<BlockedTimeSlot>? blockedSlots,
    List<ShopScheduleOverride>? scheduleOverrides,
    int? platformFeePaise,
    bool? reversePlatformFeeOnRefund,
    EarningsDateFilter? earningsDateFilter,
    bool? isMockData,
    bool? isLoading,
    String? errorMessage,
    bool clearErrorMessage = false,
    String? activeShopId,
    String? activeShopName,
    String? activeShopAddress,
    String? activeShopRating,
    String? activeShopDescription,
    List<String>? activeShopAmenities,
    bool clearActiveShop = false,
    String? timezone,
    bool? timezoneConfirmed,
    bool? operatingHoursConfirmed,
    List<ShopOperatingHour>? weeklyOperatingHours,
  }) {
    return ShopOwnerState(
      bookings: bookings ?? this.bookings,
      staffMembers: staffMembers ?? this.staffMembers,
      serviceConfigs: serviceConfigs ?? this.serviceConfigs,
      blockedSlots: blockedSlots ?? this.blockedSlots,
      scheduleOverrides: scheduleOverrides ?? this.scheduleOverrides,
      platformFeePaise: platformFeePaise ?? this.platformFeePaise,
      reversePlatformFeeOnRefund:
          reversePlatformFeeOnRefund ?? this.reversePlatformFeeOnRefund,
      earningsDateFilter: earningsDateFilter ?? this.earningsDateFilter,
      isMockData: isMockData ?? this.isMockData,
      isLoading: isLoading ?? this.isLoading,
      errorMessage: clearErrorMessage ? null : (errorMessage ?? this.errorMessage),
      activeShopId: clearActiveShop ? null : (activeShopId ?? this.activeShopId),
      activeShopName: clearActiveShop ? null : (activeShopName ?? this.activeShopName),
      activeShopAddress: clearActiveShop ? null : (activeShopAddress ?? this.activeShopAddress),
      activeShopRating: activeShopRating ?? this.activeShopRating,
      activeShopDescription: clearActiveShop ? null : (activeShopDescription ?? this.activeShopDescription),
      activeShopAmenities: clearActiveShop ? const [] : (activeShopAmenities ?? this.activeShopAmenities),
      timezone: timezone ?? this.timezone,
      timezoneConfirmed: timezoneConfirmed ?? this.timezoneConfirmed,
      operatingHoursConfirmed: operatingHoursConfirmed ?? this.operatingHoursConfirmed,
      weeklyOperatingHours: weeklyOperatingHours ?? this.weeklyOperatingHours,
    );
  }
}

/// Riverpod Notifier for managing Shop Owner operational state.
class ShopOwnerNotifier extends Notifier<ShopOwnerState> {
  @override
  ShopOwnerState build() {
    final auth = ref.watch(authControllerProvider);
    final isLive = ref.watch(isSupabaseInitializedProvider);
    final client = ref.watch(supabaseClientProvider);

    if (isLive && client != null && auth.isAuthenticated && auth.userId != null) {
      final initial = _buildInitialState().copyWith(
        isLoading: true,
        isMockData: false,
        clearActiveShop: true,
        bookings: [],
      );
      Future.microtask(() => _loadLiveShopData(auth.userId!));
      return initial;
    }

    return _buildInitialState();
  }

  Future<void> _loadLiveShopData(String userId) async {
    final client = ref.read(supabaseClientProvider);
    if (client == null) return;

    try {
      final shopRows = await client
          .from('shops')
          .select('id, name, address, rating, timezone, timezone_confirmed, description, amenities, operating_hours_confirmed')
          .eq('owner_id', userId)
          .order('created_at', ascending: true)
          .limit(1);

      final List list = shopRows as List;
      if (list.isEmpty) {
        state = state.copyWith(
          isLoading: false,
          isMockData: false,
          clearActiveShop: true,
          bookings: [],
          errorMessage: 'No registered shop associated with this owner account.',
        );
        return;
      }

      final shopRow = list.first as Map<String, dynamic>;
      final shopId = shopRow['id'] as String;
      final shopName = shopRow['name'] as String;
      final shopAddress = shopRow['address'] as String?;
      final shopRating = shopRow['rating']?.toString() ?? '4.8';
      final shopTz = (shopRow['timezone'] as String?) ?? 'Asia/Kolkata';
      final shopTzConfirmed = (shopRow['timezone_confirmed'] as bool?) ?? false;
      final shopDescription = shopRow['description']?.toString();
      final rawAmenities = shopRow['amenities'];
      final List<String> shopAmenities = rawAmenities is List
          ? rawAmenities.map((e) => e.toString().trim()).where((e) => e.isNotEmpty).toList()
          : const [];
      final shopHoursConfirmed = (shopRow['operating_hours_confirmed'] as bool?) ?? false;

      final repository = ref.read(bookingRepositoryProvider);
      final bookings = await repository.getShopBookings(shopId: shopId);

      List<ShopScheduleOverride> overrides = [];
      try {
        final remoteDataSource = SupabaseBookingRemoteDataSource(client);
        final rawOverrides = await remoteDataSource.fetchShopScheduleOverrides(shopId: shopId);
        overrides = rawOverrides
            .map((m) => ShopScheduleOverride.fromMap(m))
            .toList()
          ..sort((a, b) => a.overrideDate.compareTo(b.overrideDate));
      } catch (_) {
        // Fallback gracefully if overrides table query encounters an issue
      }

      List<ShopOperatingHour> weeklyHours = [];
      try {
        final rawHours = await client
            .from('shop_operating_hours')
            .select('shop_id, day_of_week, opening_time, closing_time, is_closed')
            .eq('shop_id', shopId)
            .order('day_of_week', ascending: true);
        weeklyHours = (rawHours as List)
            .map((m) => ShopOperatingHour.fromMap(m as Map<String, dynamic>))
            .toList();
      } catch (_) {
        // Fallback gracefully if hours query encounters an issue
      }

      state = state.copyWith(
        bookings: bookings,
        scheduleOverrides: overrides,
        weeklyOperatingHours: weeklyHours,
        operatingHoursConfirmed: shopHoursConfirmed,
        activeShopId: shopId,
        activeShopName: shopName,
        activeShopAddress: shopAddress,
        activeShopRating: shopRating,
        activeShopDescription: shopDescription,
        activeShopAmenities: shopAmenities,
        timezone: shopTz,
        timezoneConfirmed: shopTzConfirmed,
        isLoading: false,
        isMockData: false,
        errorMessage: null,
      );
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: e is Failure ? e.message : 'Failed to load shop data: $e',
      );
    }
  }

  /// Refreshes live shop operational data and bookings.
  Future<void> refresh() async {
    final auth = ref.read(authControllerProvider);
    if (auth.userId != null) {
      state = state.copyWith(isLoading: true, errorMessage: null);
      await _loadLiveShopData(auth.userId!);
    }
  }

  /// Explicitly confirms the shop's authoritative IANA timezone.
  Future<void> confirmShopTimezone(String newTimezone) async {
    final client = ref.read(supabaseClientProvider);
    final shopId = state.activeShopId;
    if (shopId == null) return;

    final trimmed = newTimezone.trim();
    if (!SchedulingTimezoneUtils.isValidIanaTimezone(trimmed)) {
      throw const FormatException('Invalid IANA timezone identifier');
    }

    if (client != null && !state.isMockData) {
      await client.rpc('confirm_shop_timezone', params: {
        'p_shop_id': shopId,
        'p_timezone': trimmed,
      });
    }

    state = state.copyWith(
      timezone: trimmed,
      timezoneConfirmed: true,
    );
  }

  /// Configures a shop staff or equipment resource with safe deactivation guards.
  Future<void> configureResource({
    String? resourceId,
    required String name,
    String resourceType = 'stylist',
    bool isActive = true,
  }) async {
    final client = ref.read(supabaseClientProvider);
    final shopId = state.activeShopId;
    if (shopId == null) return;

    if (client != null && !state.isMockData) {
      await client.rpc('configure_shop_resource', params: {
        'p_shop_id': shopId,
        'p_resource_id': resourceId,
        'p_name': name.trim(),
        'p_resource_type': resourceType,
        'p_is_active': isActive,
      });
    }
  }

  /// Configures catalog service qualifications for a resource.
  Future<void> setResourceServices({
    required String resourceId,
    required List<String> serviceIds,
  }) async {
    final client = ref.read(supabaseClientProvider);
    final shopId = state.activeShopId;
    if (shopId == null) return;

    if (client != null && !state.isMockData) {
      await client.rpc('set_shop_resource_services', params: {
        'p_shop_id': shopId,
        'p_resource_id': resourceId,
        'p_service_ids': serviceIds,
      });
    }
  }

  /// Updates the shop's storefront profile details (name, address, description, amenities).
  Future<void> updateStorefrontProfile({
    required String name,
    required String address,
    String? description,
    List<String>? amenities,
  }) async {
    final client = ref.read(supabaseClientProvider);
    final shopId = state.activeShopId;
    if (shopId == null) return;

    final cleanName = name.trim();
    final cleanAddress = address.trim();
    final cleanDesc = description?.trim().isEmpty == true ? null : description?.trim();
    final cleanAmenities = amenities ?? const <String>[];

    if (client != null && !state.isMockData) {
      await client.rpc('update_shop_storefront_profile', params: {
        'p_shop_id': shopId,
        'p_name': cleanName,
        'p_address': cleanAddress,
        'p_description': cleanDesc,
        'p_amenities': cleanAmenities,
      });
    }

    state = state.copyWith(
      activeShopName: cleanName,
      activeShopAddress: cleanAddress,
      activeShopDescription: cleanDesc,
      activeShopAmenities: cleanAmenities,
    );
  }

  /// Configures and confirms weekly recurring operating hours in shop-local time.
  Future<void> setOperatingHours(List<Map<String, dynamic>> hours) async {
    if (hours.length != 7) {
      throw ArgumentError('Operating hours payload must contain exactly 7 days.');
    }

    final client = ref.read(supabaseClientProvider);
    final shopId = state.activeShopId;
    if (shopId == null) return;

    if (client != null && !state.isMockData) {
      await client.rpc('set_shop_operating_hours', params: {
        'p_shop_id': shopId,
        'p_hours': hours,
      });
    }

    final updatedHours = hours.map((m) => ShopOperatingHour.fromMap(m)).toList()
      ..sort((a, b) => a.dayOfWeek.compareTo(b.dayOfWeek));

    state = state.copyWith(
      weeklyOperatingHours: updatedHours,
      operatingHoursConfirmed: true,
    );
  }

  /// Configures weekly recurring staff shift windows in shop-local time.
  Future<void> setResourceShifts({
    required String resourceId,
    required List<Map<String, dynamic>> shifts,
  }) async {
    final client = ref.read(supabaseClientProvider);
    final shopId = state.activeShopId;
    if (shopId == null) return;

    if (client != null && !state.isMockData) {
      await client.rpc('set_shop_resource_shifts', params: {
        'p_shop_id': shopId,
        'p_resource_id': resourceId,
        'p_shifts': shifts,
      });
    }
  }

  /// Reloads schedule overrides from the remote database using the active shop ID.
  Future<void> loadScheduleOverrides() async {
    if (state.isMockData || state.activeShopId == null) return;
    final client = ref.read(supabaseClientProvider);
    if (client == null) return;

    try {
      final remoteDataSource = SupabaseBookingRemoteDataSource(client);
      final rawOverrides = await remoteDataSource.fetchShopScheduleOverrides(shopId: state.activeShopId!);
      final overrides = rawOverrides
          .map((m) => ShopScheduleOverride.fromMap(m))
          .toList()
        ..sort((a, b) => a.overrideDate.compareTo(b.overrideDate));
      state = state.copyWith(scheduleOverrides: overrides, clearErrorMessage: true);
    } catch (e) {
      state = state.copyWith(
        errorMessage: e is Failure ? e.message : 'Failed to load schedule overrides: $e',
      );
    }
  }

  static int _compareTimeStrings(String a, String b) {
    final partsA = a.split(':');
    final partsB = b.split(':');
    final hourA = int.tryParse(partsA[0]) ?? 0;
    final minA = partsA.length > 1 ? (int.tryParse(partsA[1]) ?? 0) : 0;
    final hourB = int.tryParse(partsB[0]) ?? 0;
    final minB = partsB.length > 1 ? (int.tryParse(partsB[1]) ?? 0) : 0;
    if (hourA != hourB) return hourA.compareTo(hourB);
    return minA.compareTo(minB);
  }

  /// Sets a schedule override for full-day closure, holiday, or special shift hours.
  Future<bool> setScheduleOverride({
    required DateTime overrideDate,
    bool isClosed = true,
    String? reason,
    String? openTime,
    String? closeTime,
    String? resourceId,
  }) async {
    // Prevent invalid special hours
    if (!isClosed) {
      if (openTime == null || closeTime == null || openTime.trim().isEmpty || closeTime.trim().isEmpty) {
        state = state.copyWith(errorMessage: 'Special hours require both opening and closing times.');
        return false;
      }
      if (_compareTimeStrings(openTime, closeTime) >= 0) {
        state = state.copyWith(errorMessage: 'Opening time must be strictly before closing time.');
        return false;
      }
    }

    final dateStr = '${overrideDate.year.toString().padLeft(4, '0')}-${overrideDate.month.toString().padLeft(2, '0')}-${overrideDate.day.toString().padLeft(2, '0')}';
    final client = ref.read(supabaseClientProvider);

    if (client != null && !state.isMockData) {
      final shopId = state.activeShopId;
      if (shopId == null) {
        state = state.copyWith(errorMessage: 'Active shop not found.');
        return false;
      }

      try {
        state = state.copyWith(isLoading: true, clearErrorMessage: true);
        await client.rpc('set_shop_schedule_override', params: {
          'p_shop_id': shopId,
          'p_override_date': dateStr,
          'p_is_closed': isClosed,
          'p_opening_time': openTime,
          'p_closing_time': closeTime,
          'p_reason': reason,
        });

        final newOverride = ShopScheduleOverride(
          overrideDate: DateTime(overrideDate.year, overrideDate.month, overrideDate.day),
          isClosed: isClosed,
          openingTime: ShopScheduleOverride.normalizeTime(openTime),
          closingTime: ShopScheduleOverride.normalizeTime(closeTime),
          reason: reason,
        );

        final updatedList = List<ShopScheduleOverride>.from(state.scheduleOverrides);
        final idx = updatedList.indexWhere((o) =>
            o.overrideDate.year == overrideDate.year &&
            o.overrideDate.month == overrideDate.month &&
            o.overrideDate.day == overrideDate.day);
        if (idx != -1) {
          updatedList[idx] = newOverride;
        } else {
          updatedList.add(newOverride);
        }

        state = state.copyWith(
          scheduleOverrides: updatedList,
          isLoading: false,
          clearErrorMessage: true,
        );
        return true;
      } catch (e) {
        state = state.copyWith(
          isLoading: false,
          errorMessage: e is Failure ? e.message : 'Failed to set schedule override: $e',
        );
        return false;
      }
    } else {
      // In mock mode, update in-memory state without contacting Supabase
      final newOverride = ShopScheduleOverride(
        overrideDate: DateTime(overrideDate.year, overrideDate.month, overrideDate.day),
        isClosed: isClosed,
        openingTime: ShopScheduleOverride.normalizeTime(openTime),
        closingTime: ShopScheduleOverride.normalizeTime(closeTime),
        reason: reason,
      );

      final updatedList = List<ShopScheduleOverride>.from(state.scheduleOverrides);
      final idx = updatedList.indexWhere((o) =>
          o.overrideDate.year == overrideDate.year &&
          o.overrideDate.month == overrideDate.month &&
          o.overrideDate.day == overrideDate.day);
      if (idx != -1) {
        updatedList[idx] = newOverride;
      } else {
        updatedList.add(newOverride);
      }

      state = state.copyWith(scheduleOverrides: updatedList, clearErrorMessage: true);
      return true;
    }
  }

  /// Deletes a previously configured schedule override.
  Future<bool> deleteScheduleOverride({
    required DateTime overrideDate,
    String? resourceId,
  }) async {
    final dateStr = '${overrideDate.year.toString().padLeft(4, '0')}-${overrideDate.month.toString().padLeft(2, '0')}-${overrideDate.day.toString().padLeft(2, '0')}';
    final client = ref.read(supabaseClientProvider);

    if (client != null && !state.isMockData) {
      final shopId = state.activeShopId;
      if (shopId == null) {
        state = state.copyWith(errorMessage: 'Active shop not found.');
        return false;
      }

      try {
        state = state.copyWith(isLoading: true, clearErrorMessage: true);
        await client.rpc('delete_shop_schedule_override', params: {
          'p_shop_id': shopId,
          'p_override_date': dateStr,
        });

        final updatedList = state.scheduleOverrides.where((o) => !(
            o.overrideDate.year == overrideDate.year &&
            o.overrideDate.month == overrideDate.month &&
            o.overrideDate.day == overrideDate.day
        )).toList();

        state = state.copyWith(
          scheduleOverrides: updatedList,
          isLoading: false,
          clearErrorMessage: true,
        );
        return true;
      } catch (e) {
        state = state.copyWith(
          isLoading: false,
          errorMessage: e is Failure ? e.message : 'Failed to delete schedule override: $e',
        );
        return false;
      }
    } else {
      // In mock mode, update in-memory state without contacting Supabase
      final updatedList = state.scheduleOverrides.where((o) => !(
          o.overrideDate.year == overrideDate.year &&
          o.overrideDate.month == overrideDate.month &&
          o.overrideDate.day == overrideDate.day
      )).toList();

      state = state.copyWith(scheduleOverrides: updatedList, clearErrorMessage: true);
      return true;
    }
  }

  static ShopOwnerState _buildInitialState() {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    // Initial 8 completed bookings today totaling exactly ₹4,200 (420,000 paise).
    // Platform fee for 8 completed = 8 * ₹8 = ₹64 (6,400 paise).
    // Net shop amount = ₹4,136.
    final completedBookings = [
      ShopBooking(
        id: 'comp-1',
        token: '#Q-01',
        customerName: 'Sunil Nair',
        customerPhone: '+91 98765 11001',
        serviceName: 'Haircut',
        serviceDurationMinutes: 30,
        stylistName: 'Amit K.',
        scheduledTime: DateTime(today.year, today.month, today.day, 10, 0),
        bookingStatus: BookingLifecycleStatus.completed,
        queueStatus: QueueLifecycleStatus.completed,
        checkInTime: DateTime(today.year, today.month, today.day, 9, 55),
        serviceStartTime: DateTime(today.year, today.month, today.day, 10, 5),
        serviceEndTime: DateTime(today.year, today.month, today.day, 10, 35),
        originalPricePaise: 35000,
        finalPricePaise: 35000,
        paymentMethod: PaymentCollectionMethod.directToShop,
        paymentStatus: PaymentSettlementStatus.collected,
        collectedPaise: 35000,
      ),
      ShopBooking(
        id: 'comp-2',
        token: '#Q-02',
        customerName: 'Priya Sharma',
        customerPhone: '+91 98765 11002',
        serviceName: 'Haircut & Styling + Detan Glow Pack',
        serviceDurationMinutes: 45,
        stylistName: 'Rahul S.',
        scheduledTime: DateTime(today.year, today.month, today.day, 10, 45),
        bookingStatus: BookingLifecycleStatus.completed,
        queueStatus: QueueLifecycleStatus.completed,
        checkInTime: DateTime(today.year, today.month, today.day, 10, 40),
        serviceStartTime: DateTime(today.year, today.month, today.day, 10, 48),
        serviceEndTime: DateTime(today.year, today.month, today.day, 11, 30),
        originalPricePaise: 60000,
        finalPricePaise: 60000,
        paymentMethod: PaymentCollectionMethod.glamQCollected,
        paymentStatus: PaymentSettlementStatus.collected,
        collectedPaise: 60000,
        items: const [
          BookingServiceItem(
            serviceId: 'srv-6',
            serviceName: 'Haircut & Styling',
            pricePaise: 40000,
            durationMinutes: 30,
            category: 'Hair',
          ),
          BookingServiceItem(
            serviceId: 'srv-7',
            serviceName: 'Detan Glow Pack',
            pricePaise: 20000,
            durationMinutes: 15,
            category: 'Skin',
          ),
        ],
      ),
      ShopBooking(
        id: 'comp-3',
        token: '#Q-03',
        customerName: 'Rajesh Gupta',
        customerPhone: '+91 98765 11003',
        serviceName: 'Haircut',
        serviceDurationMinutes: 30,
        stylistName: 'Amit K.',
        scheduledTime: DateTime(today.year, today.month, today.day, 11, 30),
        bookingStatus: BookingLifecycleStatus.completed,
        queueStatus: QueueLifecycleStatus.completed,
        serviceEndTime: DateTime(today.year, today.month, today.day, 12, 0),
        originalPricePaise: 35000,
        finalPricePaise: 35000,
        paymentMethod: PaymentCollectionMethod.directToShop,
        paymentStatus: PaymentSettlementStatus.collected,
        collectedPaise: 35000,
      ),
      ShopBooking(
        id: 'comp-4',
        token: '#Q-04',
        customerName: 'David Wilson',
        customerPhone: '+91 98765 11004',
        serviceName: 'Beard Trim & Clean Shave',
        serviceDurationMinutes: 20,
        stylistName: 'Rahul S.',
        scheduledTime: DateTime(today.year, today.month, today.day, 12, 15),
        bookingStatus: BookingLifecycleStatus.completed,
        queueStatus: QueueLifecycleStatus.completed,
        serviceEndTime: DateTime(today.year, today.month, today.day, 12, 35),
        originalPricePaise: 25000,
        finalPricePaise: 25000,
        paymentMethod: PaymentCollectionMethod.glamQCollected,
        paymentStatus: PaymentSettlementStatus.collected,
        collectedPaise: 25000,
      ),
      ShopBooking(
        id: 'comp-5',
        token: '#Q-05',
        customerName: 'Arjun Das',
        customerPhone: '+91 98765 11005',
        serviceName: 'Haircut + Beard Sculpting',
        serviceDurationMinutes: 45,
        stylistName: 'Rahul S.',
        scheduledTime: DateTime(today.year, today.month, today.day, 13, 0),
        bookingStatus: BookingLifecycleStatus.completed,
        queueStatus: QueueLifecycleStatus.completed,
        serviceEndTime: DateTime(today.year, today.month, today.day, 13, 45),
        originalPricePaise: 65000,
        finalPricePaise: 65000,
        paymentMethod: PaymentCollectionMethod.directToShop,
        paymentStatus: PaymentSettlementStatus.collected,
        collectedPaise: 65000,
        items: const [
          BookingServiceItem(
            serviceId: 'srv-1',
            serviceName: 'Haircut',
            pricePaise: 35000,
            durationMinutes: 30,
            category: 'Hair',
          ),
          BookingServiceItem(
            serviceId: 'srv-2',
            serviceName: 'Beard Sculpting',
            pricePaise: 30000,
            durationMinutes: 15,
            category: 'Beard',
          ),
        ],
      ),
      ShopBooking(
        id: 'comp-6',
        token: '#Q-06',
        customerName: 'Karthik Rao',
        customerPhone: '+91 98765 11006',
        serviceName: 'Haircut',
        serviceDurationMinutes: 30,
        stylistName: 'Amit K.',
        scheduledTime: DateTime(today.year, today.month, today.day, 14, 0),
        bookingStatus: BookingLifecycleStatus.completed,
        queueStatus: QueueLifecycleStatus.completed,
        serviceEndTime: DateTime(today.year, today.month, today.day, 14, 30),
        originalPricePaise: 35000,
        finalPricePaise: 35000,
        paymentMethod: PaymentCollectionMethod.directToShop,
        paymentStatus: PaymentSettlementStatus.collected,
        collectedPaise: 35000,
      ),
      ShopBooking(
        id: 'comp-7',
        token: '#Q-07',
        customerName: 'Manish Malhotra',
        customerPhone: '+91 98765 11007',
        serviceName: 'Facial & Beard Grooming',
        serviceDurationMinutes: 60,
        stylistName: 'Rahul S.',
        scheduledTime: DateTime(today.year, today.month, today.day, 14, 45),
        bookingStatus: BookingLifecycleStatus.completed,
        queueStatus: QueueLifecycleStatus.completed,
        serviceEndTime: DateTime(today.year, today.month, today.day, 15, 45),
        originalPricePaise: 100000,
        finalPricePaise: 100000,
        paymentMethod: PaymentCollectionMethod.glamQCollected,
        paymentStatus: PaymentSettlementStatus.collected,
        collectedPaise: 100000,
        items: const [
          BookingServiceItem(
            serviceId: 'srv-5',
            serviceName: 'Facial Express',
            pricePaise: 65000,
            durationMinutes: 40,
            category: 'Grooming',
          ),
          BookingServiceItem(
            serviceId: 'srv-2',
            serviceName: 'Beard Grooming',
            pricePaise: 35000,
            durationMinutes: 20,
            category: 'Beard',
          ),
        ],
      ),
      ShopBooking(
        id: 'comp-8',
        token: '#Q-08',
        customerName: 'Deepak Patel',
        customerPhone: '+91 98765 11008',
        serviceName: 'Haircut & Styling',
        serviceDurationMinutes: 45,
        stylistName: 'Amit K.',
        scheduledTime: DateTime(today.year, today.month, today.day, 15, 30),
        bookingStatus: BookingLifecycleStatus.completed,
        queueStatus: QueueLifecycleStatus.completed,
        serviceEndTime: DateTime(today.year, today.month, today.day, 16, 15),
        originalPricePaise: 65000,
        finalPricePaise: 65000,
        paymentMethod: PaymentCollectionMethod.directToShop,
        paymentStatus: PaymentSettlementStatus.collected,
        collectedPaise: 65000,
      ),
    ];

    // Total paise: 35000 + 60000 + 35000 + 25000 + 65000 + 35000 + 100000 + 65000 = 420,000 paise = ₹4,200. Exactly matches!

    // 1 Active in service (multi-service: 2 items)
    final inServiceBooking = ShopBooking(
      id: 'active-1',
      token: '#Q-11',
      customerName: 'Kunal Mehra',
      customerPhone: '+91 98765 22001',
      serviceName: 'Haircut & Head Massage',
      serviceDurationMinutes: 45,
      stylistName: 'Rahul S.',
      scheduledTime: DateTime(today.year, today.month, today.day, 16, 0),
      approvedAt: now.subtract(const Duration(hours: 3)),
      bookingStatus: BookingLifecycleStatus.confirmed,
      queueStatus: QueueLifecycleStatus.inService,
      checkInTime: DateTime(today.year, today.month, today.day, 15, 55),
      serviceStartTime: DateTime(today.year, today.month, today.day, 16, 5),
      originalPricePaise: 75000,
      finalPricePaise: 75000,
      paymentMethod: PaymentCollectionMethod.directToShop,
      paymentStatus: PaymentSettlementStatus.pending,
      items: const [
        BookingServiceItem(
          serviceId: 'srv-1',
          serviceName: 'Haircut',
          pricePaise: 45000,
          durationMinutes: 30,
          category: 'Hair',
        ),
        BookingServiceItem(
          serviceId: 'srv-4',
          serviceName: 'Head Massage',
          pricePaise: 30000,
          durationMinutes: 15,
          category: 'Combo',
        ),
      ],
    );

    // Confirmed upcoming / waiting bookings (conf-1 is multi-service)
    final upcomingBookings = [
      ShopBooking(
        id: 'conf-1',
        token: '#Q-14',
        customerName: 'Jerry',
        customerPhone: '+91 98765 33001',
        serviceName: 'Haircut + Beard Sculpting',
        serviceDurationMinutes: 45,
        stylistName: 'Rahul S.',
        scheduledTime: now.add(const Duration(minutes: 30)),
        approvedAt: now.subtract(const Duration(hours: 2)),
        bookingStatus: BookingLifecycleStatus.confirmed,
        queueStatus: QueueLifecycleStatus.waiting,
        checkInTime: now.subtract(const Duration(minutes: 10)),
        originalPricePaise: 65000,
        finalPricePaise: 65000,
        paymentMethod: PaymentCollectionMethod.directToShop,
        items: const [
          BookingServiceItem(
            serviceId: 'srv-1',
            serviceName: 'Haircut',
            pricePaise: 35000,
            durationMinutes: 30,
            category: 'Hair',
          ),
          BookingServiceItem(
            serviceId: 'srv-2',
            serviceName: 'Beard Sculpting',
            pricePaise: 30000,
            durationMinutes: 15,
            category: 'Beard',
          ),
        ],
      ),
      ShopBooking(
        id: 'conf-2',
        token: '#Q-15',
        customerName: 'Aman Verma',
        customerPhone: '+91 98765 33002',
        serviceName: 'Haircut & Styling',
        serviceDurationMinutes: 40,
        stylistName: 'Amit K.',
        scheduledTime: now.add(const Duration(minutes: 50)),
        approvedAt: now.subtract(const Duration(hours: 2)),
        bookingStatus: BookingLifecycleStatus.confirmed,
        queueStatus: QueueLifecycleStatus.waiting,
        checkInTime: now.subtract(const Duration(minutes: 5)),
        originalPricePaise: 45000,
        finalPricePaise: 45000,
        paymentMethod: PaymentCollectionMethod.glamQCollected,
      ),
      ShopBooking(
        id: 'conf-3',
        token: '#Q-16',
        customerName: 'Vikram Joshi',
        customerPhone: '+91 98765 33003',
        serviceName: 'Beard Trim & Clean Shave',
        serviceDurationMinutes: 20,
        stylistName: 'Rahul S.',
        scheduledTime: now.add(const Duration(hours: 2)),
        approvedAt: now.subtract(const Duration(hours: 1)),
        bookingStatus: BookingLifecycleStatus.confirmed,
        queueStatus: QueueLifecycleStatus.notCheckedIn,
        originalPricePaise: 30000,
        finalPricePaise: 30000,
        paymentMethod: PaymentCollectionMethod.directToShop,
      ),
    ];

    // 1 Pending approval booking
    final pendingBooking = ShopBooking(
      id: 'pend-1',
      token: 'Slot Request',
      customerName: 'Rohan Sen',
      customerPhone: '+91 98765 44001',
      serviceName: 'Facial & Beard Grooming',
      serviceDurationMinutes: 60,
      stylistName: 'Any Stylist',
      scheduledTime: now.add(const Duration(hours: 3)),
      bookingStatus: BookingLifecycleStatus.pending,
      queueStatus: QueueLifecycleStatus.notCheckedIn,
      originalPricePaise: 120000,
      finalPricePaise: 120000,
      paymentMethod: PaymentCollectionMethod.glamQCollected,
    );

    // 1 Cancelled booking (customer cancellation post confirmation: ₹2 cancellation fee, ₹0 platform fee)
    final cancelledBooking = ShopBooking(
      id: 'canc-1',
      token: '#Q-09',
      customerName: 'Sameer Khan',
      customerPhone: '+91 98765 55001',
      serviceName: 'Haircut',
      serviceDurationMinutes: 30,
      stylistName: 'Amit K.',
      scheduledTime: DateTime(today.year, today.month, today.day, 12, 0),
      approvedAt: DateTime(today.year, today.month, today.day, 10, 0),
      bookingStatus: BookingLifecycleStatus.cancelled,
      queueStatus: QueueLifecycleStatus.cancelled,
      cancellationReason: 'Customer requested cancellation after slot confirmation',
      originalPricePaise: 35000,
      finalPricePaise: 35000,
      paymentMethod: PaymentCollectionMethod.directToShop,
      cancelledBy: BookingCancellationParty.customer,
      cancellationFeeEligible: true,
      cancellationFeePaise: 0,
    );

    final staff = [
      const ShopStaffMember(
        id: 'staff-1',
        name: 'Rahul S.',
        role: 'Senior Stylist',
        isOnDuty: true,
      ),
      const ShopStaffMember(
        id: 'staff-2',
        name: 'Amit K.',
        role: 'Barber Specialist',
        isOnDuty: true,
      ),
      const ShopStaffMember(
        id: 'staff-3',
        name: 'Vikram P.',
        role: 'Stylist',
        isOnDuty: false,
      ),
    ];

    final services = [
      const ShopServiceConfig(
        id: 'srv-1',
        name: 'Haircut',
        durationMinutes: 30,
        pricePaise: 35000,
        category: 'Hair',
      ),
      const ShopServiceConfig(
        id: 'srv-2',
        name: 'Beard Trim & Clean Shave',
        durationMinutes: 20,
        pricePaise: 30000,
        category: 'Beard',
      ),
      const ShopServiceConfig(
        id: 'srv-3',
        name: 'Haircut + Beard Sculpting',
        durationMinutes: 45,
        pricePaise: 65000,
        category: 'Combo',
      ),
      const ShopServiceConfig(
        id: 'srv-4',
        name: 'Haircut & Head Massage',
        durationMinutes: 45,
        pricePaise: 75000,
        category: 'Combo',
      ),
      const ShopServiceConfig(
        id: 'srv-5',
        name: 'Facial & Beard Grooming',
        durationMinutes: 60,
        pricePaise: 120000,
        category: 'Grooming',
      ),
      const ShopServiceConfig(
        id: 'srv-6',
        name: 'Haircut & Styling',
        durationMinutes: 40,
        pricePaise: 45000,
        category: 'Hair',
      ),
      const ShopServiceConfig(
        id: 'srv-7',
        name: 'Shave & Detan',
        durationMinutes: 25,
        pricePaise: 35000,
        category: 'Skin',
      ),
      const ShopServiceConfig(
        id: 'srv-8',
        name: 'Premium Hair Spa',
        durationMinutes: 60,
        pricePaise: 150000,
        category: 'Treatment',
      ),
    ];

    return ShopOwnerState(
      bookings: [
        ...completedBookings,
        inServiceBooking,
        ...upcomingBookings,
        pendingBooking,
        cancelledBooking,
      ],
      staffMembers: staff,
      serviceConfigs: services,
      blockedSlots: [],
      scheduleOverrides: [
        ShopScheduleOverride(
          overrideDate: today.add(const Duration(days: 4)),
          isClosed: true,
          reason: 'Deep Cleaning & Sanitation',
        ),
        ShopScheduleOverride(
          overrideDate: today.add(const Duration(days: 7)),
          isClosed: false,
          openingTime: '10:00',
          closingTime: '17:00',
          reason: 'Special Weekend Hours',
        ),
      ],
      platformFeePaise: (AppConstants.initialPlatformFee * 100).round(), // 800 paise = ₹8
      activeShopId: 'shop-1',
      activeShopName: 'Urban Gents Barber',
      activeShopAddress: '124, 100ft Road, Indiranagar, Bengaluru, KA 560038',
      activeShopRating: '4.8',
    );
  }

  /// Check in customer when they arrive at the shop.
  Future<bool> checkInCustomer(String bookingId) async {
    if (state.isLoading) return false;

    final index = state.bookings.indexWhere((b) => b.id == bookingId);
    if (index == -1) {
      state = state.copyWith(errorMessage: 'Booking not found.');
      return false;
    }

    final booking = state.bookings[index];
    if (!booking.canCheckIn) {
      state = state.copyWith(errorMessage: 'Booking cannot be checked in in its current state.');
      return false;
    }

    if (!state.isMockData) {
      state = state.copyWith(isLoading: true, errorMessage: null);
      try {
        final repository = ref.read(bookingRepositoryProvider);
        final updated = await repository.checkInCustomer(bookingId);
        final updatedList = List<ShopBooking>.from(state.bookings);
        updatedList[index] = updated;
        state = state.copyWith(bookings: updatedList, isLoading: false);
        return true;
      } catch (e) {
        state = state.copyWith(
          isLoading: false,
          errorMessage: e is Failure ? e.message : 'Failed to check in customer: $e',
        );
        return false;
      }
    } else {
      final updated = booking.copyWith(
        queueStatus: QueueLifecycleStatus.waiting,
        checkInTime: DateTime.now(),
      );

      final updatedList = List<ShopBooking>.from(state.bookings);
      updatedList[index] = updated;
      state = state.copyWith(bookings: updatedList);
      return true;
    }
  }

  /// Start service for an arrived customer in queue.
  Future<bool> startService(String bookingId) async {
    if (state.isLoading) return false;

    final index = state.bookings.indexWhere((b) => b.id == bookingId);
    if (index == -1) {
      state = state.copyWith(errorMessage: 'Booking not found.');
      return false;
    }

    final booking = state.bookings[index];
    if (!booking.canStartService) {
      state = state.copyWith(errorMessage: 'Service cannot be started (customer must be in waiting queue).');
      return false;
    }

    if (!state.isMockData) {
      state = state.copyWith(isLoading: true, errorMessage: null);
      try {
        final repository = ref.read(bookingRepositoryProvider);
        final updated = await repository.startService(bookingId);
        final updatedList = List<ShopBooking>.from(state.bookings);
        updatedList[index] = updated;
        state = state.copyWith(bookings: updatedList, isLoading: false);
        return true;
      } catch (e) {
        state = state.copyWith(
          isLoading: false,
          errorMessage: e is Failure ? e.message : 'Failed to start service: $e',
        );
        return false;
      }
    } else {
      final updated = booking.copyWith(
        queueStatus: QueueLifecycleStatus.inService,
        serviceStartTime: DateTime.now(),
      );

      final updatedList = List<ShopBooking>.from(state.bookings);
      updatedList[index] = updated;
      state = state.copyWith(bookings: updatedList);
      return true;
    }
  }

  /// Complete service for a customer currently in service.
  ///
  /// Prevents duplicate completions.
  /// Updates financial records and marks payment collected for directToShop.
  Future<bool> completeService(String bookingId) async {
    if (state.isLoading) return false;

    final index = state.bookings.indexWhere((b) => b.id == bookingId);
    if (index == -1) {
      state = state.copyWith(errorMessage: 'Booking not found.');
      return false;
    }

    final booking = state.bookings[index];
    if (!booking.canCompleteService) {
      state = state.copyWith(errorMessage: 'Service cannot be completed (booking is not currently in service).');
      return false;
    }

    if (!state.isMockData) {
      state = state.copyWith(isLoading: true, errorMessage: null);
      try {
        final repository = ref.read(bookingRepositoryProvider);
        final updated = await repository.completeService(bookingId);
        final updatedList = List<ShopBooking>.from(state.bookings);
        updatedList[index] = updated;
        state = state.copyWith(bookings: updatedList, isLoading: false);
        return true;
      } catch (e) {
        state = state.copyWith(
          isLoading: false,
          errorMessage: e is Failure ? e.message : 'Failed to complete service: $e',
        );
        return false;
      }
    } else {
      final isDirectPending = booking.paymentMethod == PaymentCollectionMethod.directToShop &&
          booking.paymentStatus == PaymentSettlementStatus.pending;

      final updated = booking.copyWith(
        bookingStatus: BookingLifecycleStatus.completed,
        queueStatus: QueueLifecycleStatus.completed,
        serviceEndTime: DateTime.now(),
        platformFeePaise: booking.platformFeePaise > 0
            ? booking.platformFeePaise
            : (state.isMockData ? state.platformFeePaise : 0),
        paymentStatus: isDirectPending ? PaymentSettlementStatus.collected : booking.paymentStatus,
        collectedPaise: isDirectPending ? booking.finalPricePaise : booking.collectedPaise,
      );

      final updatedList = List<ShopBooking>.from(state.bookings);
      updatedList[index] = updated;
      state = state.copyWith(bookings: updatedList);
      return true;
    }
  }

  /// Accept a pending booking request.
  Future<bool> acceptBooking(String bookingId) async {
    if (state.isLoading) return false;

    final index = state.bookings.indexWhere((b) => b.id == bookingId);
    if (index == -1) {
      state = state.copyWith(errorMessage: 'Booking not found.');
      return false;
    }

    final booking = state.bookings[index];
    if (!booking.canAccept) {
      state = state.copyWith(errorMessage: 'Booking cannot be accepted in its current state.');
      return false;
    }

    if (!state.isMockData) {
      state = state.copyWith(isLoading: true, errorMessage: null);
      try {
        final repository = ref.read(bookingRepositoryProvider);
        final updated = await repository.acceptBooking(bookingId);
        final updatedList = List<ShopBooking>.from(state.bookings);
        updatedList[index] = updated;
        state = state.copyWith(bookings: updatedList, isLoading: false);
        return true;
      } catch (e) {
        state = state.copyWith(
          isLoading: false,
          errorMessage: e is Failure ? e.message : 'Failed to accept booking: $e',
        );
        return false;
      }
    } else {
      final updated = booking.copyWith(
        bookingStatus: BookingLifecycleStatus.confirmed,
        approvedAt: DateTime.now(),
        queueStatus: QueueLifecycleStatus.notCheckedIn,
        token: '#Q-${(state.bookings.length + 1).toString().padLeft(2, '0')}',
      );

      final updatedList = List<ShopBooking>.from(state.bookings);
      updatedList[index] = updated;
      state = state.copyWith(bookings: updatedList);
      return true;
    }
  }

  /// Cancel an eligible booking with an optional reason.
  ///
  /// Cancellation Fee Rules:
  /// - A customer cancellation before shop confirmation incurs ₹0.
  /// - A customer cancellation after shop confirmation incurs a ₹2 cancellation fee.
  /// - A shop-initiated cancellation incurs ₹0 customer cancellation fee.
  /// - Cancelled bookings strictly incur ₹0 platform fee.
  Future<bool> cancelBooking(
    String bookingId, {
    String? reason,
    BookingCancellationParty cancelledBy = BookingCancellationParty.shopOwner,
  }) async {
    if (state.isLoading) return false;

    final index = state.bookings.indexWhere((b) => b.id == bookingId);
    if (index == -1) {
      state = state.copyWith(errorMessage: 'Booking not found.');
      return false;
    }

    final booking = state.bookings[index];
    if (!booking.canCancel) {
      state = state.copyWith(errorMessage: 'Booking cannot be cancelled in its current state.');
      return false;
    }

    if (!state.isMockData) {
      state = state.copyWith(isLoading: true, errorMessage: null);
      try {
        final repository = ref.read(bookingRepositoryProvider);
        final updated = await repository.cancelBooking(
          bookingId: bookingId,
          cancelledBy: cancelledBy,
          reason: reason,
        );
        final updatedList = List<ShopBooking>.from(state.bookings);
        updatedList[index] = updated;
        state = state.copyWith(bookings: updatedList, isLoading: false);
        return true;
      } catch (e) {
        state = state.copyWith(
          isLoading: false,
          errorMessage: e is Failure ? e.message : 'Failed to cancel booking: $e',
        );
        return false;
      }
    } else {
      final isCustomerCancelled = cancelledBy == BookingCancellationParty.customer;

      if (isCustomerCancelled && !booking.canCustomerCancel) {
        state = state.copyWith(
          errorMessage: 'Appointment start time has passed or service is in progress. Customer cancellation is closed.',
        );
        return false;
      }

      final isEligibleForCancellationFee =
          isCustomerCancelled && booking.isCustomerLateCancellationEligible;

      final updated = booking.copyWith(
        bookingStatus: BookingLifecycleStatus.cancelled,
        queueStatus: QueueLifecycleStatus.cancelled,
        cancellationReason: reason ??
            (isCustomerCancelled ? 'Customer requested cancellation' : 'Cancelled by shop owner'),
        cancelledBy: cancelledBy,
        cancellationFeeEligible: isEligibleForCancellationFee,
        cancellationFeePaise: 0, // Deferred/inactive; no fee charged or collected
      );

      final updatedList = List<ShopBooking>.from(state.bookings);
      updatedList[index] = updated;
      state = state.copyWith(bookings: updatedList);
      return true;
    }
  }

  /// Reschedule an eligible booking to a new future date and time.
  Future<bool> rescheduleBooking(String bookingId, DateTime newScheduledTime) async {
    if (state.isLoading) return false;

    final index = state.bookings.indexWhere((b) => b.id == bookingId);
    if (index == -1) {
      state = state.copyWith(errorMessage: 'Booking not found.');
      return false;
    }

    final booking = state.bookings[index];
    if (!booking.canReschedule) {
      state = state.copyWith(errorMessage: 'Booking cannot be rescheduled in its current status.');
      return false;
    }

    if (newScheduledTime.isBefore(DateTime.now())) {
      state = state.copyWith(errorMessage: 'New appointment time must be in the future.');
      return false;
    }

    if (!state.isMockData) {
      state = state.copyWith(isLoading: true, errorMessage: null);
      try {
        final repository = ref.read(bookingRepositoryProvider);
        final updated = await repository.rescheduleBooking(
          bookingId: bookingId,
          newScheduledTime: newScheduledTime,
        );
        final updatedList = List<ShopBooking>.from(state.bookings);
        updatedList[index] = updated;
        state = state.copyWith(bookings: updatedList, isLoading: false);
        return true;
      } catch (e) {
        state = state.copyWith(
          isLoading: false,
          errorMessage: e is Failure ? e.message : 'Failed to reschedule booking: $e',
        );
        return false;
      }
    } else {
      final updated = booking.copyWith(
        scheduledTime: newScheduledTime,
        bookingStatus: BookingLifecycleStatus.pending,
        clearApprovedAt: true,
      );
      final updatedList = List<ShopBooking>.from(state.bookings);
      updatedList[index] = updated;
      state = state.copyWith(bookings: updatedList);
      return true;
    }
  }

  /// Synchronize an updated booking in-place without triggering another network mutation.
  void updateBooking(ShopBooking updatedBooking) {
    final index = state.bookings.indexWhere((b) => b.id == updatedBooking.id);
    if (index != -1) {
      final updatedList = List<ShopBooking>.from(state.bookings);
      updatedList[index] = updatedBooking;
      state = state.copyWith(bookings: updatedList);
    }
  }

  /// Reload shop bookings from the remote database using the active shop ID.
  Future<void> refreshBookings() async {
    if (state.isMockData || state.activeShopId == null) {
      state = state.copyWith(clearErrorMessage: true);
      return;
    }
    state = state.copyWith(isLoading: true, clearErrorMessage: true);
    try {
      final repository = ref.read(bookingRepositoryProvider);
      final bookings = await repository.getShopBookings(shopId: state.activeShopId!);
      state = state.copyWith(bookings: bookings, isLoading: false, clearErrorMessage: true);
      await loadScheduleOverrides();
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: e is Failure ? e.message : 'Failed to refresh bookings: $e',
      );
    }
  }

  /// Add a customer-created multi-service booking into live operational state.
  void addCustomerBooking(ShopBooking newBooking) {
    state = state.copyWith(bookings: [newBooking, ...state.bookings]);
  }

  /// Set the active date filter for earnings and transaction ledgers.
  void setEarningsDateFilter(EarningsDateFilter filter) {
    state = state.copyWith(earningsDateFilter: filter);
  }

  /// Toggle blocking of a schedule time slot and synchronizes with booking repository.
  Future<bool> toggleBlockSlot(DateTime startTime, int durationMinutes, {String? reason}) async {
    final shopTz = SchedulingTimezoneUtils.resolveShopTimezone(state.timezone);
    final utcStartTime = startTime.isUtc
        ? startTime
        : SchedulingTimezoneUtils.toUtcInstant(startTime, shopTz);
    final utcEndTime = utcStartTime.add(Duration(minutes: durationMinutes));

    final existingIndex = state.blockedSlots.indexWhere((b) {
      final bStart = b.startTime.isUtc
          ? b.startTime
          : SchedulingTimezoneUtils.toUtcInstant(b.startTime, shopTz);
      final bEnd = bStart.add(Duration(minutes: b.durationMinutes));

      return bStart.isAtSameMomentAs(utcStartTime) ||
          (utcStartTime.isBefore(bEnd) && utcEndTime.isAfter(bStart));
    });

    final updatedSlots = List<BlockedTimeSlot>.from(state.blockedSlots);
    final shopId = state.activeShopId ?? 'shop-1';

    try {
      final repo = ref.read(bookingRepositoryProvider);
      if (existingIndex != -1) {
        final removed = updatedSlots[existingIndex];
        await repo.unblockTimeSlot(
          shopId: shopId,
          slotId: removed.id,
          startTime: removed.startTime,
        );
        updatedSlots.removeAt(existingIndex);
        state = state.copyWith(blockedSlots: updatedSlots, errorMessage: null);
        return true;
      } else {
        final newSlot = BlockedTimeSlot(
          id: 'block-${DateTime.now().millisecondsSinceEpoch}',
          startTime: utcStartTime,
          durationMinutes: durationMinutes,
          reason: reason ?? 'Blocked by shop owner',
        );
        await repo.blockTimeSlot(shopId: shopId, slot: newSlot);
        updatedSlots.add(newSlot);
        state = state.copyWith(blockedSlots: updatedSlots, errorMessage: null);
        return true;
      }
    } on Failure catch (f) {
      state = state.copyWith(errorMessage: f.message);
      return false;
    } catch (e) {
      state = state.copyWith(errorMessage: 'Failed to update slot: $e');
      return false;
    }
  }

  /// Issue a refund on a completed booking.
  bool refundBooking(String bookingId, {int? refundPaise}) {
    final index = state.bookings.indexWhere((b) => b.id == bookingId);
    if (index == -1) return false;

    final booking = state.bookings[index];
    if (booking.bookingStatus != BookingLifecycleStatus.completed) return false;

    final amountToRefund = refundPaise ?? booking.finalPricePaise;
    final isFullRefund = amountToRefund >= booking.finalPricePaise;

    final updated = booking.copyWith(
      refundPaise: amountToRefund,
      paymentStatus: isFullRefund
          ? PaymentSettlementStatus.refunded
          : PaymentSettlementStatus.partiallyRefunded,
    );

    final updatedList = List<ShopBooking>.from(state.bookings);
    updatedList[index] = updated;
    state = state.copyWith(bookings: updatedList);
    return true;
  }
}

/// Central Riverpod provider for Shop Owner state.
final shopOwnerProvider =
    NotifierProvider<ShopOwnerNotifier, ShopOwnerState>(
  ShopOwnerNotifier.new,
);
