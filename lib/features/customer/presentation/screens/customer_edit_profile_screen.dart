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
import '../../../../shared/widgets/glam_status_chip.dart';
import '../../../../shared/widgets/glam_text_field.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';

/// Screen for viewing and updating customer personal details.
class CustomerEditProfileScreen extends ConsumerStatefulWidget {
  const CustomerEditProfileScreen({super.key});

  @override
  ConsumerState<CustomerEditProfileScreen> createState() =>
      _CustomerEditProfileScreenState();
}

class _CustomerEditProfileScreenState
    extends ConsumerState<CustomerEditProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _nameController;
  late TextEditingController _phoneController;
  late TextEditingController _emailController;

  bool _isSaving = false;
  String? _errorMessage;
  String? _successMessage;

  @override
  void initState() {
    super.initState();
    final auth = ref.read(authControllerProvider);
    _nameController = TextEditingController(text: auth.userName);
    _phoneController = TextEditingController(text: auth.phone ?? '');
    _emailController = TextEditingController(text: auth.email ?? '');
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    super.dispose();
  }

  String? _validateName(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Please enter your full name.';
    }
    if (value.trim().length < 2) {
      return 'Name must be at least 2 characters.';
    }
    return null;
  }

  String? _validatePhone(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Please enter your contact phone number.';
    }
    final cleaned = value.replaceAll(RegExp(r'[\s\-\(\)\+]'), '');
    if (cleaned.length < 10) {
      return 'Please enter a valid phone number (at least 10 digits).';
    }
    return null;
  }

  Future<void> _handleSave() async {
    if (_isSaving) return;

    setState(() {
      _errorMessage = null;
      _successMessage = null;
    });

    if (!_formKey.currentState!.validate()) {
      return;
    }

    setState(() => _isSaving = true);

    final success = await ref.read(authControllerProvider.notifier).updateProfile(
          name: _nameController.text.trim(),
          phone: _phoneController.text.trim(),
        );

    if (!mounted) return;

    setState(() => _isSaving = false);

    if (success) {
      setState(() {
        _successMessage = 'Profile updated successfully.';
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Profile details saved.'),
          backgroundColor: AppColors.success,
        ),
      );
    } else {
      final authError = ref.read(authControllerProvider).errorMessage;
      setState(() {
        _errorMessage = authError ?? 'Failed to update profile. Please try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authControllerProvider);
    final initialLetter = authState.userName.isNotEmpty
        ? authState.userName[0].toUpperCase()
        : 'C';

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(
          'Edit Profile',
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
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // 1. Avatar & Initial Preview
                  Center(
                    child: Stack(
                      children: [
                        Container(
                          width: 88,
                          height: 88,
                          decoration: const BoxDecoration(
                            color: AppColors.primaryContainer,
                            shape: BoxShape.circle,
                          ),
                          child: Center(
                            child: Text(
                              initialLetter,
                              style: AppTypography.displayMedium(AppColors.primary).copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          bottom: 0,
                          right: 0,
                          child: InkWell(
                            onTap: () {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'Profile photo uploads are currently disabled. Avatar initials are used for privacy.',
                                  ),
                                ),
                              );
                            },
                            borderRadius: BorderRadius.circular(16),
                            child: Container(
                              padding: const EdgeInsets.all(6),
                              decoration: BoxDecoration(
                                color: AppColors.primary,
                                shape: BoxShape.circle,
                                border: Border.all(color: AppColors.surface, width: 2),
                              ),
                              child: const Icon(
                                Icons.camera_alt_outlined,
                                size: 16,
                                color: AppColors.textInverse,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  AppSpacing.gapVerticalSm,
                  Center(
                    child: Text(
                      'Profile Photo: Storage bucket unconfigured (Initials active)',
                      style: AppTypography.caption(AppColors.textDisabled),
                    ),
                  ),
                  AppSpacing.gapVerticalLg,

                  // Feedback Messages
                  if (_errorMessage != null) ...[
                    Container(
                      padding: AppSpacing.paddingAllMd,
                      decoration: BoxDecoration(
                        color: AppColors.errorContainer,
                        borderRadius: AppRadius.borderMedium,
                        border: Border.all(color: AppColors.error),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.error_outline, color: AppColors.error, size: 20),
                          AppSpacing.gapHorizontalSm,
                          Expanded(
                            child: Text(
                              _errorMessage!,
                              style: AppTypography.bodySmall(AppColors.error),
                            ),
                          ),
                        ],
                      ),
                    ),
                    AppSpacing.gapVerticalMd,
                  ],

                  if (_successMessage != null) ...[
                    Container(
                      padding: AppSpacing.paddingAllMd,
                      decoration: BoxDecoration(
                        color: AppColors.success.withValues(alpha: 0.1),
                        borderRadius: AppRadius.borderMedium,
                        border: Border.all(color: AppColors.success),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.check_circle_outline, color: AppColors.success, size: 20),
                          AppSpacing.gapHorizontalSm,
                          Expanded(
                            child: Text(
                              _successMessage!,
                              style: AppTypography.bodySmall(AppColors.success),
                            ),
                          ),
                        ],
                      ),
                    ),
                    AppSpacing.gapVerticalMd,
                  ],

                  // 2. Form Fields Card
                  GlamCard(
                    padding: AppSpacing.paddingAllLg,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Personal Details',
                          style: AppTypography.titleMedium(AppColors.textPrimary).copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        AppSpacing.gapVerticalMd,

                        // Full Name
                        GlamTextField(
                          controller: _nameController,
                          label: 'Full Name *',
                          hintText: 'e.g. Jerry Sharma',
                          prefixIcon: const Icon(Icons.person_outline, size: 20),
                          validator: _validateName,
                          textInputAction: TextInputAction.next,
                        ),
                        AppSpacing.gapVerticalMd,

                        // Phone Number
                        GlamTextField(
                          controller: _phoneController,
                          label: 'Phone Number *',
                          hintText: 'e.g. +91 98765 00001',
                          prefixIcon: const Icon(Icons.phone_outlined, size: 20),
                          keyboardType: TextInputType.phone,
                          validator: _validatePhone,
                          textInputAction: TextInputAction.next,
                        ),
                        AppSpacing.gapVerticalXs,
                        Row(
                          children: [
                            GlamStatusChip(
                              label: authState.isPhoneVerified
                                  ? 'Phone Verified'
                                  : 'Unverified Phone',
                              variant: authState.isPhoneVerified
                                  ? GlamStatusVariant.success
                                  : GlamStatusVariant.neutral,
                            ),
                            AppSpacing.gapHorizontalXs,
                            Expanded(
                              child: Text(
                                authState.isPhoneVerified
                                    ? 'Verified for SMS & queue alerts'
                                    : 'Verification requires SMS gateway setup',
                                style: AppTypography.caption(AppColors.textDisabled),
                              ),
                            ),
                          ],
                        ),
                        AppSpacing.gapVerticalLg,

                        // Email (Read-Only)
                        GlamTextField(
                          controller: _emailController,
                          label: 'Email Address (Account Identifier)',
                          hintText: 'customer@glamq.in',
                          prefixIcon: const Icon(Icons.email_outlined, size: 20),
                          readOnly: true,
                          enabled: false,
                          helperText: 'Email changes require re-authentication and are managed separately for security.',
                        ),
                        AppSpacing.gapVerticalXs,
                        Row(
                          children: [
                            GlamStatusChip(
                              label: authState.isEmailVerified
                                  ? 'Email Verified'
                                  : 'Verification Pending',
                              variant: authState.isEmailVerified
                                  ? GlamStatusVariant.success
                                  : GlamStatusVariant.warning,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  AppSpacing.gapVerticalXl,

                  // 3. Action Buttons
                  GlamPrimaryButton(
                    label: 'Save Changes',
                    isLoading: _isSaving,
                    onPressed: _isSaving ? null : _handleSave,
                  ),
                  AppSpacing.gapVerticalSm,
                  GlamOutlinedButton(
                    label: 'Cancel',
                    onPressed: _isSaving
                        ? null
                        : () {
                            if (context.canPop()) {
                              context.pop();
                            } else {
                              context.go('/customer/profile');
                            }
                          },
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
