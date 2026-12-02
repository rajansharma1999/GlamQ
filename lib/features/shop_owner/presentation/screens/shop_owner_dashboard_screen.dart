import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../app/router.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_radius.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../app/theme/app_typography.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../core/utils/scheduling_timezone_utils.dart';
import '../../../../shared/widgets/glam_button.dart';
import '../../../../shared/widgets/glam_card.dart';
import '../../../../shared/widgets/glam_empty_state.dart';
import '../../../../shared/widgets/glam_section_header.dart';
import '../../../../shared/widgets/glam_status_chip.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';
import '../../domain/models/shop_booking.dart';
import '../providers/shop_owner_provider.dart';

/// Shop Owner Operational Dashboard Screen.
///
/// Features:
/// - Real-time operational metrics derived from the central [shopOwnerProvider]
/// - Dynamic Next Customer card with state-specific lifecycle CTAs (Check In, Start, Complete)
/// - Transparent gross vs platform fee vs net shop amounts with demo data badges
/// - Seamless shortcuts to Bookings, Slots, and Earnings tabs
class ShopOwnerDashboardScreen extends ConsumerWidget {
  const ShopOwnerDashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(shopOwnerProvider);
    final authState = ref.watch(authControllerProvider);
    final notifier = ref.read(shopOwnerProvider.notifier);
    final earnings = state.earningsSummary;
    final nextCustomer = state.nextEligibleCustomer;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(
          'Shop Dashboard',
          style: AppTypography.titleLarge(AppColors.textInverse).copyWith(fontWeight: FontWeight.bold),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.logout, color: AppColors.textInverse),
            tooltip: 'Sign Out',
            onPressed: () async {
              await ref.read(authControllerProvider.notifier).logout();
              if (context.mounted) {
                context.go('/auth?role=shop_owner');
              }
            },
          ),
          IconButton(
            icon: const Icon(Icons.swap_horiz_outlined, color: AppColors.textInverse),
            tooltip: 'Switch Role / Portal',
            onPressed: () => context.go('/auth?role=shop_owner'),
          ),
        ],
      ),
      body: SafeArea(
        child: ResponsiveContainer(
          maxWidth: 680,
          child: RefreshIndicator(
            onRefresh: () => ref.read(shopOwnerProvider.notifier).refreshBookings(),
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: AppSpacing.screenPadding,
              child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // 1. SHOP IDENTITY & OPERATING STATUS
                Builder(
                  builder: (context) {
                    final hasShop = state.activeShopName != null && state.activeShopName!.isNotEmpty;
                    final shopDisplayName = hasShop ? state.activeShopName! : 'No Shop Associated';
                    final subtitle = hasShop
                        ? (state.isMockData
                            ? '124, 100ft Road, Indiranagar • Ramesh (Owner)'
                            : 'Owner: ${authState.userName}')
                        : 'No registered storefront linked to this account';
                    final modeLabel = state.isMockData ? 'Demo Mode' : 'Live Mode';
                    final statusLabel = hasShop ? 'Open Today' : 'Unlinked';
                    final statusVariant = hasShop ? GlamStatusVariant.success : GlamStatusVariant.neutral;

                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        GlamCard(
                          padding: AppSpacing.paddingAllMd,
                          child: Row(
                            children: [
                              Container(
                                width: 52,
                                height: 52,
                                decoration: BoxDecoration(
                                  color: AppColors.primaryContainer,
                                  borderRadius: AppRadius.borderMedium,
                                ),
                                child: const Icon(Icons.storefront, color: AppColors.primary, size: 28),
                              ),
                              AppSpacing.gapHorizontalMd,
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      shopDisplayName,
                                      style: AppTypography.titleMedium(AppColors.textPrimary),
                                    ),
                                    AppSpacing.gapVerticalXxs,
                                    Text(
                                      subtitle,
                                      style: AppTypography.bodySmall(AppColors.textSecondary),
                                    ),
                                  ],
                                ),
                              ),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  GlamStatusChip(
                                    label: statusLabel,
                                    variant: statusVariant,
                                  ),
                                  AppSpacing.gapVerticalXxs,
                                  Text(
                                    modeLabel,
                                    style: AppTypography.caption(AppColors.textDisabled),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        if (state.errorMessage != null) ...[
                          AppSpacing.gapVerticalSm,
                          Container(
                            padding: AppSpacing.paddingAllSm,
                            decoration: BoxDecoration(
                              color: AppColors.error.withValues(alpha: 0.1),
                              borderRadius: AppRadius.borderSmall,
                              border: Border.all(color: AppColors.error.withValues(alpha: 0.3)),
                            ),
                            child: Row(
                              children: [
                                const Icon(Icons.error_outline, color: AppColors.error, size: 18),
                                AppSpacing.gapHorizontalSm,
                                Expanded(
                                  child: Text(
                                    state.errorMessage!,
                                    style: AppTypography.bodySmall(AppColors.error),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                        if (!state.timezoneConfirmed) ...[
                          AppSpacing.gapVerticalSm,
                          _buildTimezoneConfirmationBanner(context, ref, state),
                        ],
                        if (!state.operatingHoursConfirmed) ...[
                          AppSpacing.gapVerticalSm,
                          _buildOperatingHoursConfirmationBanner(context, ref, state),
                        ],
                      ],
                    );
                  },
                ),
                AppSpacing.gapVerticalLg,

                // 2. TODAY'S OPERATIONAL SUMMARY
                const GlamSectionHeader(
                  title: "Today's Operational Summary",
                  subtitle: 'Logical bookings vs service item volume',
                ),
                AppSpacing.gapVerticalSm,

                // Row 1: Queue and In-Service
                Row(
                  children: [
                    _buildMetricCard(
                      label: 'Waiting in Queue',
                      value: '${state.waitingCount}',
                      subtitle: state.waitingCount == 1 ? '1 customer waiting' : '${state.waitingCount} customers waiting',
                      icon: Icons.hourglass_top,
                      color: AppColors.warning,
                    ),
                    AppSpacing.gapHorizontalSm,
                    _buildMetricCard(
                      label: 'Active in Service',
                      value: '${state.inServiceCount}',
                      subtitle: state.inServiceCount == 1 ? '1 active turn' : '${state.inServiceCount} active turns',
                      icon: Icons.content_cut,
                      color: AppColors.primary,
                    ),
                  ],
                ),
                AppSpacing.gapVerticalSm,

                // Row 2: Bookings vs Completed (with multi-service breakdown)
                Row(
                  children: [
                    _buildMetricCard(
                      label: "Today's Bookings",
                      value: '${state.todayBookings.length}',
                      subtitle: '${state.todayBookings.fold<int>(0, (s, b) => s + b.serviceItemCount)} services total',
                      icon: Icons.calendar_today_outlined,
                      color: AppColors.secondaryDark,
                    ),
                    AppSpacing.gapHorizontalSm,
                    _buildMetricCard(
                      label: 'Completed Bookings',
                      value: '${state.completedTodayCount}',
                      subtitle: '${state.todayCompletedServiceItemsCount} services delivered',
                      icon: Icons.check_circle_outline,
                      color: AppColors.success,
                    ),
                  ],
                ),
                AppSpacing.gapVerticalLg,

                // 3. FINALIZED FINANCIAL SUMMARY
                const GlamSectionHeader(
                  title: 'Finalized Financial Summary',
                  subtitle: 'Calculated strictly from eligible completed bookings',
                ),
                AppSpacing.gapVerticalSm,
                GlamCard(
                  padding: AppSpacing.paddingAllMd,
                  color: AppColors.primaryContainer.withValues(alpha: 0.35),
                  borderColor: AppColors.primary.withValues(alpha: 0.25),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'ESTIMATED SHOP EARNINGS',
                            style: AppTypography.labelSmall(AppColors.primaryDark).copyWith(
                              fontWeight: FontWeight.bold,
                              letterSpacing: 0.5,
                            ),
                          ),
                          GlamStatusChip(
                            label: '${earnings.completedBookingsCount} Completed',
                            variant: GlamStatusVariant.success,
                          ),
                        ],
                      ),
                      AppSpacing.gapVerticalXs,
                      Text(
                        earnings.netShopEarningsFormatted,
                        style: AppTypography.displayMedium(AppColors.primary).copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      AppSpacing.gapVerticalXxs,
                      Text(
                        'Booking-based estimate only. Not a verified bank balance.',
                        style: AppTypography.caption(AppColors.textDisabled),
                      ),
                      AppSpacing.gapVerticalXs,
                      const Divider(height: 1),
                      AppSpacing.gapVerticalXs,
                      _buildSummaryLine(
                        'Gross Service Value (${earnings.completedServiceItemsCount} services)',
                        earnings.grossServiceValueFormatted,
                      ),
                      if (earnings.totalDiscountsPaise > 0)
                        _buildSummaryLine(
                          'Discounts Deducted',
                          '-${earnings.discountsFormatted}',
                          isNegative: true,
                        ),
                      if (earnings.totalRefundsPaise > 0)
                        _buildSummaryLine(
                          'Refunds Deducted',
                          '-${earnings.totalRefundsFormatted}',
                          isNegative: true,
                        ),
                      _buildSummaryLine(
                        earnings.totalPlatformFeesPaise > 0
                            ? 'Platform Fees (Recorded)'
                            : 'Platform Fees (Recorded: ₹0)',
                        earnings.totalPlatformFeesPaise > 0
                            ? '-${earnings.platformFeesFormatted}'
                            : '₹0',
                        isNegative: earnings.totalPlatformFeesPaise > 0,
                      ),
                      if (earnings.cancellationFeesPaise > 0) ...[
                        AppSpacing.gapVerticalXxs,
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: AppColors.surfaceVariant,
                            borderRadius: AppRadius.borderSmall,
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.policy_outlined, size: 13, color: AppColors.textSecondary),
                              AppSpacing.gapHorizontalXxs,
                              Expanded(
                                child: Text(
                                  'Cancellation Fee Estimate: ${earnings.cancellationFeesFormatted} (${earnings.cancellationFeesCount} eligible) • Policy candidate (uncollected)',
                                  style: AppTypography.caption(AppColors.textSecondary),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      AppSpacing.gapVerticalXs,
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton.icon(
                          onPressed: () => context.go('/shop-owner/earnings'),
                          icon: const Icon(Icons.arrow_forward, size: 14),
                          label: Text('View Detailed Ledger', style: AppTypography.caption(AppColors.primaryDark)),
                        ),
                      ),
                    ],
                  ),
                ),
                AppSpacing.gapVerticalLg,

                // 4. ESTIMATED REVENUE (SEPARATE SECTION, NEVER COMBINED)
                const GlamSectionHeader(
                  title: 'Estimated Revenue Pipeline',
                  subtitle: 'Pipeline forecast from eligible upcoming appointments',
                ),
                AppSpacing.gapVerticalSm,
                GlamCard(
                  padding: AppSpacing.paddingAllMd,
                  child: Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: AppColors.secondaryContainer,
                          borderRadius: AppRadius.borderMedium,
                        ),
                        child: const Icon(Icons.trending_up, color: AppColors.secondaryDark, size: 22),
                      ),
                      AppSpacing.gapHorizontalMd,
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Estimated Forecast (Upcoming)',
                              style: AppTypography.bodySmall(AppColors.textSecondary),
                            ),
                            AppSpacing.gapVerticalXxs,
                            Text(
                              earnings.estimatedRevenueFormatted,
                              style: AppTypography.titleLarge(AppColors.textPrimary).copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            AppSpacing.gapVerticalXxs,
                            Text(
                              'From ${earnings.estimatedBookingsCount} upcoming bookings • Finalized upon completion',
                              style: AppTypography.caption(AppColors.textDisabled),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                AppSpacing.gapVerticalLg,

                // 5. NEXT IN QUEUE & OPERATIONAL ACTIONS
                const GlamSectionHeader(
                  title: 'Next in Queue',
                  subtitle: 'Immediate customer arrival and turn status',
                ),
                AppSpacing.gapVerticalSm,

                if (nextCustomer != null)
                  _buildNextCustomerCard(context, nextCustomer, notifier, state)
                else
                  const GlamEmptyState(
                    icon: Icons.check_circle_outline,
                    title: 'Queue is Clear',
                    description: 'No customers are currently waiting or in service. Check Bookings for upcoming slots.',
                  ),

                AppSpacing.gapVerticalXl,

                // QUICK OPERATIONAL SHORTCUTS
                const GlamSectionHeader(
                  title: 'Quick Actions',
                  subtitle: 'Jump to workspace management areas',
                ),
                AppSpacing.gapVerticalSm,
                GlamCard(
                  padding: EdgeInsets.zero,
                  child: Row(
                    children: [
                      Expanded(
                        child: TextButton.icon(
                          onPressed: () => context.go('/shop-owner/bookings'),
                          icon: const Icon(Icons.calendar_month, color: AppColors.primary),
                          label: Text(
                            'Bookings (${state.todayBookings.length})',
                            style: AppTypography.button(AppColors.primary),
                          ),
                        ),
                      ),
                      Container(width: 1, height: 28, color: AppColors.divider),
                      Expanded(
                        child: TextButton.icon(
                          onPressed: () => context.go('/shop-owner/slots'),
                          icon: const Icon(Icons.schedule, color: AppColors.primary),
                          label: Text(
                            'Manage Slots',
                            style: AppTypography.button(AppColors.primary),
                          ),
                        ),
                      ),
                      Container(width: 1, height: 28, color: AppColors.divider),
                      Expanded(
                        child: TextButton.icon(
                          onPressed: () => context.go('/shop-owner/earnings'),
                          icon: const Icon(Icons.receipt_long, color: AppColors.primary),
                          label: Text(
                            'View Earnings',
                            style: AppTypography.button(AppColors.primary),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                AppSpacing.gapVerticalXl,
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

  Widget _buildMetricCard({
    required String label,
    required String value,
    required String subtitle,
    required IconData icon,
    required Color color,
  }) {
    return Expanded(
      child: GlamCard(
        padding: AppSpacing.paddingAllMd,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.labelSmall(AppColors.textSecondary),
                  ),
                ),
                Icon(icon, color: color, size: 18),
              ],
            ),
            AppSpacing.gapVerticalXs,
            Text(
              value,
              style: AppTypography.titleLarge(AppColors.textPrimary).copyWith(fontWeight: FontWeight.bold),
            ),
            AppSpacing.gapVerticalXxs,
            Text(
              subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.caption(AppColors.textDisabled),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNextCustomerCard(
    BuildContext context,
    ShopBooking booking,
    ShopOwnerNotifier notifier,
    ShopOwnerState state,
  ) {
    final bool isInService = booking.queueStatus == QueueLifecycleStatus.inService;
    final bool isWaiting = booking.queueStatus == QueueLifecycleStatus.waiting;

    GlamStatusVariant statusVariant;
    String statusLabel;
    if (isInService) {
      statusVariant = GlamStatusVariant.info;
      statusLabel = 'In Service';
    } else if (isWaiting) {
      statusVariant = GlamStatusVariant.warning;
      statusLabel = 'Arrived / Waiting';
    } else {
      statusVariant = GlamStatusVariant.neutral;
      statusLabel = 'Upcoming Confirmed';
    }

    return GlamCard(
      borderColor: isInService
          ? AppColors.primary.withValues(alpha: 0.5)
          : AppColors.secondary.withValues(alpha: 0.5),
      color: isInService
          ? AppColors.primaryContainer.withValues(alpha: 0.15)
          : AppColors.secondaryContainer.withValues(alpha: 0.15),
      padding: AppSpacing.paddingAllMd,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: isInService ? AppColors.primary : AppColors.secondaryDark,
                        borderRadius: AppRadius.borderSmall,
                      ),
                      child: Text(
                        'TOKEN ${booking.token}',
                        style: AppTypography.labelSmall(AppColors.textInverse).copyWith(fontWeight: FontWeight.bold),
                      ),
                    ),
                    AppSpacing.gapHorizontalSm,
                    Expanded(
                      child: Text(
                        booking.customerName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.titleMedium(AppColors.textPrimary),
                      ),
                    ),
                  ],
                ),
              ),
              AppSpacing.gapHorizontalXs,
              GlamStatusChip(
                label: statusLabel,
                variant: statusVariant,
              ),
            ],
          ),
          const Divider(height: AppSpacing.lg),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppSpacing.md,
            runSpacing: AppSpacing.xs,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.content_cut, size: 16, color: AppColors.textSecondary),
                  AppSpacing.gapHorizontalXs,
                  Text(
                    '${booking.serviceName} (${booking.serviceDurationMinutes}m)',
                    style: AppTypography.bodySmall(AppColors.textPrimary),
                  ),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.person_outline, size: 16, color: AppColors.textSecondary),
                  AppSpacing.gapHorizontalXs,
                  Text(
                    'Stylist: ${booking.stylistName}',
                    style: AppTypography.bodySmall(AppColors.textSecondary),
                  ),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.payments_outlined, size: 16, color: AppColors.textSecondary),
                  AppSpacing.gapHorizontalXs,
                  Text(
                    '${booking.finalPriceFormatted} (${booking.paymentMethod.displayName})',
                    style: AppTypography.caption(AppColors.textSecondary),
                  ),
                ],
              ),
            ],
          ),
          if (booking.items.length > 1) ...[
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: booking.items
                  .map((i) => Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: AppColors.primaryContainer.withValues(alpha: 0.3),
                          borderRadius: AppRadius.borderSmall,
                        ),
                        child: Text(
                          '${i.serviceName} (${i.durationMinutes}m • ${i.priceFormatted})',
                          style: AppTypography.caption(AppColors.primaryDark)
                              .copyWith(fontSize: 10, fontWeight: FontWeight.w600),
                        ),
                      ))
                  .toList(),
            ),
            AppSpacing.gapVerticalXs,
          ],
          AppSpacing.gapVerticalMd,

          // Action buttons depending on current lifecycle
          Row(
            children: [
              Expanded(
                child: GlamOutlinedButton(
                  label: 'View Booking',
                  icon: const Icon(Icons.info_outline, size: 16),
                  onPressed: () => context.go('/shop-owner/bookings'),
                ),
              ),
              AppSpacing.gapHorizontalSm,
              Expanded(
                child: _buildPrimaryActionButton(context, booking, notifier, state),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryLine(String label, String value, {bool isNegative = false, Color? color}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(
              label,
              style: AppTypography.caption(AppColors.textSecondary),
            ),
          ),
          Text(
            value,
            style: AppTypography.caption(
              color ?? (isNegative ? AppColors.error : AppColors.textPrimary),
            ).copyWith(fontWeight: FontWeight.bold),
          ),
        ],
      ),
    );
  }

  Widget _buildPrimaryActionButton(
    BuildContext context,
    ShopBooking booking,
    ShopOwnerNotifier notifier,
    ShopOwnerState state,
  ) {
    final isBusy = state.isLoading;

    if (booking.canCompleteService) {
      return GlamPrimaryButton(
        label: isBusy ? 'Processing...' : 'Complete Service',
        icon: const Icon(Icons.done_all, size: 18),
        isLoading: isBusy,
        onPressed: isBusy ? null : () => _confirmCompleteService(context, booking, notifier, state),
      );
    } else if (booking.canStartService) {
      return GlamPrimaryButton(
        label: isBusy ? 'Starting...' : 'Start Service',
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
                      content: Text(state.errorMessage ?? 'Failed to start service.'),
                    ),
                  );
                }
              },
      );
    } else if (booking.canCheckIn) {
      return GlamPrimaryButton(
        label: isBusy ? 'Checking in...' : 'Check In Customer',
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
                      content: Text(state.errorMessage ?? 'Failed to check in customer.'),
                    ),
                  );
                }
              },
      );
    } else {
      return GlamPrimaryButton(
        label: 'View Details',
        icon: const Icon(Icons.arrow_forward, size: 18),
        onPressed: () => context.go('/shop-owner/bookings'),
      );
    }
  }

  void _confirmCompleteService(
    BuildContext context,
    ShopBooking booking,
    ShopOwnerNotifier notifier,
    ShopOwnerState state,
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
              'Platform Fee (Fallback Estimate): ${AppConstants.currencySymbol}${AppConstants.initialPlatformFee.toInt()}',
              style: AppTypography.bodySmall(AppColors.secondaryDark),
            ),
            AppSpacing.gapVerticalXs,
            Text(
              'This marks the service completed. The customer settles payment directly at your counter.',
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
                    content: Text(
                      'Service completed for ${booking.customerName}. Revenue updated by ${booking.finalPriceFormatted}.',
                    ),
                  ),
                );
              } else {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    backgroundColor: AppColors.error,
                    content: Text(state.errorMessage ?? 'Failed to complete service.'),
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

  Widget _buildTimezoneConfirmationBanner(
    BuildContext context,
    WidgetRef ref,
    ShopOwnerState state,
  ) {
    return Container(
      padding: AppSpacing.paddingAllMd,
      decoration: BoxDecoration(
        color: AppColors.warning.withValues(alpha: 0.1),
        borderRadius: AppRadius.borderMedium,
        border: Border.all(color: AppColors.warning.withValues(alpha: 0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.warning_amber_rounded, color: AppColors.warning, size: 24),
              AppSpacing.gapHorizontalSm,
              Expanded(
                child: Text(
                  'Action Required: Confirm Salon Timezone',
                  style: AppTypography.titleSmall(AppColors.textPrimary).copyWith(fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
          AppSpacing.gapVerticalXs,
          Text(
            'Current default: ${state.timezone}. Customer appointment scheduling is paused until you confirm this matches your physical salon location.',
            style: AppTypography.bodySmall(AppColors.textSecondary),
          ),
          AppSpacing.gapVerticalSm,
          Align(
            alignment: Alignment.centerRight,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.warning,
                foregroundColor: AppColors.textInverse,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                shape: RoundedRectangleBorder(borderRadius: AppRadius.borderSmall),
              ),
              icon: const Icon(Icons.check_circle_outline, size: 18),
              label: const Text('Confirm Timezone'),
              onPressed: () => _showTimezoneConfirmationDialog(context, ref, state),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOperatingHoursConfirmationBanner(
    BuildContext context,
    WidgetRef ref,
    ShopOwnerState state,
  ) {
    return Container(
      padding: AppSpacing.paddingAllMd,
      decoration: BoxDecoration(
        color: AppColors.warning.withValues(alpha: 0.1),
        borderRadius: AppRadius.borderMedium,
        border: Border.all(color: AppColors.warning.withValues(alpha: 0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.access_time_outlined, color: AppColors.warning, size: 24),
              AppSpacing.gapHorizontalSm,
              Expanded(
                child: Text(
                  'Operating Hours Not Confirmed',
                  style: AppTypography.titleSmall(AppColors.textPrimary).copyWith(fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
          AppSpacing.gapVerticalXs,
          Text(
            'Customer appointment bookings are paused until you set and confirm your 7-day weekly schedule.',
            style: AppTypography.bodySmall(AppColors.textSecondary),
          ),
          AppSpacing.gapVerticalSm,
          Align(
            alignment: Alignment.centerRight,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.warning,
                foregroundColor: AppColors.textInverse,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                shape: RoundedRectangleBorder(borderRadius: AppRadius.borderSmall),
              ),
              icon: const Icon(Icons.edit_calendar_outlined, size: 18),
              label: const Text('Configure Weekly Hours'),
              onPressed: () => context.push(AppRoutes.shopOwnerOperatingHours),
            ),
          ),
        ],
      ),
    );
  }

  void _showTimezoneConfirmationDialog(
    BuildContext context,
    WidgetRef ref,
    ShopOwnerState state,
  ) {
    String selectedTimezone = state.timezone;
    final supportedTimezones = [
      'Asia/Kolkata',
      'Asia/Dubai',
      'Asia/Singapore',
      'Europe/London',
      'America/New_York',
      'Australia/Sydney',
      'UTC',
    ];

    showDialog(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setState) {
          final localPreview = SchedulingTimezoneUtils.toShopLocalTime(DateTime.now().toUtc(), selectedTimezone);
          final formattedTime = '${localPreview.hour.toString().padLeft(2, '0')}:${localPreview.minute.toString().padLeft(2, '0')}';

          return AlertDialog(
            title: const Text('Confirm Salon Timezone'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Select your salon\'s physical location timezone. Customer appointment slots and daily queue tokens are calculated based on this setting.',
                  style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  initialValue: supportedTimezones.contains(selectedTimezone) ? selectedTimezone : 'Asia/Kolkata',
                  decoration: const InputDecoration(
                    labelText: 'IANA Timezone',
                    border: OutlineInputBorder(),
                  ),
                  items: supportedTimezones.map((tz) {
                    return DropdownMenuItem(
                      value: tz,
                      child: Text(tz),
                    );
                  }).toList(),
                  onChanged: (val) {
                    if (val != null) {
                      setState(() => selectedTimezone = val);
                    }
                  },
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.access_time, size: 20, color: AppColors.primary),
                      const SizedBox(width: 8),
                      Text('Current salon time: $formattedTime ($selectedTimezone)'),
                    ],
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogCtx),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                onPressed: () async {
                  await ref.read(shopOwnerProvider.notifier).confirmShopTimezone(selectedTimezone);
                  if (dialogCtx.mounted) {
                    Navigator.pop(dialogCtx);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Timezone confirmed as $selectedTimezone. Scheduling active.')),
                    );
                  }
                },
                child: const Text('Confirm & Activate'),
              ),
            ],
          );
        },
      ),
    );
  }
}
