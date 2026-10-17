import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_radius.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../app/theme/app_typography.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../shared/widgets/glam_card.dart';
import '../../../../shared/widgets/glam_section_header.dart';
import '../../../../shared/widgets/glam_status_chip.dart';
import '../../../shop_owner/presentation/providers/shop_owner_provider.dart';

/// Admin Analytics & Revenue Screen.
///
/// Provides insights into marketplace volume, category performance,
/// and authoritative platform fee collections.
class AdminAnalyticsScreen extends ConsumerWidget {
  const AdminAnalyticsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(shopOwnerProvider);
    final earnings = state.earningsSummary;
    final feeRupees = (state.platformFeePaise / 100).toInt();
    final cancelFeeRupees = AppConstants.initialCancellationFee.toInt();

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(
          'Analytics & Revenue',
          style: AppTypography.titleLarge(AppColors.textInverse).copyWith(fontWeight: FontWeight.bold),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.swap_horiz_outlined, color: AppColors.textInverse),
            tooltip: 'Switch Role',
            onPressed: () => context.go('/auth'),
          ),
        ],
      ),
      body: SafeArea(
        child: ResponsiveContainer(
          maxWidth: 680,
          child: ListView(
            padding: AppSpacing.screenPadding,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Expanded(
                    child: GlamSectionHeader(
                      title: 'Revenue Model',
                      subtitle: 'Shared domain fee policies for marketplace transactions',
                    ),
                  ),
                  const GlamStatusChip(
                    label: 'Demo State',
                    variant: GlamStatusVariant.info,
                  ),
                ],
              ),
              AppSpacing.gapVerticalSm,

              // Fee model card
              GlamCard(
                padding: AppSpacing.paddingAllMd,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Active Fee Policies',
                          style: AppTypography.titleMedium(AppColors.textPrimary),
                        ),
                        const GlamStatusChip(
                          label: 'Configured',
                          variant: GlamStatusVariant.success,
                        ),
                      ],
                    ),
                    AppSpacing.gapVerticalSm,
                    Text(
                      'Flat fee charged per completed logical booking + cancellation fee policy:',
                      style: AppTypography.bodySmall(AppColors.textSecondary),
                    ),
                    AppSpacing.gapVerticalSm,
                    Row(
                      children: [
                        Expanded(
                          child: Container(
                            padding: AppSpacing.paddingAllSm,
                            decoration: BoxDecoration(
                              color: AppColors.primaryContainer.withValues(alpha: 0.5),
                              borderRadius: AppRadius.borderSmall,
                            ),
                            child: Row(
                              children: [
                                const Icon(Icons.check_circle_outline, color: AppColors.primary, size: 18),
                                AppSpacing.gapHorizontalXs,
                                Expanded(
                                  child: Text(
                                    'Completion: ₹$feeRupees / booking',
                                    style: AppTypography.labelMedium(AppColors.primaryDark).copyWith(fontWeight: FontWeight.bold),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        AppSpacing.gapHorizontalSm,
                        Expanded(
                          child: Container(
                            padding: AppSpacing.paddingAllSm,
                            decoration: BoxDecoration(
                              color: AppColors.secondaryContainer.withValues(alpha: 0.5),
                              borderRadius: AppRadius.borderSmall,
                            ),
                            child: Row(
                              children: [
                                const Icon(Icons.policy_outlined, color: AppColors.secondaryDark, size: 18),
                                AppSpacing.gapHorizontalXs,
                                Expanded(
                                  child: Text(
                                    'Cancellation: ₹$cancelFeeRupees / cancel',
                                    style: AppTypography.labelMedium(AppColors.secondaryDark).copyWith(fontWeight: FontWeight.bold),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              AppSpacing.gapVerticalMd,

              const GlamSectionHeader(
                title: 'Authoritative Platform Revenue',
                subtitle: 'Mathematical reconciliation across all booking events',
              ),
              AppSpacing.gapVerticalSm,
              GlamCard(
                padding: AppSpacing.paddingAllMd,
                child: Column(
                  children: [
                    _buildLedgerRow(
                      'Platform Completion Fees (${earnings.completedBookingsCount} completed bookings × ₹$feeRupees)',
                      earnings.platformFeesFormatted,
                    ),
                    _buildLedgerRow(
                      'Customer Cancellation Fees (${earnings.cancellationFeesCount} eligible cancellations × ₹$cancelFeeRupees)',
                      earnings.cancellationFeesFormatted,
                    ),
                    if (earnings.totalPlatformFeeReversalsPaise > 0)
                      _buildLedgerRow(
                        'Fee Reversals / Refunds',
                        '-₹${(earnings.totalPlatformFeeReversalsPaise / 100).toInt()}',
                        isNegative: true,
                      ),
                    const Divider(height: 16),
                    _buildLedgerRow(
                      'Total Platform Revenue (Retained by GlamQ)',
                      earnings.totalPlatformRevenueFormatted,
                      isTotal: true,
                    ),
                    const Divider(height: 16),
                    _buildLedgerRow(
                      'Outstanding Merchant Fees (Direct-to-Shop collections)',
                      earnings.platformFeesOwedFormatted,
                    ),
                    _buildLedgerRow(
                      'Prepaid Online Collections (GlamQ-collected)',
                      earnings.glamQCollectedFormatted,
                    ),
                    _buildLedgerRow(
                      'Net Online Payout Liability to Merchant',
                      earnings.onlinePayoutFormatted,
                    ),
                  ],
                ),
              ),
              AppSpacing.gapVerticalLg,

              const GlamSectionHeader(
                title: 'Category Performance (MVP Scope)',
                subtitle: 'Live volume across active business models',
              ),
              AppSpacing.gapVerticalSm,
              GlamCard(
                padding: AppSpacing.paddingAllMd,
                child: Column(
                  children: [
                    _buildCategoryMetric(
                      category: 'Salon',
                      share: '45%',
                      volume: '144 bookings today',
                      icon: Icons.content_cut,
                      color: AppColors.primary,
                    ),
                    const Divider(height: 16),
                    _buildCategoryMetric(
                      category: 'Barber',
                      share: '38%',
                      volume: '122 bookings today',
                      icon: Icons.face,
                      color: AppColors.secondary,
                    ),
                    const Divider(height: 16),
                    _buildCategoryMetric(
                      category: 'Beauty Parlour',
                      share: '17%',
                      volume: '54 bookings today',
                      icon: Icons.spa,
                      color: AppColors.info,
                    ),
                  ],
                ),
              ),
              AppSpacing.gapVerticalLg,
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCategoryMetric({
    required String category,
    required String share,
    required String volume,
    required IconData icon,
    required Color color,
  }) {
    return Row(
      children: [
        CircleAvatar(
          backgroundColor: color.withValues(alpha: 0.15),
          foregroundColor: color,
          radius: 18,
          child: Icon(icon, size: 18),
        ),
        AppSpacing.gapHorizontalMd,
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(category, style: AppTypography.titleMedium(AppColors.textPrimary)),
              Text(volume, style: AppTypography.caption(AppColors.textSecondary)),
            ],
          ),
        ),
        Text(
          share,
          style: AppTypography.titleMedium(color).copyWith(fontWeight: FontWeight.bold),
        ),
      ],
    );
  }

  Widget _buildLedgerRow(String label, String value, {bool isTotal = false, bool isNegative = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(
              label,
              style: isTotal
                  ? AppTypography.titleSmall(AppColors.textPrimary).copyWith(fontWeight: FontWeight.bold)
                  : AppTypography.bodySmall(AppColors.textSecondary),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            value,
            style: isTotal
                ? AppTypography.titleMedium(AppColors.primary).copyWith(fontWeight: FontWeight.bold)
                : AppTypography.bodySmall(
                    isNegative ? AppColors.error : AppColors.textPrimary,
                  ).copyWith(fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}
