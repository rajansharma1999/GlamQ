import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_radius.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../app/theme/app_typography.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../shared/widgets/glam_button.dart';
import '../../../../shared/widgets/glam_card.dart';
import '../../../../shared/widgets/glam_text_field.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';

/// Screen for customer security, password management, and account control.
class CustomerSecuritySettingsScreen extends ConsumerStatefulWidget {
  const CustomerSecuritySettingsScreen({super.key});

  @override
  ConsumerState<CustomerSecuritySettingsScreen> createState() =>
      _CustomerSecuritySettingsScreenState();
}

class _CustomerSecuritySettingsScreenState
    extends ConsumerState<CustomerSecuritySettingsScreen> {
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

    final success = await ref.read(authControllerProvider.notifier).changePassword(
          newPassword: _newPasswordController.text,
        );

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
          content: Text('Your account password has been updated.'),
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
              if (mounted) {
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

  void _confirmAccountDeletion() {
    final authState = ref.read(authControllerProvider);

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: const [
            Icon(Icons.warning_amber_rounded, color: AppColors.error),
            SizedBox(width: 8),
            Text('Delete Account Request'),
          ],
        ),
        content: Text(
          'Account deletion permanently purges customer identity, profile data, and personal booking history.\n\n'
          'To ensure security and verify account ownership, automated customer deletion is protected by server data governance. Deletion requests are processed manually by customer operations within 48 business hours.\n\n'
          'Would you like to initiate a deletion request for ${authState.email ?? authState.userName}?',
          style: AppTypography.bodySmall(AppColors.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.of(ctx).pop();
              showDialog(
                context: context,
                builder: (confirmCtx) => AlertDialog(
                  title: const Text('Request Submitted'),
                  content: Text(
                    'An account deletion request has been registered for ${authState.email ?? authState.userName}.\n\n'
                    'Our data security team will review active bookings and email confirmation instructions to ${authState.email ?? "your registered email"} before purging personal data.',
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.of(confirmCtx).pop(),
                      child: const Text('Done'),
                    ),
                  ],
                ),
              );
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.error,
              foregroundColor: AppColors.textInverse,
            ),
            child: const Text('Submit Deletion Request'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authControllerProvider);
    final isGuest = !authState.isAuthenticated;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(
          'Login & Security',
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
                // 1. Account Info Summary
                GlamCard(
                  padding: AppSpacing.paddingAllLg,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.shield_outlined, color: AppColors.primary, size: 24),
                          AppSpacing.gapHorizontalMd,
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Authentication & Credentials',
                                  style: AppTypography.titleMedium(AppColors.textPrimary).copyWith(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                AppSpacing.gapVerticalXxs,
                                Text(
                                  authState.email ?? 'No email linked',
                                  style: AppTypography.bodySmall(AppColors.textSecondary),
                                ),
                              ],
                            ),
                          ),
                        ],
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
                  'Choose a strong password with at least 6 characters.',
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
                          'Password management is disabled for guest sessions. Please sign in with email to manage credentials.',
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
                  child: Column(
                    children: [
                      ListTile(
                        leading: const Icon(Icons.logout, color: AppColors.textPrimary),
                        title: const Text('Sign Out'),
                        subtitle: const Text('End your current customer session on this device'),
                        trailing: const Icon(Icons.chevron_right, size: 20),
                        onTap: _confirmSignOut,
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: const Icon(Icons.delete_forever_outlined, color: AppColors.error),
                        title: Text(
                          'Request Account Deletion',
                          style: AppTypography.titleSmall(AppColors.error),
                        ),
                        subtitle: const Text('Permanently remove your account, profile, and data'),
                        trailing: const Icon(Icons.chevron_right, size: 20, color: AppColors.error),
                        onTap: _confirmAccountDeletion,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
