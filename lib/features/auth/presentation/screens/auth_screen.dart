import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../app/router.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_radius.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../app/theme/app_typography.dart';
import '../../../../core/services/supabase_service.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../shared/models/user_role.dart';
import '../../../../shared/widgets/glam_brand_header.dart';
import '../../../../shared/widgets/glam_button.dart';
import '../../../../shared/widgets/glam_card.dart';
import '../../../../shared/widgets/glam_status_chip.dart';
import '../../../../shared/widgets/glam_text_field.dart';
import '../../../shop_owner/data/repositories/shop_application_repository.dart';
import '../controllers/auth_controller.dart';

/// Authentication and Session Access Screen.
///
/// Features:
/// - Real Supabase email & password authentication (Sign In & Register).
/// - Instant demo role switcher for Customer, Shop Owner, and Admin (offline demo only).
/// - Active session indicator with quick "Continue to App" and "Sign Out" actions.
/// - Duplicate submission prevention and clear error banners.
enum AuthPortalTab { customer, shopOwner }

/// Authentication and Session Access Screen.
///
/// Features:
/// - Real Supabase email & password authentication (Customer & Shop Owner).
/// - Role-specific portal entry points for Customer and Shop Owner accounts.
/// - Unlinked partner state detection preventing unauthorized shop owner portal access.
/// - Instant demo role switcher for Customer, Shop Owner, and Admin (offline demo only).
/// - Active session indicator with quick "Continue to App" and "Sign Out" actions.
/// - Duplicate submission prevention and clear error banners.
class AuthScreen extends ConsumerStatefulWidget {
  final String? initialRole;

  const AuthScreen({super.key, this.initialRole});

  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends ConsumerState<AuthScreen> {
  late AuthPortalTab _selectedTab;
  bool _isSignUpMode = false;
  String? _unlinkedNotice;
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _selectedTab = widget.initialRole == 'shop_owner'
        ? AuthPortalTab.shopOwner
        : AuthPortalTab.customer;
  }

  @override
  void didUpdateWidget(AuthScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialRole != oldWidget.initialRole && widget.initialRole != null) {
      setState(() {
        _selectedTab = widget.initialRole == 'shop_owner'
            ? AuthPortalTab.shopOwner
            : AuthPortalTab.customer;
      });
    }
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _nameController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  Future<void> _submitEmailAuth() async {
    final email = _emailController.text.trim();
    final password = _passwordController.text.trim();

    if (email.isEmpty || password.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please enter both email and password.'),
          backgroundColor: AppColors.error,
        ),
      );
      return;
    }

    if (password.length < 6) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Password must be at least 6 characters.'),
          backgroundColor: AppColors.error,
        ),
      );
      return;
    }

    final notifier = ref.read(authControllerProvider.notifier);

    bool success;
    if (_isSignUpMode && _selectedTab == AuthPortalTab.customer) {
      final name = _nameController.text.trim();
      final phone = _phoneController.text.trim();
      success = await notifier.signUpWithEmail(
        email: email,
        password: password,
        name: name.isNotEmpty ? name : null,
        phone: phone.isNotEmpty ? phone : null,
      );
    } else {
      success = await notifier.signInWithEmail(
        email: email,
        password: password,
      );
    }

    if (!mounted) return;

    if (success) {
      final currentRole = ref.read(authControllerProvider).role;
      if (_selectedTab == AuthPortalTab.shopOwner) {
        if (currentRole == UserRole.shopOwner) {
          context.go(AppRoutes.shopOwnerDashboard);
        } else {
          // Check if authenticated applicant has a pending or reviewed application
          final app = await ref.read(shopApplicationRepositoryProvider).getMyApplication();
          if (!mounted) return;
          if (app != null) {
            context.go(AppRoutes.partnerApplicationStatus);
          } else {
            // Server resolved customer role! Account is not linked to any authorized shop.
            setState(() {
              _unlinkedNotice =
                  'Account "$email" is authenticated as a customer, but is not linked to an approved salon. Only authorized shop owners may enter the portal. To partner with GlamQ, register your shop or contact partner-support@glamq.in.';
            });
          }
        }
      } else {
        if (currentRole == UserRole.shopOwner) {
          context.go(AppRoutes.shopOwnerDashboard);
        } else {
          context.go('/customer/home');
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authControllerProvider);
    final isConfigured = ref.watch(isSupabaseInitializedProvider);
    final connectionStatusAsync = ref.watch(supabaseConnectionStatusProvider);
    final showDemoRoleLauncher = !isConfigured && !kReleaseMode;

    final connectionStatus = connectionStatusAsync.value ??
        (isConfigured
            ? SupabaseConnectionStatus.checking
            : SupabaseConnectionStatus.unconfigured);

    final Color badgeBg;
    final Color badgeBorder;
    final Color badgeTextColor;
    final IconData badgeIcon;
    final String badgeText;

    switch (connectionStatus) {
      case SupabaseConnectionStatus.connected:
        badgeBg = AppColors.success.withValues(alpha: 0.1);
        badgeBorder = AppColors.success.withValues(alpha: 0.3);
        badgeTextColor = AppColors.success;
        badgeIcon = Icons.cloud_done_outlined;
        badgeText = 'Supabase Connected • Real Session Mode';
        break;
      case SupabaseConnectionStatus.unreachable:
        badgeBg = AppColors.error.withValues(alpha: 0.1);
        badgeBorder = AppColors.error.withValues(alpha: 0.3);
        badgeTextColor = AppColors.error;
        badgeIcon = Icons.cloud_off_outlined;
        badgeText = 'Supabase Configured • Backend Unreachable';
        break;
      case SupabaseConnectionStatus.checking:
        badgeBg = AppColors.secondaryContainer.withValues(alpha: 0.5);
        badgeBorder = AppColors.secondary.withValues(alpha: 0.3);
        badgeTextColor = AppColors.secondaryDark;
        badgeIcon = Icons.sync;
        badgeText = 'Supabase Configured • Connecting...';
        break;
      case SupabaseConnectionStatus.unconfigured:
        badgeBg = AppColors.secondaryContainer.withValues(alpha: 0.5);
        badgeBorder = AppColors.secondary.withValues(alpha: 0.3);
        badgeTextColor = AppColors.secondaryDark;
        badgeIcon = Icons.developer_mode;
        badgeText = 'Local Development Mode (Offline Mock Active)';
        break;
    }

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: ResponsiveContainer(
          maxWidth: 480,
          padding: AppSpacing.screenPadding,
          child: Center(
            child: SingleChildScrollView(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const GlamBrandHeader(showTagline: true),
                  AppSpacing.gapVerticalMd,

                  // Mode Indicator Badge
                  InkWell(
                    onTap: isConfigured
                        ? () => ref.refresh(supabaseConnectionStatusProvider)
                        : null,
                    borderRadius: AppRadius.borderMedium,
                    child: Container(
                      padding: AppSpacing.paddingAllSm,
                      decoration: BoxDecoration(
                        color: badgeBg,
                        borderRadius: AppRadius.borderMedium,
                        border: Border.all(color: badgeBorder),
                      ),
                      child: Row(
                        children: [
                          Icon(badgeIcon, color: badgeTextColor, size: 20),
                          AppSpacing.gapHorizontalSm,
                          Expanded(
                            child: Text(
                              badgeText,
                              style: AppTypography.bodySmall(badgeTextColor)
                                  .copyWith(fontWeight: FontWeight.w600),
                            ),
                          ),
                          if (isConfigured && connectionStatus == SupabaseConnectionStatus.unreachable)
                            Icon(Icons.refresh, size: 16, color: badgeTextColor),
                        ],
                      ),
                    ),
                  ),
                  AppSpacing.gapVerticalMd,

                  // 1. Role-specific Tab Selector (Customer vs Shop Owner)
                  Container(
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: AppRadius.borderMedium,
                      border: Border.all(color: AppColors.border),
                    ),
                    padding: const EdgeInsets.all(AppSpacing.xxs),
                    child: Row(
                      children: [
                        Expanded(
                          child: _buildPortalTab(
                            portal: AuthPortalTab.customer,
                            label: 'Customer',
                            icon: Icons.person_outline,
                            isSelected: _selectedTab == AuthPortalTab.customer,
                          ),
                        ),
                        Expanded(
                          child: _buildPortalTab(
                            portal: AuthPortalTab.shopOwner,
                            label: 'Shop Partner',
                            icon: Icons.storefront_outlined,
                            isSelected: _selectedTab == AuthPortalTab.shopOwner,
                          ),
                        ),
                      ],
                    ),
                  ),
                  AppSpacing.gapVerticalMd,

                  // Error Message Banner (if any)
                  if (authState.errorMessage != null) ...[
                    Container(
                      padding: AppSpacing.paddingAllSm,
                      decoration: BoxDecoration(
                        color: AppColors.error.withValues(alpha: 0.1),
                        borderRadius: AppRadius.borderMedium,
                        border: Border.all(color: AppColors.error.withValues(alpha: 0.4)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.error_outline, color: AppColors.error, size: 20),
                          AppSpacing.gapHorizontalSm,
                          Expanded(
                            child: Text(
                              authState.errorMessage!,
                              style: AppTypography.bodySmall(AppColors.error),
                            ),
                          ),
                        ],
                      ),
                    ),
                    AppSpacing.gapVerticalMd,
                  ],

                  // Unlinked Partner Notice Banner (if non-owner signs in under Shop Owner tab)
                  if (_unlinkedNotice != null) ...[
                    Container(
                      padding: AppSpacing.paddingAllMd,
                      decoration: BoxDecoration(
                        color: AppColors.warning.withValues(alpha: 0.1),
                        borderRadius: AppRadius.borderMedium,
                        border: Border.all(color: AppColors.warning.withValues(alpha: 0.4)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.warning_amber_rounded, color: AppColors.warning, size: 20),
                              AppSpacing.gapHorizontalSm,
                              Expanded(
                                child: Text(
                                  'Account Not Linked to an Approved Shop',
                                  style: AppTypography.titleSmall(AppColors.textPrimary).copyWith(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          AppSpacing.gapVerticalXs,
                          Text(
                            _unlinkedNotice!,
                            style: AppTypography.bodySmall(AppColors.textSecondary),
                          ),
                          AppSpacing.gapVerticalSm,
                          Row(
                            children: [
                              Expanded(
                                child: GlamPrimaryButton(
                                  label: 'Register Your Shop',
                                  icon: const Icon(Icons.storefront_outlined, size: 16),
                                  onPressed: () => context.go(AppRoutes.partnerRegister),
                                ),
                              ),
                              AppSpacing.gapHorizontalSm,
                              Expanded(
                                child: GlamOutlinedButton(
                                  label: 'Continue to Customer App',
                                  icon: const Icon(Icons.person_outline, size: 16),
                                  onPressed: () => context.go('/customer/home'),
                                ),
                              ),
                              AppSpacing.gapHorizontalSm,
                              GlamOutlinedButton(
                                label: 'Dismiss',
                                isFullWidth: false,
                                onPressed: () => setState(() => _unlinkedNotice = null),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    AppSpacing.gapVerticalMd,
                  ],

                  // 2. ACTIVE SESSION CARD (Rendered if user is signed in)
                  if (authState.isAuthenticated && authState.userId != null) ...[
                    GlamCard(
                      borderColor: AppColors.success.withValues(alpha: 0.5),
                      color: AppColors.success.withValues(alpha: 0.05),
                      padding: AppSpacing.paddingAllMd,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.check_circle, color: AppColors.success, size: 20),
                              AppSpacing.gapHorizontalXs,
                              Text(
                                'Active Session Established',
                                style: AppTypography.titleSmall(AppColors.textPrimary).copyWith(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                          AppSpacing.gapVerticalXs,
                          Text(
                            'User: ${authState.userName} (${authState.email ?? authState.phone ?? "Customer"})',
                            style: AppTypography.bodySmall(AppColors.textSecondary),
                          ),
                          if (_selectedTab == AuthPortalTab.shopOwner && authState.role != UserRole.shopOwner) ...[
                            AppSpacing.gapVerticalXs,
                            Text(
                              'Note: This account is authenticated with Customer privileges. To access the partner portal, please sign in with an authorized shop-owner account.',
                              style: AppTypography.caption(AppColors.warning),
                            ),
                          ],
                          AppSpacing.gapVerticalSm,
                          Row(
                            children: [
                              Expanded(
                                child: GlamPrimaryButton(
                                  label: authState.role == UserRole.shopOwner
                                      ? 'Continue to Shop Owner Portal'
                                      : 'Continue to Customer App',
                                  icon: const Icon(Icons.arrow_forward, size: 16),
                                  onPressed: () => context.go(
                                    authState.role == UserRole.shopOwner
                                        ? '/shop-owner/dashboard'
                                        : '/customer/home',
                                  ),
                                ),
                              ),
                              AppSpacing.gapHorizontalSm,
                              GlamOutlinedButton(
                                label: 'Sign Out',
                                isFullWidth: false,
                                icon: const Icon(Icons.logout, size: 16),
                                onPressed: authState.isLoading
                                    ? null
                                    : () async {
                                        await ref.read(authControllerProvider.notifier).logout();
                                        if (mounted) {
                                          setState(() => _unlinkedNotice = null);
                                        }
                                      },
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    AppSpacing.gapVerticalLg,
                  ],

                  // 3. EMAIL & PASSWORD AUTHENTICATION CARD
                  GlamCard(
                    padding: AppSpacing.paddingAllLg,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (_selectedTab == AuthPortalTab.customer) ...[
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Text(
                                  _isSignUpMode ? 'Create Customer Account' : 'Customer Sign In',
                                  style: AppTypography.titleMedium(AppColors.textPrimary).copyWith(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                              TextButton(
                                onPressed: authState.isLoading
                                    ? null
                                    : () => setState(() => _isSignUpMode = !_isSignUpMode),
                                child: Text(
                                  _isSignUpMode ? 'Sign In instead' : 'Register',
                                  style: AppTypography.button(AppColors.primary),
                                ),
                              ),
                            ],
                          ),
                          AppSpacing.gapVerticalXs,
                          Text(
                            _isSignUpMode
                                ? 'Register a new customer account to book services.'
                                : 'Sign in to access your customer bookings and appointments.',
                            style: AppTypography.bodySmall(AppColors.textSecondary),
                          ),
                          AppSpacing.gapVerticalSm,

                          if (_isSignUpMode) ...[
                            GlamTextField(
                              controller: _nameController,
                              label: 'Full Name',
                              hintText: 'Jerry',
                              prefixIcon: const Icon(Icons.person_outline, size: 20),
                            ),
                            AppSpacing.gapVerticalSm,
                            GlamTextField(
                              controller: _phoneController,
                              label: 'Phone Number',
                              hintText: '+91 98765 00001',
                              keyboardType: TextInputType.phone,
                              prefixIcon: const Icon(Icons.phone_outlined, size: 20),
                            ),
                            AppSpacing.gapVerticalSm,
                          ],

                          GlamTextField(
                            controller: _emailController,
                            label: 'Email Address',
                            hintText: 'customer@glamq.in',
                            keyboardType: TextInputType.emailAddress,
                            prefixIcon: const Icon(Icons.email_outlined, size: 20),
                          ),
                          AppSpacing.gapVerticalSm,

                          GlamTextField(
                            controller: _passwordController,
                            label: 'Password',
                            hintText: '••••••••',
                            obscureText: true,
                            prefixIcon: const Icon(Icons.lock_outline, size: 20),
                          ),
                          AppSpacing.gapVerticalMd,

                          GlamPrimaryButton(
                            label: _isSignUpMode ? 'Create Account & Sign In' : 'Sign In with Email',
                            icon: authState.isLoading
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: AppColors.textInverse,
                                    ),
                                  )
                                : const Icon(Icons.login, size: 18),
                            onPressed: authState.isLoading ? null : _submitEmailAuth,
                          ),
                        ] else ...[
                          Text(
                            'Shop Owner Partner Sign In',
                            style: AppTypography.titleMedium(AppColors.textPrimary).copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          AppSpacing.gapVerticalXs,
                          Text(
                            'Sign in with your verified partner credentials to manage your salon, queue, and staff.',
                            style: AppTypography.bodySmall(AppColors.textSecondary),
                          ),
                          AppSpacing.gapVerticalSm,

                          GlamTextField(
                            controller: _emailController,
                            label: 'Partner Email',
                            hintText: 'owner@glamq.in',
                            keyboardType: TextInputType.emailAddress,
                            prefixIcon: const Icon(Icons.storefront_outlined, size: 20),
                          ),
                          AppSpacing.gapVerticalSm,

                          GlamTextField(
                            controller: _passwordController,
                            label: 'Password',
                            hintText: '••••••••',
                            obscureText: true,
                            prefixIcon: const Icon(Icons.lock_outline, size: 20),
                          ),
                          AppSpacing.gapVerticalMd,

                          GlamPrimaryButton(
                            label: 'Sign In to Partner Portal',
                            icon: authState.isLoading
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: AppColors.textInverse,
                                    ),
                                  )
                                : const Icon(Icons.storefront, size: 18),
                            onPressed: authState.isLoading ? null : _submitEmailAuth,
                          ),
                          AppSpacing.gapVerticalMd,

                          // Partner Onboarding / Application Guidance Banner
                          Container(
                            padding: AppSpacing.paddingAllMd,
                            decoration: BoxDecoration(
                              color: AppColors.primaryContainer.withValues(alpha: 0.4),
                              borderRadius: AppRadius.borderMedium,
                              border: Border.all(color: AppColors.primary.withValues(alpha: 0.2)),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    const Icon(Icons.info_outline, color: AppColors.primary, size: 18),
                                    AppSpacing.gapHorizontalXs,
                                    Expanded(
                                      child: Text(
                                        'Looking to partner with GlamQ?',
                                        style: AppTypography.bodySmall(AppColors.primary).copyWith(
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                AppSpacing.gapVerticalXxs,
                                Text(
                                  'All partner shops are reviewed before being listed to maintain high service standards. Register your shop to start onboarding.',
                                  style: AppTypography.caption(AppColors.textSecondary),
                                ),
                                AppSpacing.gapVerticalSm,
                                GlamPrimaryButton(
                                  label: 'Register Your Shop',
                                  icon: const Icon(Icons.app_registration, size: 16),
                                  onPressed: () => context.go(AppRoutes.partnerRegister),
                                ),
                                AppSpacing.gapVerticalXs,
                                Center(
                                  child: Text(
                                    'Already registered? Sign in with your partner credentials above.',
                                    style: AppTypography.caption(AppColors.textSecondary),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  AppSpacing.gapVerticalLg,

                  // 3. QUICK DEMO ROLE LAUNCHER (Visible in intentional offline demo mode only)
                  if (showDemoRoleLauncher) ...[
                    Text(
                      'Or One-Tap Quick Role Launcher',
                      style: AppTypography.titleSmall(AppColors.textPrimary).copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    AppSpacing.gapVerticalXs,
                    Text(
                      'Instant development access with offline mock sessions',
                      style: AppTypography.caption(AppColors.textSecondary),
                      textAlign: TextAlign.center,
                    ),
                    AppSpacing.gapVerticalMd,

                    // Role 1: Customer
                    _buildRoleCard(
                      context,
                      title: 'Customer (Jerry)',
                      subtitle: 'Discover nearby shops, book slots & track live turns',
                      icon: Icons.person_outline,
                      badgeLabel: 'Customer App',
                      badgeVariant: GlamStatusVariant.info,
                      isLoading: authState.isLoading,
                      onTap: () async {
                        final success = await ref.read(authControllerProvider.notifier).loginAsCustomer();
                        if (success && context.mounted) {
                          context.go('/customer/home');
                        }
                      },
                    ),
                    AppSpacing.gapVerticalSm,

                    // Role 2: Shop Owner
                    _buildRoleCard(
                      context,
                      title: 'Shop Owner',
                      subtitle: 'Manage Urban Gents Barber, bookings, slots & earnings',
                      icon: Icons.storefront_outlined,
                      badgeLabel: 'Owner Portal',
                      badgeVariant: GlamStatusVariant.warning,
                      isLoading: authState.isLoading,
                      onTap: () async {
                        final success = await ref.read(authControllerProvider.notifier).loginAsShopOwner();
                        if (success && context.mounted) {
                          context.go('/shop-owner/dashboard');
                        }
                      },
                    ),
                    AppSpacing.gapVerticalSm,

                    // Role 3: Admin
                    _buildRoleCard(
                      context,
                      title: 'Platform Admin',
                      subtitle: 'Review shop approvals, users, and platform fee records',
                      icon: Icons.admin_panel_settings_outlined,
                      badgeLabel: 'Admin Web',
                      badgeVariant: GlamStatusVariant.neutral,
                      isLoading: authState.isLoading,
                      onTap: () async {
                        final success = await ref.read(authControllerProvider.notifier).loginAsAdmin();
                        if (success && context.mounted) {
                          context.go('/admin/dashboard');
                        }
                      },
                    ),
                  ],

                  AppSpacing.gapVerticalXl,
                  TextButton.icon(
                    onPressed: () => context.go('/preview'),
                    icon: const Icon(Icons.palette_outlined, size: 18),
                    label: const Text('View Design System Preview'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildRoleCard(
    BuildContext context, {
    required String title,
    required String subtitle,
    required IconData icon,
    required String badgeLabel,
    required GlamStatusVariant badgeVariant,
    required bool isLoading,
    required VoidCallback onTap,
  }) {
    return GlamCard(
      onTap: isLoading ? null : onTap,
      padding: AppSpacing.paddingAllMd,
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: AppColors.primaryContainer,
              borderRadius: AppRadius.borderMedium,
            ),
            child: Icon(icon, color: AppColors.primary, size: 24),
          ),
          AppSpacing.gapHorizontalMd,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        style: AppTypography.titleMedium(AppColors.textPrimary),
                      ),
                    ),
                    GlamStatusChip(label: badgeLabel, variant: badgeVariant),
                  ],
                ),
                AppSpacing.gapVerticalXxs,
                Text(
                  subtitle,
                  style: AppTypography.bodySmall(AppColors.textSecondary),
                ),
              ],
            ),
          ),
          AppSpacing.gapHorizontalXs,
          const Icon(Icons.chevron_right, color: AppColors.textDisabled),
        ],
      ),
    );
  }

  Widget _buildPortalTab({
    required AuthPortalTab portal,
    required String label,
    required IconData icon,
    required bool isSelected,
  }) {
    return InkWell(
      onTap: () {
        setState(() {
          _selectedTab = portal;
          _isSignUpMode = false;
          _unlinkedNotice = null;
        });
      },
      borderRadius: AppRadius.borderMedium,
      child: Container(
        padding: const EdgeInsets.symmetric(
          vertical: AppSpacing.sm,
          horizontal: AppSpacing.xs,
        ),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.primary : Colors.transparent,
          borderRadius: AppRadius.borderMedium,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 16,
              color: isSelected ? AppColors.textInverse : AppColors.textSecondary,
            ),
            AppSpacing.gapHorizontalXxs,
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.titleSmall(
                  isSelected ? AppColors.textInverse : AppColors.textSecondary,
                ).copyWith(
                  fontSize: 13,
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
