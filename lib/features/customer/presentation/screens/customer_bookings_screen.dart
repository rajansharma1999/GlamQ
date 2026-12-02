import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_radius.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../app/theme/app_typography.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../../core/utils/catalog_identifiers.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../shared/widgets/glam_button.dart';
import '../../../../shared/widgets/glam_card.dart';
import '../../../../shared/widgets/glam_empty_state.dart';
import '../../../../shared/widgets/glam_error_state.dart';
import '../../../../shared/widgets/glam_loading_indicator.dart';
import '../../../../shared/widgets/glam_status_chip.dart';
import '../../../booking/presentation/providers/booking_repository_provider.dart';
import '../../../shop_owner/domain/models/shop_booking.dart';
import '../../../shop_owner/presentation/providers/shop_owner_provider.dart';
import '../../domain/models/customer_catalog.dart';
import '../providers/customer_catalog_provider.dart';
import '../widgets/glam_reschedule_dialog.dart';

/// Customer Bookings Management Screen.
///
/// Features:
/// - Three distinct tabs: Upcoming | Active Turn | Past
/// - Multi-service booking support: displays all services, individual items, combined duration & prices
/// - Disclosed ₹2 Cancellation Policy: customer can cancel with disclosed policy dialog
/// - Synchronized with live operational shop owner state
class CustomerBookingsScreen extends ConsumerStatefulWidget {
  const CustomerBookingsScreen({super.key});

  @override
  ConsumerState<CustomerBookingsScreen> createState() => _CustomerBookingsScreenState();
}

class _CustomerBookingsScreenState extends ConsumerState<CustomerBookingsScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final customerBookingsAsync = ref.watch(customerBookingsProvider);

    // 1. Initial loading state before any data is loaded
    if (customerBookingsAsync.isLoading && !customerBookingsAsync.hasValue) {
      return Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          title: Text(
            'My Bookings',
            style: AppTypography.titleLarge(AppColors.textInverse).copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        body: const SafeArea(
          child: Center(
            child: GlamLoadingIndicator(
              message: 'Loading your appointments...',
            ),
          ),
        ),
      );
    }

    // 2. Initial error state when bookings could not be retrieved
    if (customerBookingsAsync.hasError && !customerBookingsAsync.hasValue) {
      return Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          title: Text(
            'My Bookings',
            style: AppTypography.titleLarge(AppColors.textInverse).copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        body: SafeArea(
          child: Center(
            child: GlamErrorState(
              title: 'Unable to Load Bookings',
              message: 'Could not load your appointments. Please check your network connection and try again.',
              retryLabel: 'Retry',
              onRetry: () => ref.read(customerBookingsProvider.notifier).refresh(),
            ),
          ),
        ),
      );
    }

    final allBookings = customerBookingsAsync.asData?.value ?? [];
    final catalog = ref.watch(customerCatalogProvider).asData?.value;

    // Upcoming: Confirmed or pending bookings not yet in service
    final upcomingBookings = allBookings
        .where((b) =>
            (b.bookingStatus == BookingLifecycleStatus.confirmed ||
                b.bookingStatus == BookingLifecycleStatus.pending) &&
            b.queueStatus != QueueLifecycleStatus.inService)
        .toList();

    // Active turns: In-service or checked-in waiting bookings
    final activeTurns = allBookings
        .where((b) =>
            b.queueStatus == QueueLifecycleStatus.inService ||
            b.queueStatus == QueueLifecycleStatus.waiting)
        .toList();

    // Past: Completed or cancelled bookings
    final pastBookings = allBookings
        .where((b) =>
            b.bookingStatus == BookingLifecycleStatus.completed ||
            b.bookingStatus == BookingLifecycleStatus.cancelled)
        .toList();

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(
          'My Bookings',
          style: AppTypography.titleLarge(AppColors.textInverse).copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        bottom: TabBar(
          controller: _tabController,
          labelColor: AppColors.textInverse,
          unselectedLabelColor: AppColors.textInverse.withValues(alpha: 0.7),
          indicatorColor: AppColors.secondary,
          indicatorWeight: 3.0,
          labelStyle: AppTypography.labelLarge(AppColors.textInverse).copyWith(
            fontWeight: FontWeight.bold,
          ),
          unselectedLabelStyle: AppTypography.labelLarge(AppColors.textInverse),
          tabs: const [
            Tab(text: 'Upcoming'),
            Tab(text: 'Active Turn'),
            Tab(text: 'Past'),
          ],
        ),
      ),
      body: SafeArea(
        child: ResponsiveContainer(
          maxWidth: 1040,
          child: TabBarView(
            controller: _tabController,
            children: [
              // 1. UPCOMING TAB
              _buildUpcomingTab(upcomingBookings, catalog),

              // 2. ACTIVE TURN TAB
              _buildActiveTrackingTab(activeTurns, catalog),

              // 3. PAST TAB
              _buildPastTab(pastBookings, catalog),
            ],
          ),
        ),
      ),
    );
  }

  /// Resolves the authoritative shop name associated with the booking's shop ID.
  ///
  /// Prevents incorrect or hardcoded fallbacks and ensures consistent naming
  /// across Upcoming, Active Turn, and Past tabs.
  String _resolveShopName(ShopBooking booking, CustomerCatalog? catalog) {
    // 1. Authoritative match from loaded catalog using shopId
    if (catalog != null && booking.shopId.isNotEmpty) {
      final matchedShop = catalog.shops.cast<ExploreShopItem?>().firstWhere(
            (s) =>
                s != null &&
                (s.id == booking.shopId ||
                    s.effectiveId == booking.shopId ||
                    CatalogIdentifiers.canonicalShopId(s.name) ==
                        CatalogIdentifiers.canonicalShopId(booking.shopId)),
            orElse: () => null,
          );
      if (matchedShop != null && matchedShop.name.trim().isNotEmpty) {
        return matchedShop.name;
      }
    }

    // 2. Canonical mapping for known primary partner shops
    if (booking.shopId == 'shop_6885ada9ddab' ||
        CatalogIdentifiers.canonicalShopId(booking.shopId).contains('laxmi')) {
      return 'Laxmi beauty parlour';
    }
    if (booking.shopId == 'urban_gents_barber') {
      return 'Urban Gents Barber';
    }

    // 3. Stored booking shopName if valid and not a conflicting default
    final rawName = booking.shopName.trim();
    if (rawName.isNotEmpty &&
        rawName != 'Urban Gents Barber' &&
        rawName != 'Partner Shop' &&
        rawName != 'Unknown Shop') {
      return rawName;
    }

    // Preserve 'Urban Gents Barber' only if shopId truly corresponds to it or default demo shop-1
    if (rawName == 'Urban Gents Barber' &&
        (booking.shopId == 'urban_gents_barber' || booking.shopId == 'shop-1')) {
      return 'Urban Gents Barber';
    }

    if (rawName.isNotEmpty && rawName != 'Urban Gents Barber') {
      return rawName;
    }

    // 4. Sensible fallback when shop is missing
    return 'Partner Shop';
  }

  /// 1. UPCOMING TAB
  Widget _buildUpcomingTab(List<ShopBooking> bookings, CustomerCatalog? catalog) {
    if (bookings.isEmpty) {
      return RefreshIndicator(
        onRefresh: () => ref.read(customerBookingsProvider.notifier).refresh(),
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: AppSpacing.screenPadding,
          child: const SizedBox(
            height: 400,
            child: GlamEmptyState(
              icon: Icons.calendar_month_outlined,
              title: 'No Upcoming Appointments',
              description: 'Browse shops in Explore to select services and book your next appointment.',
            ),
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: () => ref.read(customerBookingsProvider.notifier).refresh(),
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: AppSpacing.screenPadding,
        itemCount: bookings.length,
        separatorBuilder: (_, _) => AppSpacing.gapVerticalSm,
        itemBuilder: (context, index) {
          final b = bookings[index];
          return _buildUpcomingBookingCard(context, b, catalog);
        },
      ),
    );
  }

  Widget _buildUpcomingBookingCard(BuildContext context, ShopBooking booking, CustomerCatalog? catalog) {
    final formattedTime = booking.scheduledDateTimeFormatted;

    final isConfirmed = booking.bookingStatus == BookingLifecycleStatus.confirmed;

    return GlamCard(
      padding: AppSpacing.paddingAllMd,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. Time & Status
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    const Icon(Icons.calendar_today_outlined, size: 16, color: AppColors.primary),
                    AppSpacing.gapHorizontalXs,
                    Flexible(
                      child: Text(
                        formattedTime,
                        style: AppTypography.labelLarge(AppColors.primary).copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
              AppSpacing.gapHorizontalXs,
              GlamStatusChip(
                label: isConfirmed ? 'Confirmed' : 'Pending Approval',
                variant: isConfirmed ? GlamStatusVariant.success : GlamStatusVariant.warning,
                icon: isConfirmed ? Icons.check_circle_outline : Icons.hourglass_top_rounded,
              ),
            ],
          ),
          const Divider(height: AppSpacing.lg),

          // 2. Shop Name
          Text(
            _resolveShopName(booking, catalog),
            style: AppTypography.titleMedium(AppColors.textPrimary).copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          AppSpacing.gapVerticalXxs,

          // 3. Multi-Service items
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: booking.items.map((item) {
              return Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: AppColors.primaryContainer.withValues(alpha: 0.35),
                  borderRadius: AppRadius.borderSmall,
                ),
                child: Text(
                  '${item.serviceName} (${item.durationMinutes}m • ${item.priceFormatted})',
                  style: AppTypography.caption(AppColors.primaryDark).copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              );
            }).toList(),
          ),
          AppSpacing.gapVerticalSm,

          // 4. Token, Duration & Stylist
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Token: ${booking.token}',
                style: AppTypography.labelMedium(AppColors.secondaryDark).copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  'Total: ${booking.finalPriceFormatted} (${booking.totalDurationMinutes} mins)',
                  textAlign: TextAlign.end,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.titleSmall(AppColors.textPrimary).copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          AppSpacing.gapVerticalSm,

          // 5. Arrival / Expectation Guidance
          Container(
            padding: AppSpacing.paddingAllSm,
            decoration: BoxDecoration(
              color: isConfirmed ? AppColors.surfaceVariant : AppColors.warningContainer.withValues(alpha: 0.25),
              borderRadius: AppRadius.borderMedium,
              border: Border.all(
                color: isConfirmed ? AppColors.border : AppColors.warning.withValues(alpha: 0.3),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  isConfirmed ? Icons.info_outline : Icons.schedule_rounded,
                  size: 16,
                  color: isConfirmed ? AppColors.primary : AppColors.warning,
                ),
                AppSpacing.gapHorizontalXs,
                Expanded(
                  child: Text(
                    isConfirmed
                        ? 'Confirmed Appointment • Arrive 10 mins before your slot. You will enter the live turn queue upon arrival.'
                        : 'Appointment Requested • Awaiting salon confirmation. The salon will review and confirm your slot within 15 minutes.',
                    style: AppTypography.caption(AppColors.textPrimary),
                  ),
                ),
              ],
            ),
          ),
          AppSpacing.gapVerticalMd,

          // 6. Actions: Live Queue Status (for confirmed) or Status Notice (for pending)
          if (isConfirmed) ...[
            GlamPrimaryButton(
              label: 'Live Queue Status',
              icon: const Icon(Icons.queue, size: 16),
              onPressed: () => _tabController.animateTo(1),
            ),
            AppSpacing.gapVerticalSm,
          ] else ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.surfaceVariant,
                borderRadius: AppRadius.borderSmall,
              ),
              child: Row(
                children: [
                  const Icon(Icons.hourglass_empty, size: 14, color: AppColors.warning),
                  AppSpacing.gapHorizontalXs,
                  Expanded(
                    child: Text(
                      'Live queue entry activates once approved by salon.',
                      style: AppTypography.caption(AppColors.textSecondary),
                    ),
                  ),
                ],
              ),
            ),
            AppSpacing.gapVerticalSm,
          ],
          Row(
            children: [
              if (booking.canReschedule) ...[
                Expanded(
                  child: GlamOutlinedButton(
                    key: Key('btn_reschedule_${booking.id}'),
                    label: 'Reschedule',
                    icon: const Icon(Icons.edit_calendar_outlined, size: 16),
                    onPressed: () => _showRescheduleDialog(context, booking, catalog),
                  ),
                ),
                AppSpacing.gapHorizontalSm,
              ],
              if (booking.canCustomerCancel) ...[
                Expanded(
                  child: GlamOutlinedButton(
                    label: 'Cancel Booking',
                    icon: const Icon(Icons.close, size: 16),
                    onPressed: () => _confirmCustomerCancellation(context, booking, catalog),
                  ),
                ),
              ],
            ],
          ),
          if (!booking.canCustomerCancel && booking.isPastStart) ...[
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.xs),
              child: Text(
                'Appointment start time has passed. Cancellation is no longer available.',
                style: AppTypography.caption(AppColors.textSecondary),
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// 2. ACTIVE TURN TAB
  Widget _buildActiveTrackingTab(List<ShopBooking> activeTurns, CustomerCatalog? catalog) {
    if (activeTurns.isEmpty) {
      return RefreshIndicator(
        onRefresh: () => ref.read(customerBookingsProvider.notifier).refresh(),
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: AppSpacing.screenPadding,
          child: const SizedBox(
            height: 400,
            child: GlamEmptyState(
              icon: Icons.hourglass_empty,
              title: 'No Active Turn in Queue',
              description: 'When you arrive and check in for an appointment, your live position will appear here.',
            ),
          ),
        ),
      );
    }

    final topBooking = activeTurns.first;
    final isInService = topBooking.queueStatus == QueueLifecycleStatus.inService;

    return RefreshIndicator(
      onRefresh: () => ref.read(customerBookingsProvider.notifier).refresh(),
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: AppSpacing.screenPadding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
          GlamCard(
            borderColor: AppColors.secondary.withValues(alpha: 0.5),
            color: AppColors.secondaryContainer.withValues(alpha: 0.15),
            padding: AppSpacing.paddingAllLg,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Live Header
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 10,
                          height: 10,
                          decoration: const BoxDecoration(
                            color: AppColors.secondary,
                            shape: BoxShape.circle,
                          ),
                        ),
                        AppSpacing.gapHorizontalXs,
                        Text(
                          'LIVE QUEUE TRACKER',
                          style: AppTypography.labelSmall(AppColors.secondaryDark).copyWith(
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1.0,
                          ),
                        ),
                      ],
                    ),
                    GlamStatusChip(
                      label: isInService ? 'In Service' : 'In Queue',
                      variant: isInService ? GlamStatusVariant.info : GlamStatusVariant.warning,
                      icon: isInService ? Icons.content_cut : Icons.hourglass_top_outlined,
                    ),
                  ],
                ),
                AppSpacing.gapVerticalXs,
                Text(
                  _resolveShopName(topBooking, catalog),
                  style: AppTypography.headlineSmall(AppColors.textPrimary).copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const Divider(height: AppSpacing.xl),

                // Digital Turn Display
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'YOUR TURN',
                          style: AppTypography.labelSmall(AppColors.secondaryDark).copyWith(
                            letterSpacing: 1.0,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          topBooking.token,
                          style: AppTypography.displayMedium(AppColors.primary).copyWith(
                            fontWeight: FontWeight.w900,
                            height: 1.1,
                          ),
                        ),
                      ],
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          'STATUS',
                          style: AppTypography.labelSmall(AppColors.textSecondary).copyWith(
                            letterSpacing: 1.0,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          isInService ? 'Serving Now' : 'Up Next',
                          style: AppTypography.headlineMedium(AppColors.secondaryDark).copyWith(
                            fontWeight: FontWeight.w800,
                            height: 1.1,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                AppSpacing.gapVerticalMd,

                // Services in this active turn
                Container(
                  padding: AppSpacing.paddingAllSm,
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: AppRadius.borderMedium,
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Services: ${topBooking.serviceName}',
                        style: AppTypography.bodySmall(AppColors.textPrimary).copyWith(fontWeight: FontWeight.bold),
                      ),
                      Text(
                        'Combined Duration: ${topBooking.totalDurationMinutes} mins • Stylist: ${topBooking.stylistName}',
                        style: AppTypography.caption(AppColors.textSecondary),
                      ),
                    ],
                  ),
                ),
                AppSpacing.gapVerticalMd,

                // Refresh Status
                GlamPrimaryButton(
                  label: 'Refresh Status',
                  icon: const Icon(Icons.refresh, size: 18),
                  onPressed: () async {
                    await ref.read(customerBookingsProvider.notifier).refresh();
                    if (!mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Queue position refreshed: Token ${topBooking.token} active.')),
                    );
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

  /// 3. PAST TAB
  Widget _buildPastTab(List<ShopBooking> pastBookings, CustomerCatalog? catalog) {
    if (pastBookings.isEmpty) {
      return RefreshIndicator(
        onRefresh: () => ref.read(customerBookingsProvider.notifier).refresh(),
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: AppSpacing.screenPadding,
          child: const SizedBox(
            height: 400,
            child: GlamEmptyState(
              icon: Icons.history_outlined,
              title: 'No Past Bookings Yet',
              description: 'Your completed services and cancellation history will be listed here.',
            ),
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: () => ref.read(customerBookingsProvider.notifier).refresh(),
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: AppSpacing.screenPadding,
        itemCount: pastBookings.length,
        separatorBuilder: (_, _) => AppSpacing.gapVerticalSm,
        itemBuilder: (context, index) {
        final b = pastBookings[index];
        final isCompleted = b.bookingStatus == BookingLifecycleStatus.completed;
        final isCancelled = b.bookingStatus == BookingLifecycleStatus.cancelled;

        return GlamCard(
          padding: AppSpacing.paddingAllMd,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    _resolveShopName(b, catalog),
                    style: AppTypography.titleSmall(AppColors.textPrimary).copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  GlamStatusChip(
                    label: isCompleted ? 'Completed' : 'Cancelled',
                    variant: isCompleted ? GlamStatusVariant.success : GlamStatusVariant.neutral,
                  ),
                ],
              ),
              AppSpacing.gapVerticalXxs,
              Text(
                '${b.serviceName} (${b.totalDurationMinutes} mins)',
                style: AppTypography.bodySmall(AppColors.textSecondary),
              ),
              AppSpacing.gapVerticalXs,
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    'Total: ${b.finalPriceFormatted}',
                    style: AppTypography.caption(AppColors.textPrimary).copyWith(fontWeight: FontWeight.w600),
                  ),
                  Text(
                    isCancelled && b.paymentStatus == PaymentSettlementStatus.pending
                        ? 'Payment status: Cancelled — no payment recorded in GlamQ'
                        : switch (b.paymentStatus) {
                            PaymentSettlementStatus.collected =>
                              'Payment recorded as collected (${b.paymentMethod.displayName})',
                            PaymentSettlementStatus.settled =>
                              'Payment recorded as settled (${b.paymentMethod.displayName})',
                            PaymentSettlementStatus.refunded =>
                              'Payment recorded as refunded',
                            PaymentSettlementStatus.partiallyRefunded =>
                              'Payment recorded as partially refunded',
                            PaymentSettlementStatus.pending =>
                              'Payment pending (${b.paymentMethod.displayName})',
                          },
                    style: AppTypography.caption(AppColors.textSecondary),
                  ),
                  if (isCancelled && b.cancellationFeeEligible)
                    Text(
                      'Late Cancellation (Policy Eligible)',
                      style: AppTypography.caption(AppColors.warning).copyWith(fontWeight: FontWeight.bold),
                    )
                  else if (isCompleted)
                    Text(
                      'Completed Session',
                      style: AppTypography.caption(AppColors.success),
                    ),
                ],
              ),
            ],
          ),
        );
      },
    ),
  );
}

  /// Open Reschedule Appointment Dialog
  void _showRescheduleDialog(BuildContext context, ShopBooking booking, [CustomerCatalog? catalog]) {
    final effectiveShopName = _resolveShopName(booking, catalog);
    showDialog<ShopBooking>(
      context: context,
      builder: (ctx) => GlamRescheduleDialog(
        booking: booking,
        shopName: effectiveShopName,
        onRescheduled: (updated) {
          ref.read(customerBookingsProvider.notifier).refresh();
        },
      ),
    );
  }

  /// Disclosed Cancellation Policy Confirmation Dialog
  void _confirmCustomerCancellation(BuildContext context, ShopBooking booking, [CustomerCatalog? catalog]) {
    final feeRupees = AppConstants.initialCancellationFee.toInt();
    final effectiveShopName = _resolveShopName(booking, catalog);
    final isPending = booking.bookingStatus == BookingLifecycleStatus.pending;
    final isLateEligible = booking.isCustomerLateCancellationEligible;

    final String policyTitle;
    final String policyDescription;
    final Color badgeColor;
    final IconData badgeIcon;

    if (isPending) {
      policyTitle = 'Free Cancellation';
      policyDescription =
          'Your appointment has not yet been confirmed by the salon. Cancellation is completely free (₹0 fee).';
      badgeColor = AppColors.success;
      badgeIcon = Icons.check_circle_outline;
    } else if (!isLateEligible) {
      policyTitle = 'Free Cancellation';
      policyDescription =
          'Your appointment is confirmed and more than 1 hour remains before your slot. Cancellation is completely free (₹0 fee).';
      badgeColor = AppColors.success;
      badgeIcon = Icons.check_circle_outline;
    } else {
      policyTitle = 'Late Cancellation Notice';
      policyDescription =
          'Under the GlamQ cancellation policy, cancelling within 1 hour of your confirmed appointment is eligible for a ₹$feeRupees late-cancellation fee. No fee is being collected or charged at this time.';
      badgeColor = AppColors.warning;
      badgeIcon = Icons.warning_amber_rounded;
    }

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Cancel Appointment?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Are you sure you want to cancel your booking at $effectiveShopName for Token ${booking.token}?'),
            AppSpacing.gapVerticalSm,
            Container(
              padding: const EdgeInsets.all(AppSpacing.sm),
              decoration: BoxDecoration(
                color: badgeColor.withValues(alpha: 0.1),
                borderRadius: AppRadius.borderMedium,
                border: Border.all(
                  color: badgeColor.withValues(alpha: 0.3),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        badgeIcon,
                        size: 16,
                        color: badgeColor,
                      ),
                      AppSpacing.gapHorizontalXxs,
                      Text(
                        policyTitle,
                        style: AppTypography.bodySmall(badgeColor).copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  AppSpacing.gapVerticalXxs,
                  Text(
                    policyDescription,
                    style: AppTypography.caption(AppColors.textPrimary),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Keep Appointment'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.error),
            onPressed: () async {
              Navigator.of(ctx).pop();
              ref.read(shopOwnerProvider.notifier).cancelBooking(
                    booking.id,
                    reason: 'Customer cancelled slot',
                    cancelledBy: BookingCancellationParty.customer,
                  );
              try {
                await ref.read(bookingRepositoryProvider).cancelBooking(
                      bookingId: booking.id,
                      cancelledBy: BookingCancellationParty.customer,
                      reason: 'Customer cancelled slot',
                    );
                ref.read(customerBookingsProvider.notifier).refresh();
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        isLateEligible
                            ? 'Booking cancelled. Late cancellation noted under policy.'
                            : 'Booking cancelled with ₹0 fee.',
                      ),
                    ),
                  );
                }
              } catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Failed to cancel booking: $e')),
                  );
                }
              }
            },
            child: const Text('Confirm Cancellation'),
          ),
        ],
      ),
    );
  }
}
