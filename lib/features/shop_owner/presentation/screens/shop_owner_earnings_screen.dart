import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_radius.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../app/theme/app_typography.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../shared/widgets/glam_card.dart';
import '../../../../shared/widgets/glam_section_header.dart';
import '../../../../shared/widgets/glam_status_chip.dart';
import '../../domain/models/shop_booking.dart';
import '../../domain/models/shop_earnings.dart';
import '../providers/shop_owner_provider.dart';

/// Shop Owner Transparent Earnings & Revenue Screen.
///
/// Features:
/// - Date range filter (Today, 7 Days, 30 Days, All Time)
/// - Strict GlamQ financial terminology (Gross service value, Net service sales, Platform fees, Cancellation fees, Net shop earnings)
/// - Clearly separated finalized totals from estimated upcoming amounts
/// - Platform Fee (₹8 per completed booking) vs Cancellation Fee (₹2 per eligible cancellation)
/// - Multi-service booking support with itemized service list in transaction ledger
/// - Direct-to-Shop vs GlamQ Online payment channels and settlement tracking
class ShopOwnerEarningsScreen extends ConsumerWidget {
  const ShopOwnerEarningsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(shopOwnerProvider);
    final notifier = ref.read(shopOwnerProvider.notifier);
    final earnings = state.earningsSummary;
    final feeRupees = (state.platformFeePaise / 100).toInt();
    final cancelFeeRupees = AppConstants.initialCancellationFee.toInt();

    // Transactions in ledger (completed and cancelled bookings within active date filter)
    final ledgerBookings = state.bookings.where((b) {
      if (b.bookingStatus != BookingLifecycleStatus.completed &&
          b.bookingStatus != BookingLifecycleStatus.cancelled) {
        return false;
      }
      return ShopEarningsSummary.matchesDateFilter(b, state.earningsDateFilter);
    }).toList();

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(
          'Earnings & Revenue',
          style: AppTypography.titleLarge(AppColors.textInverse).copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      body: SafeArea(
        child: ResponsiveContainer(
          maxWidth: 680,
          child: SingleChildScrollView(
            padding: AppSpacing.screenPadding,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // 1. DATE RANGE FILTER CHIPS
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: EarningsDateFilter.values.map((filter) {
                      final isSelected = state.earningsDateFilter == filter;
                      return Padding(
                        padding: const EdgeInsets.only(right: AppSpacing.xs),
                        child: FilterChip(
                          label: Text(filter.label),
                          selected: isSelected,
                          backgroundColor: AppColors.surface,
                          selectedColor: AppColors.primaryContainer,
                          side: BorderSide(
                            color: isSelected ? AppColors.primary : AppColors.border,
                            width: 1,
                          ),
                          checkmarkColor: AppColors.primary,
                          labelStyle: AppTypography.labelSmall(
                            isSelected ? AppColors.primaryDark : AppColors.textPrimary,
                          ).copyWith(
                            fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                          ),
                          onSelected: (_) => notifier.setEarningsDateFilter(filter),
                        ),
                      );
                    }).toList(),
                  ),
                ),
                AppSpacing.gapVerticalMd,

                // 2. TOP HIGHLIGHT CARD: FINALIZED NET SHOP EARNINGS
                GlamCard(
                  padding: AppSpacing.paddingAllLg,
                  color: AppColors.primaryContainer.withValues(alpha: 0.35),
                  borderColor: AppColors.primary.withValues(alpha: 0.25),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              "ESTIMATED SHOP EARNINGS (${state.earningsDateFilter.label.toUpperCase()})",
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.labelSmall(AppColors.primaryDark).copyWith(
                                letterSpacing: 0.5,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          GlamStatusChip(
                            label: '${earnings.completedBookingsCount} Completed',
                            variant: GlamStatusVariant.success,
                          ),
                        ],
                      ),
                      AppSpacing.gapVerticalSm,
                      Text(
                        earnings.netShopEarningsFormatted,
                        style: AppTypography.displayMedium(AppColors.primary).copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      AppSpacing.gapVerticalXxs,
                      Text(
                        'Booking-based estimate only. Not a verified bank balance or payout.',
                        style: AppTypography.caption(AppColors.textDisabled),
                      ),
                      AppSpacing.gapVerticalXxs,
                      Text(
                        'Gross Service Value: ${earnings.grossServiceValueFormatted} • Platform Fees: -${earnings.platformFeesFormatted}',
                        style: AppTypography.bodySmall(AppColors.textSecondary),
                      ),
                      if (earnings.cancellationFeesPaise > 0)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(
                            'Cancellation Fee Policy Estimate: ${earnings.cancellationFeesFormatted} (${earnings.cancellationFeesCount} eligible cancellations — policy candidate)',
                            style: AppTypography.caption(AppColors.textSecondary),
                          ),
                        ),
                      if (earnings.totalRefundsPaise > 0)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(
                            'Refund amount reflected in estimate: -${earnings.totalRefundsFormatted}',
                            style: AppTypography.caption(AppColors.error),
                          ),
                        ),
                    ],
                  ),
                ),
                AppSpacing.gapVerticalLg,

                // 3. ESTIMATED REVENUE FORECAST (SEPARATE FROM FINALIZED)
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
                        child: const Icon(Icons.show_chart, color: AppColors.secondaryDark, size: 22),
                      ),
                      AppSpacing.gapHorizontalMd,
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Estimated Revenue (Upcoming Pipeline)',
                              style: AppTypography.labelMedium(AppColors.textSecondary),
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
                              'Forecast from ${earnings.estimatedBookingsCount} upcoming bookings. Finalized only upon completion.',
                              style: AppTypography.caption(AppColors.textDisabled),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                AppSpacing.gapVerticalLg,

                // 4. PAYMENT COLLECTION CHANNELS
                const GlamSectionHeader(
                  title: 'Payment Channel Breakdown',
                  subtitle: 'Direct counter settlement vs online status',
                ),
                AppSpacing.gapVerticalSm,
                Row(
                  children: [
                    _buildChannelCard(
                      title: 'Direct-to-Shop',
                      subtitle: 'Counter Cash / UPI',
                      collectedAmount: earnings.directToShopCollectedFormatted,
                      feeNote: 'Direct customer counter settlement',
                      icon: Icons.storefront_outlined,
                      accentColor: AppColors.primary,
                    ),
                    AppSpacing.gapHorizontalSm,
                    _buildChannelCard(
                      title: 'Online Payment',
                      subtitle: 'Gateway Inactive',
                      collectedAmount: 'Unavailable',
                      feeNote: 'Online payments are not available yet.',
                      icon: Icons.credit_card_outlined,
                      accentColor: AppColors.textDisabled,
                    ),
                  ],
                ),
                AppSpacing.gapVerticalXl,

                // 5. PLATFORM FEE & CANCELLATION FEE POLICY BREAKDOWN
                const GlamSectionHeader(
                  title: 'Platform Fee & Policy Summary',
                  subtitle: 'Transparent calculations based on GlamQ policies',
                ),
                AppSpacing.gapVerticalSm,
                GlamCard(
                  padding: AppSpacing.paddingAllMd,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: AppSpacing.sm,
                        runSpacing: AppSpacing.xs,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.receipt_outlined, color: AppColors.secondary, size: 20),
                              AppSpacing.gapHorizontalXs,
                              Text(
                                'Fee Policies',
                                style: AppTypography.titleSmall(AppColors.textPrimary),
                              ),
                            ],
                          ),
                          Text(
                            'Platform: ₹$feeRupees • Cancel: ₹$cancelFeeRupees',
                            style: AppTypography.labelMedium(AppColors.secondaryDark).copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                      const Divider(height: AppSpacing.lg),
                      _buildFeeRow(
                        'Gross Service Value (${earnings.completedServiceItemsCount} services across ${earnings.completedBookingsCount} bookings)',
                        earnings.grossServiceValueFormatted,
                      ),
                      if (earnings.totalDiscountsPaise > 0)
                        _buildFeeRow(
                          'Discounts Deducted',
                          '-${earnings.discountsFormatted}',
                          isNegative: true,
                        ),
                      if (earnings.totalRefundsPaise > 0)
                        _buildFeeRow(
                          'Refunds Deducted',
                          '-${earnings.totalRefundsFormatted}',
                          isNegative: true,
                        ),
                      _buildFeeRow(
                        earnings.totalPlatformFeesPaise > 0
                            ? 'Platform Fees (Recorded)'
                            : 'Platform Fees (Recorded: ₹0)',
                        earnings.totalPlatformFeesPaise > 0
                            ? '-${earnings.platformFeesFormatted}'
                            : '₹0',
                        isNegative: earnings.totalPlatformFeesPaise > 0,
                      ),
                      const Divider(height: AppSpacing.md),
                      _buildFeeRow(
                        'Estimated Shop Earnings',
                        earnings.netShopEarningsFormatted,
                        isTotal: true,
                      ),
                      AppSpacing.gapVerticalSm,
                      Container(
                        padding: AppSpacing.paddingAllSm,
                        decoration: BoxDecoration(
                          color: AppColors.surfaceVariant,
                          borderRadius: AppRadius.borderMedium,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Icon(Icons.info_outline, size: 14, color: AppColors.textSecondary),
                                AppSpacing.gapHorizontalXs,
                                Expanded(
                                  child: Text(
                                    'Standard platform fee: ₹$feeRupees per completed booking (development fallback estimate; not actively collected). Recorded transaction totals reflect actual charged amounts.',
                                    style: AppTypography.caption(AppColors.textSecondary),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                const Icon(Icons.policy_outlined, size: 14, color: AppColors.textSecondary),
                                AppSpacing.gapHorizontalXs,
                                Expanded(
                                  child: Text(
                                    'Cancellation Fee Policy: ₹$cancelFeeRupees candidate estimate for eligible cancellations. Fee is currently uncollected and not retained from merchants.',
                                    style: AppTypography.caption(AppColors.textSecondary),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                AppSpacing.gapVerticalXl,

                // 6. MULTI-SERVICE TRANSACTION LEDGER
                GlamSectionHeader(
                  title: 'Transaction Ledger (${state.earningsDateFilter.label})',
                  subtitle: 'Itemized bookings contributing to finalized earnings',
                ),
                AppSpacing.gapVerticalSm,

                if (ledgerBookings.isEmpty)
                  GlamCard(
                    padding: AppSpacing.paddingAllLg,
                    child: Center(
                      child: Text(
                        'No transactions recorded for ${state.earningsDateFilter.label}.',
                        style: AppTypography.bodySmall(AppColors.textSecondary),
                      ),
                    ),
                  )
                else
                  GlamCard(
                    padding: EdgeInsets.zero,
                    child: ListView.separated(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: ledgerBookings.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (context, index) {
                        final b = ledgerBookings[index];
                        final isDirect = b.paymentMethod == PaymentCollectionMethod.directToShop;
                        final isCompleted = b.bookingStatus == BookingLifecycleStatus.completed;
                        final isCancelled = b.bookingStatus == BookingLifecycleStatus.cancelled;

                        return ExpansionTile(
                          shape: const Border(),
                          collapsedShape: const Border(),
                          leading: CircleAvatar(
                            backgroundColor: isDirect
                                ? AppColors.primaryContainer
                                : AppColors.secondaryContainer,
                            child: Icon(
                              isCancelled
                                  ? Icons.cancel_outlined
                                  : (isDirect ? Icons.storefront : Icons.credit_card),
                              color: isCancelled
                                  ? AppColors.error
                                  : (isDirect ? AppColors.primary : AppColors.secondaryDark),
                              size: 18,
                            ),
                          ),
                          title: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Text(
                                  '${b.customerName} (${b.token})',
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTypography.titleSmall(AppColors.textPrimary).copyWith(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                b.finalPriceFormatted,
                                style: AppTypography.titleSmall(AppColors.textPrimary).copyWith(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              AppSpacing.gapVerticalXxs,
                              Text(
                                '${b.serviceName} (${b.totalDurationMinutes}m)',
                                style: AppTypography.bodySmall(AppColors.textSecondary),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              AppSpacing.gapVerticalXxs,
                              Wrap(
                                alignment: WrapAlignment.spaceBetween,
                                runSpacing: 4,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Text(
                                    b.paymentMethod.displayName,
                                    style: AppTypography.caption(AppColors.textDisabled),
                                  ),
                                  if (isCompleted)
                                    Text(
                                      b.platformFeePaise > 0
                                          ? 'Platform Fee: ${b.platformFeeFormatted}'
                                          : 'Platform Fee: ₹0 (Recorded)',
                                      style: AppTypography.caption(AppColors.secondaryDark),
                                    )
                                  else if (isCancelled)
                                    Text(
                                      b.cancellationFeeEligible
                                          ? 'Cancel Fee: ${b.cancellationFeeFormatted}'
                                          : 'No Fee (₹0)',
                                      style: AppTypography.caption(
                                        b.cancellationFeeEligible ? AppColors.error : AppColors.textDisabled,
                                      ).copyWith(fontWeight: FontWeight.bold),
                                    ),
                                ],
                              ),
                            ],
                          ),
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: 8),
                              color: AppColors.surfaceVariant.withValues(alpha: 0.4),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Service Breakdown (${b.serviceItemCount} items):',
                                    style: AppTypography.caption(AppColors.textSecondary).copyWith(
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  ...b.items.map(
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
                                            style: AppTypography.caption(AppColors.textPrimary),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  const Divider(height: 8),
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text('Status:', style: AppTypography.caption(AppColors.textDisabled)),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          isCompleted ? 'Completed' : 'Cancelled (${b.cancellationReason ?? "No reason"})',
                                          textAlign: TextAlign.end,
                                          overflow: TextOverflow.ellipsis,
                                          style: AppTypography.caption(
                                            isCompleted ? AppColors.success : AppColors.error,
                                          ).copyWith(fontWeight: FontWeight.bold),
                                        ),
                                      ),
                                    ],
                                  ),
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text('Settlement:', style: AppTypography.caption(AppColors.textDisabled)),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          isDirect ? 'Direct Counter (Customer pays salon directly)' : 'Online payments are not available yet',
                                          textAlign: TextAlign.end,
                                          overflow: TextOverflow.ellipsis,
                                          style: AppTypography.caption(AppColors.textSecondary),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                AppSpacing.gapVerticalXl,
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildChannelCard({
    required String title,
    required String subtitle,
    required String collectedAmount,
    required String feeNote,
    required IconData icon,
    required Color accentColor,
  }) {
    return Expanded(
      child: GlamCard(
        padding: AppSpacing.paddingAllMd,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: accentColor, size: 20),
                AppSpacing.gapHorizontalXs,
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.labelMedium(AppColors.textPrimary).copyWith(fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
            AppSpacing.gapVerticalXxs,
            Text(subtitle, style: AppTypography.caption(AppColors.textDisabled)),
            AppSpacing.gapVerticalSm,
            Text(
              collectedAmount,
              style: AppTypography.titleLarge(AppColors.textPrimary).copyWith(fontWeight: FontWeight.bold),
            ),
            AppSpacing.gapVerticalXxs,
            Text(
              feeNote,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.caption(accentColor),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFeeRow(
    String label,
    String value, {
    bool isTotal = false,
    bool isNegative = false,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xxs),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(
              label,
              style: isTotal
                  ? AppTypography.titleSmall(AppColors.textPrimary)
                  : AppTypography.bodySmall(AppColors.textSecondary),
            ),
          ),
          Text(
            value,
            style: isTotal
                ? AppTypography.titleMedium(AppColors.primary).copyWith(fontWeight: FontWeight.bold)
                : AppTypography.bodySmall(
                    isNegative ? AppColors.error : AppColors.textPrimary,
                  ),
          ),
        ],
      ),
    );
  }
}
