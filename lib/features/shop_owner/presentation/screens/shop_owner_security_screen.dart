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
import '../../../../shared/widgets/glam_status_chip.dart';
import '../../../../shared/widgets/glam_text_field.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';
import '../providers/shop_owner_provider.dart';

/// Screen for Shop Owner account security, password updates, and credential review.
///
/// Security & Architecture:
/// - Reuses authoritative [AuthController.changePassword] which updates GoTrue credentials securely.
/// - Validates passwords client-side (minimum 6 characters, matching confirmation).
/// - Displays verified owner identity without inventing placeholder contact info.
/// - Clearly directs business profile edits to the dedicated storefront editor.
class ShopOwnerSecurityScreen extends ConsumerStatefulWidget {
  const ShopOwnerSecurityScreen({super.key});

  @override
  ConsumerState<ShopOwnerSecurityScreen> createState() =>
      _ShopOwnerSecurityScreenState();
}

class _ShopOwnerSecurityScreenState
    extends ConsumerState<ShopOwnerSecurityScreen> {
  final _passwordFormKey = GlobalKey<FormState>();
  final _newPasswordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  bool _isChangingPassword = false;
  bool _obscureNew = true;
  bool _obscureConfirm = true;
  String? _passwordError;
  String? _passwordSuccess;

  @override
  void dispose() {
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _handleChangePassword() async {
    if (_isChangingPassword) return;

    setState(() {
      _passwordError = null;
      _passwordSuccess = null;
    });

    if (!_passwordFormKey.currentState!.validate()) return;

    setState(() => _isChangingPassword = true);

    final success = await ref
        .read(authControllerProvider.notifier)
        .changePassword(newPassword: _newPasswordController.text);

    if (!mounted) return;

    setState(() => _isChangingPassword = false);

    if (success) {
      _newPasswordController.clear();
      _confirmPasswordController.clear();
      setState(() {
        _passwordSuccess = 'Password updated successfully.';
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Your shop owner password has been updated.'),
          backgroundColor: AppColors.success,
        ),
      );
    } else {
      final err = ref.read(authControllerProvider).errorMessage;
      setState(() {
        _passwordError = err ?? 'Failed to update password. Please try again.';
      });
    }
  }

  void _confirmSignOut() {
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
  Widget build(BuildContext context) {
    final authState = ref.watch(authControllerProvider);
    final shopState = ref.watch(shopOwnerProvider);
    final isGuest = !authState.isAuthenticated;

    final ownerEmail = authState.email;
    final ownerPhone = authState.phone;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(
          'Account Security',
          style: AppTypography.titleLarge(AppColors.textInverse).copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      body: SafeArea(
        child: ResponsiveContainer(
          maxWidth: 640,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // 1. Verified Owner Credentials Summary
                GlamCard(
                  padding: AppSpacing.paddingAllLg,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: const BoxDecoration(
                              color: AppColors.primaryContainer,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.admin_panel_settings_outlined,
                              color: AppColors.primary,
                              size: 24,
                            ),
                          ),
                          AppSpacing.gapHorizontalMd,
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  authState.userName,
                                  style: AppTypography.titleMedium(AppColors.textPrimary).copyWith(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                AppSpacing.gapVerticalXxs,
                                Text(
                                  shopState.activeShopName ?? 'Partner Storefront',
                                  style: AppTypography.bodySmall(AppColors.textSecondary),
                                ),
                              ],
                            ),
                          ),
                          GlamStatusChip(
                            label: authState.isMockSession ? 'Demo Partner' : 'Live Partner',
                            variant: authState.isMockSession
                                ? GlamStatusVariant.info
                                : GlamStatusVariant.success,
                          ),
                        ],
                      ),
                      const Divider(height: AppSpacing.lg),
                      _buildCredentialRow(
                        icon: Icons.email_outlined,
                        label: 'Registered Email',
                        value: ownerEmail ?? 'No email linked',
                        isVerified: authState.isEmailVerified,
                      ),
                      AppSpacing.gapVerticalXs,
                      _buildCredentialRow(
                        icon: Icons.phone_outlined,
                        label: 'Registered Phone',
                        value: ownerPhone ?? 'No phone linked',
                        isVerified: authState.isPhoneVerified,
                      ),
                      AppSpacing.gapVerticalSm,
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceVariant,
                          borderRadius: AppRadius.borderSmall,
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.info_outline, size: 16, color: AppColors.textSecondary),
                            AppSpacing.gapHorizontalXs,
                            Expanded(
                              child: Text(
                                'Storefront business name, address, and amenities can be updated in Edit Storefront.',
                                style: AppTypography.caption(AppColors.textSecondary),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                AppSpacing.gapVerticalLg,

                // 2. Change Password Form
                Text(
                  'Change Password',
                  style: AppTypography.titleMedium(AppColors.textPrimary).copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                AppSpacing.gapVerticalXs,
                Text(
                  'Choose a strong password with at least 6 characters to safeguard salon management.',
                  style: AppTypography.bodySmall(AppColors.textSecondary),
                ),
                AppSpacing.gapVerticalSm,

                if (_passwordError != null) ...[
                  Container(
                    padding: AppSpacing.paddingAllMd,
                    decoration: BoxDecoration(
                      color: AppColors.errorContainer,
                      borderRadius: AppRadius.borderMedium,
                      border: Border.all(color: AppColors.error),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.error_outline, color: AppColors.error, size: 18),
                        AppSpacing.gapHorizontalSm,
                        Expanded(
                          child: Text(
                            _passwordError!,
                            style: AppTypography.bodySmall(AppColors.error),
                          ),
                        ),
                      ],
                    ),
                  ),
                  AppSpacing.gapVerticalMd,
                ],

                if (_passwordSuccess != null) ...[
                  Container(
                    padding: AppSpacing.paddingAllMd,
                    decoration: BoxDecoration(
                      color: AppColors.success.withValues(alpha: 0.1),
                      borderRadius: AppRadius.borderMedium,
                      border: Border.all(color: AppColors.success),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.check_circle_outline, color: AppColors.success, size: 18),
                        AppSpacing.gapHorizontalSm,
                        Expanded(
                          child: Text(
                            _passwordSuccess!,
                            style: AppTypography.bodySmall(AppColors.success),
                          ),
                        ),
                      ],
                    ),
                  ),
                  AppSpacing.gapVerticalMd,
                ],

                GlamCard(
                  padding: AppSpacing.paddingAllLg,
                  child: isGuest
                      ? Text(
                          'Password management is disabled for guest sessions. Please sign in with registered credentials.',
                          style: AppTypography.bodyMedium(AppColors.textSecondary),
                        )
                      : Form(
                          key: _passwordFormKey,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              GlamTextField(
                                controller: _newPasswordController,
                                label: 'New Password *',
                                hintText: 'At least 6 characters',
                                obscureText: _obscureNew,
                                prefixIcon: const Icon(Icons.lock_outline, size: 20),
                                suffixIcon: IconButton(
                                  icon: Icon(
                                    _obscureNew ? Icons.visibility_off : Icons.visibility,
                                    size: 18,
                                  ),
                                  onPressed: () => setState(() => _obscureNew = !_obscureNew),
                                ),
                                validator: (val) {
                                  if (val == null || val.length < 6) {
                                    return 'Password must be at least 6 characters.';
                                  }
                                  return null;
                                },
                              ),
                              AppSpacing.gapVerticalMd,
                              GlamTextField(
                                controller: _confirmPasswordController,
                                label: 'Confirm New Password *',
                                hintText: 'Re-enter your new password',
                                obscureText: _obscureConfirm,
                                prefixIcon: const Icon(Icons.lock_outline, size: 20),
                                suffixIcon: IconButton(
                                  icon: Icon(
                                    _obscureConfirm ? Icons.visibility_off : Icons.visibility,
                                    size: 18,
                                  ),
                                  onPressed: () => setState(() => _obscureConfirm = !_obscureConfirm),
                                ),
                                validator: (val) {
                                  if (val != _newPasswordController.text) {
                                    return 'Passwords do not match.';
                                  }
                                  return null;
                                },
                              ),
                              AppSpacing.gapVerticalLg,
                              GlamPrimaryButton(
                                label: 'Update Password',
                                isLoading: _isChangingPassword,
                                onPressed: _isChangingPassword ? null : _handleChangePassword,
                              ),
                            ],
                          ),
                        ),
                ),
                AppSpacing.gapVerticalXl,

                // 3. Session Control
                Text(
                  'Account Control',
                  style: AppTypography.titleMedium(AppColors.textPrimary).copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                AppSpacing.gapVerticalSm,
                GlamCard(
                  padding: EdgeInsets.zero,
                  child: ListTile(
                    leading: const Icon(Icons.logout, color: AppColors.error),
                    title: Text(
                      'Sign Out',
                      style: AppTypography.titleSmall(AppColors.error),
                    ),
                    subtitle: const Text('End your current partner session on this device'),
                    trailing: const Icon(Icons.chevron_right, size: 20, color: AppColors.error),
                    onTap: _confirmSignOut,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCredentialRow({
    required IconData icon,
    required String label,
    required String value,
    required bool isVerified,
  }) {
    return Row(
      children: [
        Icon(icon, size: 16, color: AppColors.textSecondary),
        AppSpacing.gapHorizontalXs,
        Text(
          '$label: ',
          style: AppTypography.caption(AppColors.textSecondary),
        ),
        Expanded(
          child: Text(
            value,
            style: AppTypography.bodySmall(AppColors.textPrimary).copyWith(
              fontWeight: FontWeight.w500,
            ),
            overflow: TextOverflow.ellipsis,
          ),
        ),
        if (value.isNotEmpty && value != 'No email linked' && value != 'No phone linked')
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: isVerified
                  ? AppColors.successContainer
                  : AppColors.warningContainer,
              borderRadius: AppRadius.borderSmall,
            ),
            child: Text(
              isVerified ? 'Verified' : 'Pending',
              style: AppTypography.labelSmall(
                isVerified ? AppColors.success : AppColors.warning,
              ).copyWith(fontWeight: FontWeight.bold, fontSize: 10),
            ),
          ),
      ],
    );
  }
}

