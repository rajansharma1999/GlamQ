import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../app/theme/app_typography.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../shared/widgets/glam_card.dart';
import '../../../../shared/widgets/glam_section_header.dart';
import '../../../../shared/widgets/glam_status_chip.dart';
import '../../../shop_owner/domain/models/shop_booking.dart';
import '../../../shop_owner/presentation/providers/shop_owner_provider.dart';
import '../providers/admin_applications_provider.dart';

/// Admin Dashboard Screen showing marketplace health, approvals, and platform financials.
class AdminDashboardScreen extends ConsumerWidget {
  const AdminDashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(shopOwnerProvider);
    final adminAppState = ref.watch(adminApplicationsProvider);
    final pendingCount = adminAppState.pendingCount;
    final earnings = state.earningsSummary;
    final completedBookings = state.bookings
        .where((b) => b.bookingStatus == BookingLifecycleStatus.completed)
        .length;
    final totalBookings = state.bookings.length;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(
          'Admin Dashboard',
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
          child: SingleChildScrollView(
            padding: AppSpacing.screenPadding,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Expanded(
                      child: GlamSectionHeader(
                        title: 'Platform Overview',
                        subtitle: 'Real-time marketplace health & platform revenues',
                      ),
                    ),
                    const GlamStatusChip(
                      label: 'Demo State',
                      variant: GlamStatusVariant.info,
                    ),
                  ],
                ),
                AppSpacing.gapVerticalSm,
                Row(
                  children: [
                    _buildStatCard('Active Shops', '48', Icons.storefront, AppColors.primary),
                    AppSpacing.gapHorizontalSm,
                    _buildStatCard('Pending Approvals', '$pendingCount', Icons.pending_actions, AppColors.warning),
                  ],
                ),
                AppSpacing.gapVerticalSm,
                Row(
                  children: [
                    _buildStatCard(
                      'Total Bookings',
                      '$totalBookings',
                      Icons.calendar_today,
                      AppColors.info,
                      subtitle: '$completedBookings completed today',
                    ),
                    AppSpacing.gapHorizontalSm,
                    _buildStatCard(
                      'Platform Revenue',
                      earnings.totalPlatformRevenueFormatted,
                      Icons.currency_rupee,
                      AppColors.success,
                      subtitle: '₹8/comp (${earnings.platformFeesFormatted}) + ₹2/cancel (${earnings.cancellationFeesFormatted})',
                    ),
                  ],
                ),
                AppSpacing.gapVerticalSm,
                Row(
                  children: [
                    _buildStatCard(
                      'Outstanding Fees',
                      earnings.platformFeesOwedFormatted,
                      Icons.account_balance_wallet_outlined,
                      AppColors.secondaryDark,
                      subtitle: 'Direct-to-shop platform fee liability',
                    ),
                    AppSpacing.gapHorizontalSm,
                    _buildStatCard(
                      'Online Payout Due',
                      earnings.onlinePayoutFormatted,
                      Icons.payments_outlined,
                      AppColors.primary,
                      subtitle: 'GlamQ prepaid payout liability',
                    ),
                  ],
                ),
                AppSpacing.gapVerticalXl,

                const GlamSectionHeader(
                  title: 'Quick Navigation',
                  subtitle: 'Administrative management modules',
                ),
                AppSpacing.gapVerticalSm,
                GlamCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      ListTile(
                        leading: const Icon(Icons.verified_outlined, color: AppColors.primary),
                        title: Text('Shop Approvals Queue ($pendingCount)', style: AppTypography.titleMedium(AppColors.textPrimary)),
                        subtitle: Text('Review KYC, business registration & hours', style: AppTypography.bodySmall(AppColors.textSecondary)),
                        trailing: const Icon(Icons.chevron_right, color: AppColors.textDisabled),
                        onTap: () => context.go('/admin/shops'),
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: const Icon(Icons.people_outline, color: AppColors.primary),
                        title: Text('User Management', style: AppTypography.titleMedium(AppColors.textPrimary)),
                        subtitle: Text('Manage customers, stylists & merchant profiles', style: AppTypography.bodySmall(AppColors.textSecondary)),
                        trailing: const Icon(Icons.chevron_right, color: AppColors.textDisabled),
                        onTap: () => context.go('/admin/users'),
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: const Icon(Icons.analytics_outlined, color: AppColors.primary),
                        title: Text('Platform Fee & Analytics', style: AppTypography.titleMedium(AppColors.textPrimary)),
                        subtitle: Text('Platform commission ledger & growth metrics', style: AppTypography.bodySmall(AppColors.textSecondary)),
                        trailing: const Icon(Icons.chevron_right, color: AppColors.textDisabled),
                        onTap: () => context.go('/admin/analytics'),
                      ),
                    ],
                  ),
                ),
                AppSpacing.gapVerticalLg,
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStatCard(String label, String value, IconData icon, Color color, {String? subtitle}) {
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
                    style: AppTypography.bodySmall(AppColors.textSecondary),
                  ),
                ),
                Icon(icon, color: color, size: 20),
              ],
            ),
            AppSpacing.gapVerticalXs,
            Text(value, style: AppTypography.titleLarge(AppColors.textPrimary).copyWith(fontWeight: FontWeight.bold)),
            if (subtitle != null) ...[
              AppSpacing.gapVerticalXxs,
              Text(subtitle, style: AppTypography.caption(AppColors.textSecondary)),
            ],
          ],
        ),
      ),
    );
  }
}
