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
import '../providers/shop_owner_provider.dart';

/// Central Settings & Account Hub for Shop Owners.
///
/// Sections:
/// - Storefront Identity & Status Header
/// - Account & Security (Owner password and credentials)
/// - Business Management (Storefront details, operating hours)
/// - App Preferences (Shared System/Light/Dark theme, version label)
/// - Partner Help & Support (Verified contact, merchant FAQs)
/// - Confirmed Sign-Out Workflow
class ShopOwnerSettingsScreen extends ConsumerWidget {
  const ShopOwnerSettingsScreen({super.key});

  void _confirmSignOut(BuildContext context, WidgetRef ref) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Sign Out of Shop Portal?'),
        content: const Text(
          'Are you sure you want to sign out of your GlamQ partner account?\n\n'
          'Your active storefront, bookings, and queue progress will remain preserved on the server.',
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
                context.go('${AppRoutes.auth}?role=shop_owner');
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
    final shopState = ref.watch(shopOwnerProvider);
    final themeMode = ref.watch(themeModeProvider);

    final isMock = shopState.isMockData;
    final hasShop = shopState.activeShopName != null && shopState.activeShopName!.isNotEmpty;
    final shopTitle = isMock
        ? 'Urban Gents Barber'
        : (hasShop ? shopState.activeShopName! : 'No Storefront Associated');
    final ownerSubtitle = authState.email ?? authState.phone ?? 'Verified Partner';

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(
          'Shop Settings',
          style: AppTypography.titleLarge(AppColors.textInverse).copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      body: SafeArea(
        child: ResponsiveContainer(
          maxWidth: 680,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // 1. Storefront & Owner Identity Card
                GlamCard(
                  padding: AppSpacing.paddingAllLg,
                  child: Row(
                    children: [
                      Container(
                        width: 56,
                        height: 56,
                        decoration: BoxDecoration(
                          color: AppColors.primaryContainer,
                          borderRadius: AppRadius.borderMedium,
                        ),
                        child: const Icon(
                          Icons.storefront,
                          color: AppColors.primary,
                          size: 28,
                        ),
                      ),
                      AppSpacing.gapHorizontalMd,
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              shopTitle,
                              style: AppTypography.titleMedium(AppColors.textPrimary).copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            AppSpacing.gapVerticalXxs,
                            Text(
                              'Managed by ${authState.userName} • $ownerSubtitle',
                              style: AppTypography.caption(AppColors.textSecondary),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            AppSpacing.gapVerticalXxs,
                            GlamStatusChip(
                              label: isMock
                                  ? 'Demo Storefront (Mock)'
                                  : (hasShop ? 'Live Storefront' : 'Unlinked Account'),
                              variant: isMock
                                  ? GlamStatusVariant.info
                                  : (hasShop ? GlamStatusVariant.success : GlamStatusVariant.warning),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                AppSpacing.gapVerticalLg,

                // 2. Account & Security
                Text(
                  'Account & Security',
                  style: AppTypography.titleMedium(AppColors.textPrimary).copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                AppSpacing.gapVerticalXs,
                GlamCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      _buildSettingsTile(
                        icon: Icons.security_outlined,
                        title: 'Login & Security',
                        subtitle: 'Update password, view registered credentials',
                        onTap: () => context.push(AppRoutes.shopOwnerSecurity),
                      ),
                      const Divider(height: 1),
                      _buildSettingsTile(
                        icon: Icons.badge_outlined,
                        title: 'Owner Profile & Storefront Details',
                        subtitle: 'Update shop name, address, description, and amenities',
                        onTap: () => context.push(AppRoutes.shopOwnerEditProfile),
                      ),
                    ],
                  ),
                ),
                AppSpacing.gapVerticalLg,

                // 3. Business Management
                Text(
                  'Business Management',
                  style: AppTypography.titleMedium(AppColors.textPrimary).copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                AppSpacing.gapVerticalXs,
                GlamCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      _buildSettingsTile(
                        icon: Icons.access_time_outlined,
                        title: 'Weekly Operating Hours',
                        subtitle: 'Configure daily opening and closing hours',
                        onTap: () => context.push(AppRoutes.shopOwnerOperatingHours),
                      ),
                      const Divider(height: 1),
                      _buildSettingsTile(
                        icon: Icons.storefront_outlined,
                        title: 'Storefront & Catalog Preview',
                        subtitle: 'Inspect public storefront, services, staff, and photos',
                        onTap: () => context.push(AppRoutes.shopOwnerProfile),
                      ),
                    ],
                  ),
                ),
                AppSpacing.gapVerticalLg,

                // 4. App Preferences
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
                AppSpacing.gapVerticalLg,

                // 5. Help & Support
                Text(
                  'Help & Support',
                  style: AppTypography.titleMedium(AppColors.textPrimary).copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                AppSpacing.gapVerticalXs,
                GlamCard(
                  padding: EdgeInsets.zero,
                  child: _buildSettingsTile(
                    icon: Icons.help_outline,
                    title: 'Partner Help & Support',
                    subtitle: 'Merchant FAQs, contact operations desk, policies',
                    onTap: () => context.push(AppRoutes.shopOwnerHelp),
                  ),
                ),
                AppSpacing.gapVerticalXl,

                // 6. Sign Out
                GlamOutlinedButton(
                  label: 'Sign Out',
                  icon: const Icon(Icons.logout, size: 18),
                  onPressed: () => _confirmSignOut(context, ref),
                ),
                AppSpacing.gapVerticalLg,

                // Role Switcher shortcut for testing
                Center(
                  child: TextButton.icon(
                    onPressed: () => context.go('${AppRoutes.auth}?role=shop_owner'),
                    icon: const Icon(Icons.swap_horiz, size: 14, color: AppColors.textDisabled),
                    label: Text(
                      'Development Mode: Switch Portal',
                      style: AppTypography.caption(AppColors.textDisabled),
                    ),
                  ),
                ),
                const SizedBox(height: 32),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSettingsTile({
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

