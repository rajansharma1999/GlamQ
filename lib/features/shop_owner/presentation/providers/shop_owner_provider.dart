import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../../core/errors/failure.dart';
import '../../../../core/services/supabase_service.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';
import '../../../booking/presentation/providers/booking_repository_provider.dart';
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
  final int platformFeePaise;
  final bool reversePlatformFeeOnRefund;
  final EarningsDateFilter earningsDateFilter;
  final bool isMockData;
  final bool isLoading;
  final String? errorMessage;
  final String? activeShopId;
  final String? activeShopName;

  const ShopOwnerState({
    required this.bookings,
    required this.staffMembers,
    required this.serviceConfigs,
    required this.blockedSlots,
    required this.platformFeePaise,
    this.reversePlatformFeeOnRefund = true,
    this.earningsDateFilter = EarningsDateFilter.today,
    this.isMockData = true,
    this.isLoading = false,
    this.errorMessage,
    this.activeShopId,
    this.activeShopName,
  });

  /// Computed: Bookings belonging to today.
  List<ShopBooking> get todayBookings => bookings;

  /// Computed: Customers currently in the waiting queue.
  int get waitingCount =>
      bookings.where((b) => b.queueStatus == QueueLifecycleStatus.waiting).length;

  /// Computed: Bookings currently active in service.
  int get inServiceCount =>
      bookings.where((b) => b.queueStatus == QueueLifecycleStatus.inService).length;

  /// Computed: Logical bookings completed today.
  int get completedTodayCount =>
      bookings.where((b) => b.bookingStatus == BookingLifecycleStatus.completed).length;

  /// Computed: Total individual service items completed today across all bookings.
  int get todayCompletedServiceItemsCount => bookings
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
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    // Dynamic slot list representing the afternoon/evening schedule
    final slotTimes = [
      DateTime(today.year, today.month, today.day, 15, 30),
      DateTime(today.year, today.month, today.day, 16, 0),
      DateTime(today.year, today.month, today.day, 16, 30),
      DateTime(today.year, today.month, today.day, 17, 0),
      DateTime(today.year, today.month, today.day, 17, 30),
      DateTime(today.year, today.month, today.day, 18, 0),
      DateTime(today.year, today.month, today.day, 18, 30),
      DateTime(today.year, today.month, today.day, 19, 0),
    ];

    return slotTimes.map((slotTime) {
      final hour = slotTime.hour > 12 ? slotTime.hour - 12 : slotTime.hour;
      final minute = slotTime.minute == 0 ? '00' : '${slotTime.minute}';
      final amPm = slotTime.hour >= 12 ? 'PM' : 'AM';
      final displayTime = '${hour.toString().padLeft(2, '0')}:$minute $amPm';

      // Check if blocked
      final blocked = blockedSlots.where((b) =>
          b.startTime.hour == slotTime.hour && b.startTime.minute == slotTime.minute);
      if (blocked.isNotEmpty) {
        return ShopScheduleSlot(
          startTime: slotTime,
          durationMinutes: blocked.first.durationMinutes,
          displayTime: displayTime,
          title: 'Blocked Period',
          subtitle: blocked.first.reason ?? 'Unavailable for booking',
          status: SlotAvailabilityStatus.blocked,
        );
      }

      // Check if an active booking matches this scheduled time
      final matchingBooking = bookings.where((b) =>
          b.scheduledTime.hour == slotTime.hour &&
          b.scheduledTime.minute == slotTime.minute &&
          b.bookingStatus != BookingLifecycleStatus.cancelled);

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
    int? platformFeePaise,
    bool? reversePlatformFeeOnRefund,
    EarningsDateFilter? earningsDateFilter,
    bool? isMockData,
    bool? isLoading,
    String? errorMessage,
    bool clearErrorMessage = false,
    String? activeShopId,
    String? activeShopName,
    bool clearActiveShop = false,
  }) {
    return ShopOwnerState(
      bookings: bookings ?? this.bookings,
      staffMembers: staffMembers ?? this.staffMembers,
      serviceConfigs: serviceConfigs ?? this.serviceConfigs,
      blockedSlots: blockedSlots ?? this.blockedSlots,
      platformFeePaise: platformFeePaise ?? this.platformFeePaise,
      reversePlatformFeeOnRefund:
          reversePlatformFeeOnRefund ?? this.reversePlatformFeeOnRefund,
      earningsDateFilter: earningsDateFilter ?? this.earningsDateFilter,
      isMockData: isMockData ?? this.isMockData,
      isLoading: isLoading ?? this.isLoading,
      errorMessage: clearErrorMessage ? null : (errorMessage ?? this.errorMessage),
      activeShopId: clearActiveShop ? null : (activeShopId ?? this.activeShopId),
      activeShopName: clearActiveShop ? null : (activeShopName ?? this.activeShopName),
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
          .select('id, name, address')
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
      final repository = ref.read(bookingRepositoryProvider);
      final bookings = await repository.getShopBookings(shopId: shopId);

      state = state.copyWith(
        bookings: bookings,
        activeShopId: shopId,
        activeShopName: shopName,
        isLoading: false,
        isMockData: false,
        errorMessage: null,
      );
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: e is Failure ? e.message : 'Failed to load shop bookings: $e',
      );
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
        scheduledTime: DateTime(today.year, today.month, today.day, 16, 30),
        bookingStatus: BookingLifecycleStatus.confirmed,
        queueStatus: QueueLifecycleStatus.waiting,
        checkInTime: DateTime(today.year, today.month, today.day, 16, 20),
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
        scheduledTime: DateTime(today.year, today.month, today.day, 17, 0),
        bookingStatus: BookingLifecycleStatus.confirmed,
        queueStatus: QueueLifecycleStatus.waiting,
        checkInTime: DateTime(today.year, today.month, today.day, 16, 45),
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
        scheduledTime: DateTime(today.year, today.month, today.day, 17, 30),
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
      scheduledTime: DateTime(today.year, today.month, today.day, 18, 0),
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
      bookingStatus: BookingLifecycleStatus.cancelled,
      queueStatus: QueueLifecycleStatus.cancelled,
      cancellationReason: 'Customer requested cancellation after slot confirmation',
      originalPricePaise: 35000,
      finalPricePaise: 35000,
      paymentMethod: PaymentCollectionMethod.directToShop,
      cancelledBy: BookingCancellationParty.customer,
      cancellationFeeEligible: true,
      cancellationFeePaise: 200, // ₹2 cancellation fee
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
      platformFeePaise: (AppConstants.initialPlatformFee * 100).round(), // 800 paise = ₹8
      activeShopId: 'shop-1',
      activeShopName: 'Urban Gents Barber',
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
      // Fee applies if customer cancelled after confirmation
      final isEligibleForCancellationFee = isCustomerCancelled &&
          (booking.bookingStatus == BookingLifecycleStatus.confirmed ||
              booking.queueStatus == QueueLifecycleStatus.waiting ||
              booking.queueStatus == QueueLifecycleStatus.inService);

      final cancelFeePaise = isEligibleForCancellationFee
          ? (AppConstants.initialCancellationFee * 100).round()
          : 0;

      final updated = booking.copyWith(
        bookingStatus: BookingLifecycleStatus.cancelled,
        queueStatus: QueueLifecycleStatus.cancelled,
        cancellationReason: reason ??
            (isCustomerCancelled ? 'Customer requested cancellation' : 'Cancelled by shop owner'),
        cancelledBy: cancelledBy,
        cancellationFeeEligible: isEligibleForCancellationFee,
        cancellationFeePaise: cancelFeePaise,
      );

      final updatedList = List<ShopBooking>.from(state.bookings);
      updatedList[index] = updated;
      state = state.copyWith(bookings: updatedList);
      return true;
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

  /// Toggle blocking of a schedule time slot.
  void toggleBlockSlot(DateTime startTime, int durationMinutes, {String? reason}) {
    final existingIndex = state.blockedSlots.indexWhere(
      (b) => b.startTime.hour == startTime.hour && b.startTime.minute == startTime.minute,
    );

    final updatedSlots = List<BlockedTimeSlot>.from(state.blockedSlots);
    if (existingIndex != -1) {
      updatedSlots.removeAt(existingIndex);
    } else {
      updatedSlots.add(
        BlockedTimeSlot(
          id: 'block-${DateTime.now().millisecondsSinceEpoch}',
          startTime: startTime,
          durationMinutes: durationMinutes,
          reason: reason ?? 'Blocked by shop owner',
        ),
      );
    }

    state = state.copyWith(blockedSlots: updatedSlots);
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
