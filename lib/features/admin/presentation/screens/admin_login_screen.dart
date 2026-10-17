import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../app/theme/app_typography.dart';
import '../../../../core/services/supabase_service.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../shared/models/user_role.dart';
import '../../../../shared/widgets/glam_brand_header.dart';
import '../../../../shared/widgets/glam_button.dart';
import '../../../../shared/widgets/glam_card.dart';
import '../../../../shared/widgets/glam_text_field.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';

/// Admin Portal Login Screen.
class AdminLoginScreen extends ConsumerStatefulWidget {
  const AdminLoginScreen({super.key});

  @override
  ConsumerState<AdminLoginScreen> createState() => _AdminLoginScreenState();
}

class _AdminLoginScreenState extends ConsumerState<AdminLoginScreen> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submitAdminLogin() async {
    final email = _emailController.text.trim();
    final password = _passwordController.text.trim();

    final isLiveConnected = ref.read(isSupabaseInitializedProvider);
    final notifier = ref.read(authControllerProvider.notifier);

    // In local demo mode without live backend, allow offline demo admin launcher
    if (!isLiveConnected && !kReleaseMode) {
      await notifier.loginAsAdmin();
      if (mounted) {
        context.go('/admin/dashboard');
      }
      return;
    }

    if (email.isEmpty || password.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please enter admin email and password.'),
          backgroundColor: AppColors.error,
        ),
      );
      return;
    }

    final success = await notifier.signInWithEmail(
      email: email,
      password: password,
    );

    if (!mounted) return;

    if (success) {
      final authState = ref.read(authControllerProvider);
      if (authState.role == UserRole.admin) {
        context.go('/admin/dashboard');
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Access denied: Account does not have administrator privileges.'),
            backgroundColor: AppColors.error,
          ),
        );
      }
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Invalid admin credentials.'),
          backgroundColor: AppColors.error,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authControllerProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: ResponsiveContainer(
          maxWidth: 440,
          padding: AppSpacing.screenPadding,
          child: Center(
            child: SingleChildScrollView(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const GlamBrandHeader(showTagline: false),
                  AppSpacing.gapVerticalSm,
                  Text(
                    'Platform Admin Portal',
                    textAlign: TextAlign.center,
                    style: AppTypography.headlineSmall(AppColors.primary),
                  ),
                  AppSpacing.gapVerticalLg,
                  GlamCard(
                    padding: AppSpacing.paddingAllLg,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        GlamTextField(
                          controller: _emailController,
                          label: 'Admin Email',
                          hintText: 'admin@glamq.in',
                          prefixIcon: const Icon(Icons.email_outlined, size: 20),
                        ),
                        AppSpacing.gapVerticalMd,
                        GlamTextField(
                          controller: _passwordController,
                          label: 'Password',
                          hintText: '••••••••',
                          obscureText: true,
                          prefixIcon: const Icon(Icons.lock_outline, size: 20),
                        ),
                        AppSpacing.gapVerticalLg,
                        GlamPrimaryButton(
                          label: 'Sign In to Dashboard',
                          isLoading: authState.isLoading,
                          onPressed: authState.isLoading ? null : _submitAdminLogin,
                        ),
                      ],
                    ),
                  ),
                  AppSpacing.gapVerticalMd,
                  TextButton(
                    onPressed: () => context.go('/auth'),
                    child: const Text('Back to Role Selection'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
