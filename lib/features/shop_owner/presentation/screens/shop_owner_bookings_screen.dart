import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_radius.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../app/theme/app_typography.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../shared/widgets/glam_button.dart';
import '../../../../shared/widgets/glam_card.dart';
import '../../../../shared/widgets/glam_empty_state.dart';
import '../../../../shared/widgets/glam_status_chip.dart';
import '../../domain/models/shop_booking.dart';
import '../providers/shop_owner_provider.dart';

/// Shop Owner Manage Bookings Screen.
///
/// Features:
/// - 5 synchronized tabs: Confirmed | In Service | Pending | Completed | Cancelled
/// - Dynamic tab badge counts sourced directly from [shopOwnerProvider]
/// - Lifecycle transition CTAs (Accept, Check In, Start Service, Complete Service, Cancel, Refund)
/// - Confirmation dialogs for consequential actions (Completion, Cancellation, Refund)
/// - Transparent display of payment method, platform fee applicability, and queue tokens
class ShopOwnerBookingsScreen extends ConsumerStatefulWidget {
  const ShopOwnerBookingsScreen({super.key});

  @override
  ConsumerState<ShopOwnerBookingsScreen> createState() =>
      _ShopOwnerBookingsScreenState();
}

class _ShopOwnerBookingsScreenState
    extends ConsumerState<ShopOwnerBookingsScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 5, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(shopOwnerProvider);
    final notifier = ref.read(shopOwnerProvider.notifier);

    // Derived category lists from source of truth
    final confirmedBookings = state.bookings
        .where((b) =>
            b.bookingStatus == BookingLifecycleStatus.confirmed &&
            b.queueStatus != QueueLifecycleStatus.inService)
        .toList();

    final inServiceBookings = state.bookings
        .where((b) => b.queueStatus == QueueLifecycleStatus.inService)
        .toList();

    final pendingBookings = state.bookings
        .where((b) => b.bookingStatus == BookingLifecycleStatus.pending)
        .toList();

    final completedBookings = state.bookings
        .where((b) => b.bookingStatus == BookingLifecycleStatus.completed)
        .toList();

    final cancelledBookings = state.bookings
        .where((b) => b.bookingStatus == BookingLifecycleStatus.cancelled)
        .toList();

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(
          'Manage Bookings',
          style: AppTypography.titleLarge(AppColors.textInverse).copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        bottom: TabBar(
          controller: _tabController,
          isScrollable: true,
          labelColor: AppColors.textInverse,
          unselectedLabelColor: AppColors.textInverse.withValues(alpha: 0.7),
          indicatorColor: AppColors.secondary,
          indicatorWeight: 3,
          tabs: [
            Tab(text: 'Confirmed (${confirmedBookings.length})'),
            Tab(text: 'In Service (${inServiceBookings.length})'),
            Tab(text: 'Pending (${pendingBookings.length})'),
            Tab(text: 'Completed (${completedBookings.length})'),
            Tab(text: 'Cancelled (${cancelledBookings.length})'),
          ],
        ),
      ),
      body: SafeArea(
        child: ResponsiveContainer(
          maxWidth: 680,
          child: TabBarView(
            controller: _tabController,
            children: [
              // 1. Confirmed Bookings Tab
              _buildBookingList(
                bookings: confirmedBookings,
                emptyTitle: 'No Confirmed Bookings',
                emptyDescription: 'New accepted or scheduled bookings will appear here.',
                notifier: notifier,
              ),

              // 2. In Service Tab
              _buildBookingList(
                bookings: inServiceBookings,
                emptyTitle: 'No Active Services',
                emptyDescription: 'Start a service from the waiting queue to track active turns.',
                notifier: notifier,
              ),

              // 3. Pending Tab
              _buildBookingList(
                bookings: pendingBookings,
                emptyTitle: 'No Pending Requests',
                emptyDescription: 'No appointment requests currently require your review.',
                notifier: notifier,
              ),

              // 4. Completed Tab
              _buildBookingList(
                bookings: completedBookings,
                emptyTitle: 'No Completed Bookings',
                emptyDescription: 'Services completed today will be logged here for earnings.',
                notifier: notifier,
              ),

              // 5. Cancelled Tab
              _buildBookingList(
                bookings: cancelledBookings,
                emptyTitle: 'No Cancelled Bookings',
                emptyDescription: 'Cancelled appointments will appear here with zero platform fees.',
                notifier: notifier,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBookingList({
    required List<ShopBooking> bookings,
    required String emptyTitle,
    required String emptyDescription,
    required ShopOwnerNotifier notifier,
  }) {
    if (bookings.isEmpty) {
      return RefreshIndicator(
        onRefresh: () => notifier.refreshBookings(),
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: SizedBox(
            height: 400,
            child: GlamEmptyState(
              icon: Icons.check_circle_outline,
              title: emptyTitle,
              description: emptyDescription,
            ),
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: () => notifier.refreshBookings(),
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: AppSpacing.screenPadding,
        itemCount: bookings.length,
        separatorBuilder: (_, _) => AppSpacing.gapVerticalSm,
        itemBuilder: (context, index) {
          return _buildBookingCard(context, bookings[index], notifier);
        },
      ),
    );
  }

  Widget _buildBookingCard(
    BuildContext context,
    ShopBooking booking,
    ShopOwnerNotifier notifier,
  ) {
    GlamStatusVariant statusVariant;
    String statusLabel;

    if (booking.bookingStatus == BookingLifecycleStatus.completed) {
      statusVariant = GlamStatusVariant.success;
      statusLabel = 'Completed';
    } else if (booking.bookingStatus == BookingLifecycleStatus.cancelled) {
      statusVariant = GlamStatusVariant.neutral;
      statusLabel = 'Cancelled';
    } else if (booking.queueStatus == QueueLifecycleStatus.inService) {
      statusVariant = GlamStatusVariant.info;
      statusLabel = 'In Service';
    } else if (booking.queueStatus == QueueLifecycleStatus.waiting) {
      statusVariant = GlamStatusVariant.warning;
      statusLabel = 'Arrived / Waiting';
    } else if (booking.bookingStatus == BookingLifecycleStatus.pending) {
      statusVariant = GlamStatusVariant.warning;
      statusLabel = 'Pending Review';
    } else {
      statusVariant = GlamStatusVariant.neutral;
      statusLabel = 'Upcoming';
    }

    final formattedDateTime = booking.scheduledDateTimeFormatted;

    return GlamCard(
      padding: AppSpacing.paddingAllMd,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header row: customer + status chip
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: AppColors.primaryContainer,
                        borderRadius: AppRadius.borderSmall,
                      ),
                      child: Text(
                        booking.token,
                        style: AppTypography.labelSmall(AppColors.primaryDark).copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    AppSpacing.gapHorizontalSm,
                    Expanded(
                      child: Text(
                        booking.customerName,
                        style: AppTypography.titleMedium(AppColors.textPrimary),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
              AppSpacing.gapHorizontalXs,
              GlamStatusChip(label: statusLabel, variant: statusVariant),
            ],
          ),
          AppSpacing.gapVerticalXxs,
          Text(
            '${booking.serviceName} • Combined: ${booking.totalDurationMinutes} mins',
            style: AppTypography.bodySmall(AppColors.textSecondary),
          ),

          // Multi-service items individual breakdown
          if (booking.items.isNotEmpty) ...[
            AppSpacing.gapVerticalXs,
            Container(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: 6),
              decoration: BoxDecoration(
                color: AppColors.surfaceVariant.withValues(alpha: 0.6),
                borderRadius: AppRadius.borderSmall,
                border: Border.all(color: AppColors.border.withValues(alpha: 0.5)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          'Services (${booking.serviceItemCount} items):',
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.caption(AppColors.textSecondary).copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'Gross: ${booking.originalPriceFormatted}',
                        style: AppTypography.caption(AppColors.textSecondary),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  ...booking.items.map(
                    (item) => Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              '• ${item.serviceName} (${item.durationMinutes}m)',
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.caption(AppColors.textPrimary),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            item.priceFormatted,
                            style: AppTypography.caption(AppColors.textPrimary).copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const Divider(height: AppSpacing.md),

          // Operational Details
          Row(
            children: [
              const Icon(Icons.calendar_today_outlined, size: 14, color: AppColors.primary),
              AppSpacing.gapHorizontalXxs,
              Expanded(
                child: Text(
                  formattedDateTime,
                  style: AppTypography.bodySmall(AppColors.textPrimary).copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              AppSpacing.gapHorizontalXs,
              const Icon(Icons.person_outline, size: 14, color: AppColors.textSecondary),
              AppSpacing.gapHorizontalXxs,
              Flexible(
                child: Text(
                  'Stylist: ${booking.stylistName}',
                  style: AppTypography.bodySmall(AppColors.textSecondary),
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.end,
                ),
              ),
            ],
          ),
          AppSpacing.gapVerticalXs,

          // Financial / Payment Info
          Row(
            children: [
              const Icon(Icons.payments_outlined, size: 14, color: AppColors.textSecondary),
              AppSpacing.gapHorizontalXxs,
              Expanded(
                child: Text(
                  '${booking.finalPriceFormatted} • ${booking.paymentMethod == PaymentCollectionMethod.directToShop ? "Direct to Shop" : "Prepaid Online"}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.caption(AppColors.textSecondary),
                ),
              ),
              AppSpacing.gapHorizontalXs,
              if (booking.bookingStatus == BookingLifecycleStatus.completed)
                Text(
                  'Est. Platform Fee: ${AppConstants.currencySymbol}${AppConstants.initialPlatformFee.toInt()}',
                  style: AppTypography.caption(AppColors.secondaryDark).copyWith(fontWeight: FontWeight.bold),
                )
              else if (booking.bookingStatus == BookingLifecycleStatus.cancelled) ...[
                if (booking.cancellationFeeEligible)
                  Text(
                    'Late Cancellation (Policy Eligible)',
                    style: AppTypography.caption(AppColors.warning).copyWith(fontWeight: FontWeight.bold),
                  )
                else
                  Text(
                    'No Fee (₹0)',
                    style: AppTypography.caption(AppColors.textDisabled),
                  ),
              ],
            ],
          ),

          // Cancellation note if cancelled
          if (booking.cancellationReason != null) ...[
            AppSpacing.gapVerticalXs,
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: AppColors.surfaceVariant,
                borderRadius: AppRadius.borderSmall,
              ),
              child: Row(
                children: [
                  const Icon(Icons.info_outline, size: 14, color: AppColors.textSecondary),
                  AppSpacing.gapHorizontalXs,
                  Expanded(
                    child: Text(
                      '${booking.cancelledBy == BookingCancellationParty.customer ? "Cancelled by Customer" : "Cancelled by Shop"} • ${booking.cancellationReason}',
                      style: AppTypography.caption(AppColors.textSecondary),
                    ),
                  ),
                ],
              ),
            ),
          ],

          // Action buttons depending on lifecycle status
          if (booking.canCheckIn ||
              booking.canStartService ||
              booking.canCompleteService ||
              booking.canAccept ||
              booking.canCancel ||
              (booking.bookingStatus == BookingLifecycleStatus.completed && booking.refundPaise == 0)) ...[
            AppSpacing.gapVerticalMd,
            _buildActionButtons(context, booking, notifier),
          ],
        ],
      ),
    );
  }

  Widget _buildActionButtons(
    BuildContext context,
    ShopBooking booking,
    ShopOwnerNotifier notifier,
  ) {
    final isBusy = ref.watch(shopOwnerProvider).isLoading;

    if (booking.bookingStatus == BookingLifecycleStatus.pending) {
      return Row(
        children: [
          Expanded(
            child: GlamOutlinedButton(
              label: 'Decline',
              icon: const Icon(Icons.close, size: 16),
              onPressed: isBusy ? null : () => _confirmCancelBooking(context, booking, notifier),
            ),
          ),
          AppSpacing.gapHorizontalSm,
          Expanded(
            child: GlamPrimaryButton(
              label: 'Accept Booking',
              icon: const Icon(Icons.check, size: 16),
              isLoading: isBusy,
              onPressed: isBusy
                  ? null
                  : () async {
                      final success = await notifier.acceptBooking(booking.id);
                      if (!context.mounted) return;
                      if (success) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('Accepted booking for ${booking.customerName}. Token assigned.')),
                        );
                      } else {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            backgroundColor: AppColors.error,
                            content: Text(ref.read(shopOwnerProvider).errorMessage ?? 'Failed to accept booking.'),
                          ),
                        );
                      }
                    },
            ),
          ),
        ],
      );
    }

    if (booking.canCompleteService) {
      return GlamPrimaryButton(
        label: 'Mark Service Completed',
        icon: const Icon(Icons.done_all, size: 18),
        isFullWidth: true,
        isLoading: isBusy,
        onPressed: isBusy ? null : () => _confirmCompleteBooking(context, booking, notifier),
      );
    }

    if (booking.canStartService) {
      return Row(
        children: [
          Expanded(
            child: GlamOutlinedButton(
              label: 'Cancel Booking',
              icon: const Icon(Icons.cancel_outlined, size: 16),
              onPressed: isBusy ? null : () => _confirmCancelBooking(context, booking, notifier),
            ),
          ),
          AppSpacing.gapHorizontalSm,
          Expanded(
            child: GlamPrimaryButton(
              label: 'Start Service',
              icon: const Icon(Icons.play_arrow_outlined, size: 18),
              isLoading: isBusy,
              onPressed: isBusy
                  ? null
                  : () async {
                      final success = await notifier.startService(booking.id);
                      if (!context.mounted) return;
                      if (success) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('Service started for Token ${booking.token} (${booking.customerName})')),
                        );
                      } else {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            backgroundColor: AppColors.error,
                            content: Text(ref.read(shopOwnerProvider).errorMessage ?? 'Failed to start service.'),
                          ),
                        );
                      }
                    },
            ),
          ),
        ],
      );
    }

    if (booking.canCheckIn) {
      return Row(
        children: [
          Expanded(
            child: GlamOutlinedButton(
              label: 'Cancel',
              icon: const Icon(Icons.close, size: 16),
              onPressed: isBusy ? null : () => _confirmCancelBooking(context, booking, notifier),
            ),
          ),
          AppSpacing.gapHorizontalSm,
          Expanded(
            child: GlamPrimaryButton(
              label: 'Check In Customer',
              icon: const Icon(Icons.how_to_reg, size: 18),
              isLoading: isBusy,
              onPressed: isBusy
                  ? null
                  : () async {
                      final success = await notifier.checkInCustomer(booking.id);
                      if (!context.mounted) return;
                      if (success) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('Checked in Token ${booking.token} (${booking.customerName}) to waiting queue')),
                        );
                      } else {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            backgroundColor: AppColors.error,
                            content: Text(ref.read(shopOwnerProvider).errorMessage ?? 'Failed to check in customer.'),
                          ),
                        );
                      }
                    },
            ),
          ),
        ],
      );
    }

    if (booking.bookingStatus == BookingLifecycleStatus.completed && booking.refundPaise == 0) {
      return Align(
        alignment: Alignment.centerRight,
        child: TextButton.icon(
          onPressed: () => _showRefundNoticeDialog(context, booking),
          icon: const Icon(Icons.info_outline, size: 16, color: AppColors.textSecondary),
          label: Text('Refund Info', style: AppTypography.button(AppColors.textSecondary)),
        ),
      );
    }

    return const SizedBox.shrink();
  }

  void _confirmCompleteBooking(
    BuildContext context,
    ShopBooking booking,
    ShopOwnerNotifier notifier,
  ) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Complete Service?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Complete service for Token ${booking.token} (${booking.customerName})?'),
            AppSpacing.gapVerticalSm,
            Text(
              'Booking Value: ${booking.finalPriceFormatted}',
              style: AppTypography.bodySmall(AppColors.textPrimary).copyWith(fontWeight: FontWeight.bold),
            ),
            Text(
              'Platform Fee (Policy Estimate): ${AppConstants.currencySymbol}${AppConstants.initialPlatformFee.toInt()}',
              style: AppTypography.bodySmall(AppColors.secondaryDark),
            ),
            AppSpacing.gapVerticalXs,
            Text(
              'This marks the service completed. The customer settles ${booking.finalPriceFormatted} directly at your counter.',
              style: AppTypography.caption(AppColors.textSecondary),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              Navigator.of(ctx).pop();
              final success = await notifier.completeService(booking.id);
              if (!context.mounted) return;
              if (success) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('Completed service for ${booking.customerName}. Revenue added.'),
                  ),
                );
              } else {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    backgroundColor: AppColors.error,
                    content: Text(ref.read(shopOwnerProvider).errorMessage ?? 'Failed to complete service.'),
                  ),
                );
              }
            },
            child: const Text('Confirm Completion'),
          ),
        ],
      ),
    );
  }

  void _confirmCancelBooking(
    BuildContext context,
    ShopBooking booking,
    ShopOwnerNotifier notifier,
  ) {
    final reasonController = TextEditingController(text: 'Cancelled by shop owner');
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Cancel Booking?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Are you sure you want to cancel booking for ${booking.customerName}?'),
            AppSpacing.gapVerticalXs,
            Text(
              'Note: Cancelled bookings incur NO platform fee.',
              style: AppTypography.caption(AppColors.textSecondary),
            ),
            AppSpacing.gapVerticalSm,
            TextField(
              controller: reasonController,
              decoration: const InputDecoration(
                labelText: 'Reason for cancellation',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Keep Booking'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.error),
            onPressed: () async {
              final reason = reasonController.text.trim();
              Navigator.of(ctx).pop();
              final success = await notifier.cancelBooking(booking.id, reason: reason);
              if (!context.mounted) return;
              if (success) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Cancelled booking for ${booking.customerName}. No fee charged.')),
                );
              } else {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    backgroundColor: AppColors.error,
                    content: Text(ref.read(shopOwnerProvider).errorMessage ?? 'Failed to cancel booking.'),
                  ),
                );
              }
            },
            child: const Text('Cancel Booking'),
          ),
        ],
      ),
    );
  }

  void _showRefundNoticeDialog(
    BuildContext context,
    ShopBooking booking,
  ) {
    final refundNoticeText = switch (booking.paymentMethod) {
      PaymentCollectionMethod.directToShop =>
        'This booking was scheduled for direct payment at your salon counter (Cash/UPI). GlamQ cannot verify offline payment exchanges or process refunds. Any agreed refund or price adjustment for Token ${booking.token} must be handled directly with the customer.',
      PaymentCollectionMethod.glamQCollected =>
        'This booking uses the historical GlamQ online-payment method. Online payment and in-app refund processing are currently unavailable. Check the actual payment arrangement before agreeing on any refund or adjustment for Token ${booking.token}.',
    };

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Refund Policy Notice'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Refund processing is not available yet.',
              style: AppTypography.bodyMedium(AppColors.textPrimary).copyWith(fontWeight: FontWeight.bold),
            ),
            AppSpacing.gapVerticalSm,
            Text(
              refundNoticeText,
              style: AppTypography.bodySmall(AppColors.textSecondary),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }
}
