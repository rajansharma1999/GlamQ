import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../app/router.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_radius.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../app/theme/app_typography.dart';
import '../../../../app/theme/theme_mode_provider.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../shared/widgets/glam_button.dart';
import '../../../../shared/widgets/glam_card.dart';
import '../../../../shared/widgets/glam_status_chip.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';
import '../providers/customer_address_provider.dart';
import '../providers/customer_saved_shops_provider.dart';

/// Customer Profile & Account Management Hub for GlamQ.
///
/// Features:
/// - High-contrast navy app bar with white title
/// - Real authenticated customer details (Name, Verified Email & Phone)
/// - Clearly labelled Edit Profile action
/// - Quick account summary counters (Saved Shops, Addresses, Alerts)
/// - Grouped navigation to Saved Shops, Addresses, Notifications, Security, and Help
/// - Confirmed Sign Out workflow
/// - Discreet developer role switch in footer
class CustomerProfileScreen extends ConsumerWidget {
  const CustomerProfileScreen({super.key});

  void _confirmSignOut(BuildContext context, WidgetRef ref) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Sign Out?'),
        content: const Text(
          'Are you sure you want to sign out of your GlamQ customer account?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () async {
              Navigator.of(ctx).pop();
              await ref.read(authControllerProvider.notifier).logout();
              if (context.mounted) {
                context.go('/auth');
              }
            },
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            child: const Text('Sign Out'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authState = ref.watch(authControllerProvider);
    final savedShops = ref.watch(customerSavedShopsProvider);
    final savedAddresses = ref.watch(customerAddressesProvider);
    final themeMode = ref.watch(themeModeProvider);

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
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: AppSpacing.md),
            child: Center(
              child: GlamStatusChip(
                label: authState.isAuthenticated
                    ? (authState.userId != null && !authState.isMockSession
                        ? 'Live Session'
                        : 'Demo Account')
                    : 'Guest',
                variant: authState.isAuthenticated
                    ? GlamStatusVariant.info
                    : GlamStatusVariant.neutral,
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: ResponsiveContainer(
          maxWidth: 800,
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
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 64,
                            height: 64,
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
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 4,
                                  children: [
                                    if (authState.email != null)
                                      GlamStatusChip(
                                        label: authState.isEmailVerified
                                            ? 'Email Verified'
                                            : 'Email Pending',
                                        variant: authState.isEmailVerified
                                            ? GlamStatusVariant.success
                                            : GlamStatusVariant.warning,
                                      ),
                                    if (authState.phone != null)
                                      GlamStatusChip(
                                        label: authState.isPhoneVerified
                                            ? 'Phone Verified'
                                            : 'Unverified Phone',
                                        variant: authState.isPhoneVerified
                                            ? GlamStatusVariant.success
                                            : GlamStatusVariant.neutral,
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      AppSpacing.gapVerticalMd,
                      const Divider(height: 1),
                      AppSpacing.gapVerticalSm,
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton.icon(
                          icon: const Icon(Icons.edit_outlined, size: 16, color: AppColors.primary),
                          label: const Text('Edit Profile Details'),
                          onPressed: () => context.push(AppRoutes.customerEditProfile),
                        ),
                      ),
                    ],
                  ),
                ),
                AppSpacing.gapVerticalMd,

                // 2. Quick Account Metrics Row
                Row(
                  children: [
                    Expanded(
                      child: _buildMetricCard(
                        context,
                        icon: Icons.favorite_outline,
                        label: 'Favorites',
                        value: '${savedShops.length}',
                        onTap: () => context.push(AppRoutes.customerSavedShops),
                      ),
                    ),
                    AppSpacing.gapHorizontalSm,
                    Expanded(
                      child: _buildMetricCard(
                        context,
                        icon: Icons.location_on_outlined,
                        label: 'Addresses',
                        value: '${savedAddresses.length}',
                        onTap: () => context.push(AppRoutes.customerAddresses),
                      ),
                    ),
                    AppSpacing.gapHorizontalSm,
                    Expanded(
                      child: _buildMetricCard(
                        context,
                        icon: Icons.notifications_none_outlined,
                        label: 'Turn Alerts',
                        value: 'Active',
                        onTap: () => context.push(AppRoutes.customerNotifications),
                      ),
                    ),
                  ],
                ),
                AppSpacing.gapVerticalLg,

                // 3. Grouped Options: Account & Preferences
                Text(
                  'Account & Preferences',
                  style: AppTypography.titleMedium(AppColors.textPrimary).copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                AppSpacing.gapVerticalXs,
                GlamCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      _buildProfileItem(
                        icon: Icons.storefront_outlined,
                        title: 'Saved Shops',
                        subtitle: savedShops.isEmpty
                            ? 'No favorite salons saved yet'
                            : '${savedShops.length} saved salons & grooming spots',
                        onTap: () => context.push(AppRoutes.customerSavedShops),
                      ),
                      const Divider(height: 1),
                      _buildProfileItem(
                        icon: Icons.location_on_outlined,
                        title: 'Saved Addresses',
                        subtitle: savedAddresses.isEmpty
                            ? 'Manage home, work, and frequent areas'
                            : '${savedAddresses.length} saved addresses (Default: ${savedAddresses.firstWhere((a) => a.isDefault, orElse: () => savedAddresses.first).label})',
                        onTap: () => context.push(AppRoutes.customerAddresses),
                      ),
                      const Divider(height: 1),
                      _buildProfileItem(
                        icon: Icons.notifications_none_outlined,
                        title: 'Notifications & Turn Alerts',
                        subtitle: 'Queue alerts, appointment reminders, and receipts',
                        onTap: () => context.push(AppRoutes.customerNotifications),
                      ),
                    ],
                  ),
                ),
                AppSpacing.gapVerticalLg,

                // 4. Grouped Options: Security & Support
                Text(
                  'Security & Support',
                  style: AppTypography.titleMedium(AppColors.textPrimary).copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                AppSpacing.gapVerticalXs,
                GlamCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      _buildProfileItem(
                        icon: Icons.security_outlined,
                        title: 'Login & Security',
                        subtitle: 'Password, account deletion, and credentials',
                        onTap: () => context.push(AppRoutes.customerSecurity),
                      ),
                      const Divider(height: 1),
                      _buildProfileItem(
                        icon: Icons.help_outline,
                        title: 'Help & Support',
                        subtitle: 'FAQs, contact support desk, report a problem',
                        onTap: () => context.push(AppRoutes.customerHelp),
                      ),
                    ],
                  ),
                ),
                AppSpacing.gapVerticalLg,

                // 5. Grouped Options: App Preferences
                Text(
                  'App Preferences',
                  style: AppTypography.titleMedium(AppColors.textPrimary).copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                AppSpacing.gapVerticalXs,
                GlamCard(
                  padding: AppSpacing.paddingAllMd,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.palette_outlined, size: 20, color: AppColors.primary),
                          AppSpacing.gapHorizontalSm,
                          Text(
                            'Appearance',
                            style: AppTypography.titleSmall(AppColors.textPrimary).copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                      AppSpacing.gapVerticalSm,
                      SizedBox(
                        width: double.infinity,
                        child: SegmentedButton<ThemeMode>(
                          segments: const [
                            ButtonSegment<ThemeMode>(
                              value: ThemeMode.system,
                              label: Text('System'),
                              icon: Icon(Icons.brightness_auto_outlined, size: 16),
                            ),
                            ButtonSegment<ThemeMode>(
                              value: ThemeMode.light,
                              label: Text('Light'),
                              icon: Icon(Icons.light_mode_outlined, size: 16),
                            ),
                            ButtonSegment<ThemeMode>(
                              value: ThemeMode.dark,
                              label: Text('Dark'),
                              icon: Icon(Icons.dark_mode_outlined, size: 16),
                            ),
                          ],
                          selected: {themeMode},
                          onSelectionChanged: (newSelection) {
                            ref.read(themeModeProvider.notifier).setThemeMode(newSelection.first);
                          },
                        ),
                      ),
                      AppSpacing.gapVerticalMd,
                      const Divider(height: 1),
                      AppSpacing.gapVerticalSm,
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'App Version',
                            style: AppTypography.bodySmall(AppColors.textSecondary),
                          ),
                          Text(
                            AppConstants.appVersionDisplay,
                            style: AppTypography.caption(AppColors.textDisabled),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                AppSpacing.gapVerticalXl,

                // 6. Sign Out Button
                GlamOutlinedButton(
                  label: 'Sign Out',
                  icon: const Icon(Icons.logout, size: 18),
                  onPressed: () => _confirmSignOut(context, ref),
                ),
                AppSpacing.gapVerticalLg,

                // 6. Discreet Developer Mode Switcher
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

  Widget _buildMetricCard(
    BuildContext context, {
    required IconData icon,
    required String label,
    required String value,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: AppRadius.borderMedium,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: AppSpacing.md),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: AppRadius.borderMedium,
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          children: [
            Icon(icon, size: 22, color: AppColors.primary),
            AppSpacing.gapVerticalXs,
            Text(
              value,
              style: AppTypography.titleMedium(AppColors.textPrimary).copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            Text(
              label,
              style: AppTypography.caption(AppColors.textSecondary),
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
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
