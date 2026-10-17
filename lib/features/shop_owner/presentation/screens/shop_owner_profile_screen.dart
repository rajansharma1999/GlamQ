import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../app/router.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_radius.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../app/theme/app_typography.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../shared/widgets/glam_button.dart';
import '../../../../shared/widgets/glam_card.dart';
import '../../../../shared/widgets/glam_section_header.dart';
import '../../../../shared/widgets/glam_status_chip.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';
import '../providers/shop_owner_provider.dart';

/// Shop Owner Profile & Storefront Configuration Screen.
///
/// Features:
/// - Honest demo profile status ("Demo Storefront • Local Prototype")
/// - Interactive detail viewers for Services & Prices, Staff Roster, Hours, and Photos
/// - Direct role-switcher shortcut to easily test customer, owner, and admin views
class ShopOwnerProfileScreen extends ConsumerWidget {
  const ShopOwnerProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(shopOwnerProvider);
    final authState = ref.watch(authControllerProvider);

    final isMock = state.isMockData;
    final hasShop = state.activeShopName != null && state.activeShopName!.isNotEmpty;
    final shopTitle = isMock
        ? 'Urban Gents Barber'
        : (hasShop ? state.activeShopName! : 'No Shop Associated');
    final shopSubtitle = isMock
        ? 'Salon & Barber • Managed by Ramesh'
        : (hasShop
            ? 'Verified Partner Salon • Managed by ${authState.userName}'
            : 'No registered storefront linked to this account');
    final statusChipLabel = isMock
        ? 'Demo Storefront (Mock)'
        : (hasShop ? 'Live Storefront' : 'Unlinked Account');
    final statusChipVariant = isMock
        ? GlamStatusVariant.info
        : (hasShop ? GlamStatusVariant.success : GlamStatusVariant.warning);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(
          'Shop Profile',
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
                // Shop Header Card
                GlamCard(
                  padding: AppSpacing.paddingAllLg,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 60,
                            height: 60,
                            decoration: BoxDecoration(
                              color: AppColors.primaryContainer,
                              borderRadius: AppRadius.borderMedium,
                            ),
                            child: const Icon(
                              Icons.storefront,
                              color: AppColors.primary,
                              size: 32,
                            ),
                          ),
                          AppSpacing.gapHorizontalMd,
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  shopTitle,
                                  style: AppTypography.titleLarge(AppColors.textPrimary),
                                ),
                                AppSpacing.gapVerticalXxs,
                                Text(
                                  shopSubtitle,
                                  style: AppTypography.bodySmall(AppColors.textSecondary),
                                ),
                                AppSpacing.gapVerticalXxs,
                                GlamStatusChip(
                                  label: statusChipLabel,
                                  variant: statusChipVariant,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const Divider(height: AppSpacing.lg),
                      if (isMock) ...[
                        _buildDetailRow(
                          Icons.location_on_outlined,
                          '124, 100ft Road, Indiranagar, Bengaluru, KA 560038',
                        ),
                        _buildDetailRow(Icons.phone_outlined, '+91 98765 00123'),
                        _buildDetailRow(
                          Icons.access_time_outlined,
                          '09:00 AM – 08:30 PM (Mon – Sun)',
                        ),
                        _buildDetailRow(
                          Icons.badge_outlined,
                          'GSTIN / Trade: 29AABCU9603R1ZM (Sample Demo)',
                        ),
                      ] else if (hasShop) ...[
                        _buildDetailRow(
                          Icons.store_outlined,
                          'Primary Storefront: ${state.activeShopName}',
                        ),
                        _buildDetailRow(
                          Icons.person_outline,
                          'Owner Account: ${authState.userName} (${authState.email ?? authState.phone ?? "Owner"})',
                        ),
                        _buildDetailRow(
                          Icons.verified_outlined,
                          'Server-verified shop ownership',
                        ),
                      ] else ...[
                        _buildDetailRow(
                          Icons.info_outline,
                          'This account does not currently have an approved shop linked.',
                        ),
                        _buildDetailRow(
                          Icons.contact_support_outlined,
                          'Contact partner-support@glamq.in to register or link your salon.',
                        ),
                      ],
                    ],
                  ),
                ),
                AppSpacing.gapVerticalLg,

                // STOREFRONT MANAGEMENT SECTIONS
                const GlamSectionHeader(
                  title: 'Shop Configuration & Catalog',
                  subtitle: 'Manage services, pricing, stylists, and working schedule',
                ),
                AppSpacing.gapVerticalSm,
                GlamCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      ListTile(
                        leading: const Icon(Icons.content_cut, color: AppColors.primary),
                        title: Text(
                          'Services & Prices (${state.serviceConfigs.length})',
                          style: AppTypography.titleMedium(AppColors.textPrimary),
                        ),
                        subtitle: Text(
                          'Haircut, Beard Sculpting, Facial, Spa...',
                          style: AppTypography.bodySmall(AppColors.textSecondary),
                        ),
                        trailing: const Icon(Icons.chevron_right, color: AppColors.textDisabled),
                        onTap: () => _showServicesModal(context, state),
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: const Icon(Icons.people_outline, color: AppColors.primary),
                        title: Text(
                          'Staff & Stylists (${state.staffMembers.length})',
                          style: AppTypography.titleMedium(AppColors.textPrimary),
                        ),
                        subtitle: Text(
                          'Rahul S. (On Duty), Amit K. (On Duty), Vikram P. (Off)',
                          style: AppTypography.bodySmall(AppColors.textSecondary),
                        ),
                        trailing: const Icon(Icons.chevron_right, color: AppColors.textDisabled),
                        onTap: () => _showStaffModal(context, state),
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: const Icon(Icons.access_time_filled, color: AppColors.primary),
                        title: Text(
                          'Working Hours & Breaks',
                          style: AppTypography.titleMedium(AppColors.textPrimary),
                        ),
                        subtitle: Text(
                          '09:00 AM – 08:30 PM • Lunch: 01:30 PM – 02:30 PM',
                          style: AppTypography.bodySmall(AppColors.textSecondary),
                        ),
                        trailing: const Icon(Icons.chevron_right, color: AppColors.textDisabled),
                        onTap: () => _showHoursModal(context),
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: const Icon(Icons.photo_library_outlined, color: AppColors.primary),
                        title: Text(
                          'Shop Photos (4)',
                          style: AppTypography.titleMedium(AppColors.textPrimary),
                        ),
                        subtitle: Text(
                          'Storefront, styling stations, and waiting area images',
                          style: AppTypography.bodySmall(AppColors.textSecondary),
                        ),
                        trailing: const Icon(Icons.chevron_right, color: AppColors.textDisabled),
                        onTap: () => _showPhotosModal(context),
                      ),
                    ],
                  ),
                ),
                AppSpacing.gapVerticalXl,

                // ROLE SWITCHER & SIGN OUT
                Row(
                  children: [
                    Expanded(
                      child: GlamOutlinedButton(
                        label: 'Switch Portal',
                        icon: const Icon(Icons.swap_horiz, size: 18),
                        onPressed: () => context.go('${AppRoutes.auth}?role=shop_owner'),
                      ),
                    ),
                    AppSpacing.gapHorizontalSm,
                    Expanded(
                      child: GlamOutlinedButton(
                        label: 'Sign Out',
                        icon: const Icon(Icons.logout, size: 18),
                        onPressed: () async {
                          await ref.read(authControllerProvider.notifier).logout();
                          if (context.mounted) {
                            context.go('${AppRoutes.auth}?role=shop_owner');
                          }
                        },
                      ),
                    ),
                  ],
                ),
                AppSpacing.gapVerticalXl,
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDetailRow(IconData icon, String text) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xxs),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: AppColors.textSecondary),
          AppSpacing.gapHorizontalXs,
          Expanded(
            child: Text(text, style: AppTypography.bodySmall(AppColors.textPrimary)),
          ),
        ],
      ),
    );
  }

  void _showServicesModal(BuildContext context, dynamic state) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.large)),
      ),
      builder: (ctx) => DraggableScrollableSheet(
        initialChildSize: 0.6,
        maxChildSize: 0.9,
        minChildSize: 0.4,
        expand: false,
        builder: (ctx, scrollController) => Padding(
          padding: AppSpacing.screenPadding,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Services Catalog & Pricing',
                style: AppTypography.titleLarge(AppColors.textPrimary),
              ),
              AppSpacing.gapVerticalXxs,
              Text(
                'Durations and prices configured for online booking and queue estimations',
                style: AppTypography.bodySmall(AppColors.textSecondary),
              ),
              const Divider(height: AppSpacing.lg),
              Expanded(
                child: ListView.separated(
                  controller: scrollController,
                  itemCount: state.serviceConfigs.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (ctx, index) {
                    final s = state.serviceConfigs[index];
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: CircleAvatar(
                        backgroundColor: AppColors.primaryContainer,
                        child: Text('${index + 1}', style: AppTypography.labelMedium(AppColors.primaryDark)),
                      ),
                      title: Text(s.name, style: AppTypography.titleSmall(AppColors.textPrimary)),
                      subtitle: Text('${s.durationMinutes} minutes • Category: ${s.category}'),
                      trailing: Text(
                        s.priceFormatted,
                        style: AppTypography.titleSmall(AppColors.primary).copyWith(fontWeight: FontWeight.bold),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showStaffModal(BuildContext context, dynamic state) {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.large)),
      ),
      builder: (ctx) => Padding(
        padding: AppSpacing.screenPadding,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Staff & Stylists Roster', style: AppTypography.titleLarge(AppColors.textPrimary)),
            AppSpacing.gapVerticalXxs,
            Text(
              'Assigned duty status, shifts, and station coverage',
              style: AppTypography.bodySmall(AppColors.textSecondary),
            ),
            const Divider(height: AppSpacing.lg),
            ...state.staffMembers.map((staff) {
              return ListTile(
                contentPadding: EdgeInsets.zero,
                leading: CircleAvatar(
                  backgroundColor: staff.isOnDuty ? AppColors.primaryContainer : AppColors.surfaceVariant,
                  child: Icon(
                    Icons.person,
                    color: staff.isOnDuty ? AppColors.primary : AppColors.textDisabled,
                  ),
                ),
                title: Text(staff.name, style: AppTypography.titleSmall(AppColors.textPrimary)),
                subtitle: Text('${staff.role} • Shift: 09:00 AM – 08:30 PM'),
                trailing: GlamStatusChip(
                  label: staff.isOnDuty ? 'On Duty' : 'Off Today',
                  variant: staff.isOnDuty ? GlamStatusVariant.success : GlamStatusVariant.neutral,
                ),
              );
            }),
            AppSpacing.gapVerticalMd,
          ],
        ),
      ),
    );
  }

  void _showHoursModal(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.large)),
      ),
      builder: (ctx) => Padding(
        padding: AppSpacing.screenPadding,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Operating Schedule', style: AppTypography.titleLarge(AppColors.textPrimary)),
            AppSpacing.gapVerticalXxs,
            Text(
              'Weekly operating schedule and scheduled break times',
              style: AppTypography.bodySmall(AppColors.textSecondary),
            ),
            const Divider(height: AppSpacing.lg),
            _buildScheduleRow('Monday – Friday', '09:00 AM – 08:30 PM', 'Open'),
            _buildScheduleRow('Saturday – Sunday', '08:30 AM – 09:00 PM', 'Open (Weekend rush)'),
            _buildScheduleRow('Daily Break', '01:30 PM – 02:30 PM', 'Shift handover & lunch'),
            AppSpacing.gapVerticalMd,
          ],
        ),
      ),
    );
  }

  void _showPhotosModal(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.large)),
      ),
      builder: (ctx) => Padding(
        padding: AppSpacing.screenPadding,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Storefront & Interior Photos', style: AppTypography.titleLarge(AppColors.textPrimary)),
            AppSpacing.gapVerticalXxs,
            Text('Gallery visible to customers on GlamQ discovery screens', style: AppTypography.bodySmall(AppColors.textSecondary)),
            const Divider(height: AppSpacing.lg),
            Row(
              children: [
                _buildPhotoPlaceholder('Store Front'),
                AppSpacing.gapHorizontalSm,
                _buildPhotoPlaceholder('Styling Stations'),
                AppSpacing.gapHorizontalSm,
                _buildPhotoPlaceholder('Waiting Area'),
              ],
            ),
            AppSpacing.gapVerticalLg,
          ],
        ),
      ),
    );
  }

  Widget _buildScheduleRow(String day, String time, String note) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(day, style: AppTypography.titleSmall(AppColors.textPrimary)),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(time, style: AppTypography.bodySmall(AppColors.primary).copyWith(fontWeight: FontWeight.w600)),
              Text(note, style: AppTypography.caption(AppColors.textSecondary)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPhotoPlaceholder(String label) {
    return Expanded(
      child: Container(
        height: 80,
        decoration: BoxDecoration(
          color: AppColors.surfaceVariant,
          borderRadius: AppRadius.borderMedium,
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.image_outlined, color: AppColors.textSecondary, size: 24),
            AppSpacing.gapVerticalXxs,
            Text(
              label,
              style: AppTypography.caption(AppColors.textSecondary),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
