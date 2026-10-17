import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../app/theme/app_typography.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../shared/widgets/glam_button.dart';
import '../../../../shared/widgets/glam_card.dart';
import '../../../../shared/widgets/glam_status_chip.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';

/// Customer Profile & Preferences Screen.
///
/// Features:
/// - High-contrast navy app bar with white title
/// - Real authenticated customer details (Name, Phone/Email)
/// - Required account options (Saved Shops, Addresses, Alerts, Help)
/// - Real Supabase logout action
/// - Discreet developer role switch in footer
class CustomerProfileScreen extends ConsumerWidget {
  const CustomerProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authState = ref.watch(authControllerProvider);
    final initialLetter = authState.userName.isNotEmpty
        ? authState.userName[0].toUpperCase()
        : 'C';
    final contactDetail = authState.phone ?? authState.email ?? '+91 98765 00001';

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(
          'Profile',
          style: AppTypography.titleLarge(AppColors.textInverse).copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      body: SafeArea(
        child: ResponsiveContainer(
          maxWidth: 1040,
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.md,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // 1. Customer User Card
                GlamCard(
                  padding: AppSpacing.paddingAllLg,
                  child: Row(
                    children: [
                      Container(
                        width: 60,
                        height: 60,
                        decoration: const BoxDecoration(
                          color: AppColors.primaryContainer,
                          shape: BoxShape.circle,
                        ),
                        child: Center(
                          child: Text(
                            initialLetter,
                            style: AppTypography.displaySmall(AppColors.primary).copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                      AppSpacing.gapHorizontalMd,
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              authState.userName,
                              style: AppTypography.headlineSmall(AppColors.textPrimary).copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            AppSpacing.gapVerticalXxs,
                            Text(
                              contactDetail,
                              style: AppTypography.bodyMedium(AppColors.textSecondary),
                            ),
                            AppSpacing.gapVerticalXxs,
                            GlamStatusChip(
                              label: authState.isAuthenticated
                                  ? (authState.userId != null ? 'Verified Account' : 'Customer Account')
                                  : 'Guest Account',
                              variant: authState.isAuthenticated
                                  ? GlamStatusVariant.info
                                  : GlamStatusVariant.neutral,
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.edit_outlined, color: AppColors.primary),
                        tooltip: 'Edit Profile',
                        onPressed: () {},
                      ),
                    ],
                  ),
                ),
                AppSpacing.gapVerticalLg,

                // 2. Account Preferences & Support Options
                GlamCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      _buildProfileItem(
                        icon: Icons.storefront_outlined,
                        title: 'Saved Shops',
                        subtitle: 'Quick access to your favorite shops',
                        onTap: () {},
                      ),
                      const Divider(height: 1),
                      _buildProfileItem(
                        icon: Icons.location_on_outlined,
                        title: 'Saved Addresses',
                        subtitle: 'Home, work, and frequent areas',
                        onTap: () {},
                      ),
                      const Divider(height: 1),
                      _buildProfileItem(
                        icon: Icons.notifications_none_outlined,
                        title: 'Notifications & Turn Alerts',
                        subtitle: 'Booking and turn updates',
                        onTap: () {},
                      ),
                      const Divider(height: 1),
                      _buildProfileItem(
                        icon: Icons.help_outline,
                        title: 'Help & Support',
                        subtitle: 'FAQs, contact support, disputes',
                        onTap: () {},
                      ),
                    ],
                  ),
                ),
                AppSpacing.gapVerticalXl,

                // 3. Log Out Button
                GlamOutlinedButton(
                  label: 'Log Out',
                  icon: const Icon(Icons.logout, size: 18),
                  onPressed: () async {
                    await ref.read(authControllerProvider.notifier).logout();
                    if (context.mounted) {
                      context.go('/auth');
                    }
                  },
                ),
                AppSpacing.gapVerticalLg,

                // 4. Discreet Developer Mode Switcher (Quiet footer for demo switching)
                Center(
                  child: TextButton.icon(
                    onPressed: () => context.go('/auth'),
                    icon: const Icon(Icons.developer_mode, size: 14, color: AppColors.textDisabled),
                    label: Text(
                      'Development Mode: Switch Role',
                      style: AppTypography.caption(AppColors.textDisabled),
                    ),
                  ),
                ),

                // Bottom safe space
                const SizedBox(height: 64),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildProfileItem({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return ListTile(
      leading: Icon(icon, color: AppColors.primary),
      title: Text(
        title,
        style: AppTypography.titleMedium(AppColors.textPrimary).copyWith(
          fontWeight: FontWeight.w600,
        ),
      ),
      subtitle: Text(
        subtitle,
        style: AppTypography.bodySmall(AppColors.textSecondary),
      ),
      trailing: const Icon(Icons.chevron_right, size: 20, color: AppColors.textDisabled),
      onTap: onTap,
    );
  }
}
