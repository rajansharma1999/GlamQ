import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../app/router.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_radius.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../app/theme/app_typography.dart';
import '../../../../core/utils/responsive.dart';
import '../../../../shared/widgets/glam_brand_header.dart';
import '../../../../shared/widgets/glam_button.dart';
import '../../../../shared/widgets/glam_card.dart';
import '../../../../shared/widgets/glam_section_header.dart';
import '../../../../shared/widgets/glam_text_field.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';
import '../../../../shared/models/user_role.dart';
import '../../domain/models/shop_application.dart';
import '../providers/shop_application_provider.dart';

/// Multi-step shop partner onboarding and registration screen.
class ShopPartnerRegisterScreen extends ConsumerStatefulWidget {
  const ShopPartnerRegisterScreen({super.key});

  @override
  ConsumerState<ShopPartnerRegisterScreen> createState() =>
      _ShopPartnerRegisterScreenState();
}

class _ShopPartnerRegisterScreenState
    extends ConsumerState<ShopPartnerRegisterScreen> {
  int _currentStep = 0;

  // Step 1: Owner Account Controllers
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  // Step 2: Shop Details Controllers
  final _shopNameController = TextEditingController();
  final _addressController = TextEditingController();
  final _hoursController =
      TextEditingController(text: '09:00 AM - 08:00 PM, Mon-Sat');
  String _selectedCategory = 'Salon';

  // Supported MVP business categories
  static const List<String> _supportedCategories = [
    'Salon',
    'Barber',
    'Beauty Parlour',
    'Spa',
    'Boutique',
    'Dry Cleaner',
    'Car & Bike Washing',
    'Car & Bike Servicing',
    'Car & Bike Repairing',
    'Car & Bike Modification',
  ];

  // Step 3: Services Offered - Starts empty for all new applications
  final List<ShopApplicationService> _services = [];

  // Step 4: Verification Details
  String _documentType = 'GSTIN';
  final _documentNumberController = TextEditingController();
  bool _agreedToTerms = false;
  String? _stepError;

  // Tracks whether user explicitly elected to continue with existing authenticated session
  bool _continueWithExistingSession = false;

  @override
  void initState() {
    super.initState();
    // Genuinely new registrants start with a clean form.
    // Active sessions are handled explicitly on Step 0.
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    _shopNameController.dispose();
    _addressController.dispose();
    _hoursController.dispose();
    _documentNumberController.dispose();
    super.dispose();
  }

  /// Explicitly signs out of the current session and resets account controllers.
  Future<void> _signOutActiveSession() async {
    setState(() => _stepError = null);
    await ref.read(authControllerProvider.notifier).logout();
    ref.read(shopApplicationProvider.notifier).clear();
    setState(() {
      _continueWithExistingSession = false;
      _nameController.clear();
      _emailController.clear();
      _phoneController.clear();
      _passwordController.clear();
      _confirmPasswordController.clear();
    });
  }

  void _validateAndAdvance() {
    setState(() => _stepError = null);

    if (_currentStep == 0) {
      if (!_continueWithExistingSession) {
        if (_nameController.text.trim().length < 2) {
          setState(() => _stepError = 'Please enter your full name (at least 2 characters).');
          return;
        }
        if (!_emailController.text.contains('@') || !_emailController.text.contains('.')) {
          setState(() => _stepError = 'Please enter a valid email address.');
          return;
        }
        if (_phoneController.text.trim().length < 10) {
          setState(() => _stepError = 'Please enter a valid 10-digit phone number.');
          return;
        }
        if (_passwordController.text.length < 6) {
          setState(() => _stepError = 'Password must be at least 6 characters.');
          return;
        }
        if (_passwordController.text != _confirmPasswordController.text) {
          setState(() => _stepError = 'Passwords do not match.');
          return;
        }
      }
      setState(() => _currentStep = 1);
    } else if (_currentStep == 1) {
      if (_shopNameController.text.trim().length < 2) {
        setState(() => _stepError = 'Please enter your shop or business name.');
        return;
      }
      if (_addressController.text.trim().length < 5) {
        setState(() => _stepError = 'Please enter full business address (at least 5 characters).');
        return;
      }
      if (_hoursController.text.trim().isEmpty) {
        setState(() => _stepError = 'Please specify your opening hours.');
        return;
      }
      setState(() => _currentStep = 2);
    } else if (_currentStep == 2) {
      if (_services.isEmpty) {
        setState(() => _stepError = 'Please add at least one service offered by your shop.');
        return;
      }
      setState(() => _currentStep = 3);
    }
  }

  Future<void> _submitFullApplication() async {
    setState(() => _stepError = null);

    // In-flight guard: prevent duplicate submission from multiple rapid clicks
    final appState = ref.read(shopApplicationProvider);
    final currentAuthState = ref.read(authControllerProvider);
    if (appState.isSubmitting || currentAuthState.isLoading) return;

    if (_documentNumberController.text.trim().isEmpty) {
      setState(() => _stepError = 'Please provide your $_documentType registration number.');
      return;
    }

    if (!_agreedToTerms) {
      setState(() => _stepError = 'Please acknowledge the verification declaration to proceed.');
      return;
    }

    final authNotifier = ref.read(authControllerProvider.notifier);
    var authState = ref.read(authControllerProvider);

    // 1. If not continuing with an existing session, create new account first
    if (!_continueWithExistingSession) {
      // If the caller is already authenticated with the identical email, reuse session
      final inputEmail = _emailController.text.trim().toLowerCase();
      if (authState.isAuthenticated &&
          authState.email != null &&
          authState.email!.toLowerCase() == inputEmail) {
        _continueWithExistingSession = true;
      } else {
        final success = await authNotifier.signUpWithEmail(
          email: _emailController.text.trim(),
          password: _passwordController.text.trim(),
          name: _nameController.text.trim(),
          phone: _phoneController.text.trim(),
        );

        if (!success) {
          final err = ref.read(authControllerProvider).errorMessage;
          setState(() => _stepError = err ?? 'Failed to create partner account.');
          return;
        }
        authState = ref.read(authControllerProvider);
        // Mark session preserved so subsequent retries on submission error do not attempt duplicate sign-up
        _continueWithExistingSession = true;
      }
    }

    // 2. Submit the shop application
    final appNotifier = ref.read(shopApplicationProvider.notifier);
    final submitted = await appNotifier.submitApplication(
      applicantName: _nameController.text.trim().isNotEmpty
          ? _nameController.text.trim()
          : authState.userName,
      applicantPhone: _phoneController.text.trim().isNotEmpty
          ? _phoneController.text.trim()
          : (authState.phone ?? '+91 98765 00001'),
      applicantEmail: _emailController.text.trim().isNotEmpty
          ? _emailController.text.trim()
          : (authState.email ?? 'owner@glamq.in'),
      shopName: _shopNameController.text.trim(),
      category: _selectedCategory,
      businessAddress: _addressController.text.trim(),
      openingHours: _hoursController.text.trim(),
      services: _services,
      verificationDetails: {
        'doc_type': _documentType,
        'doc_number': _documentNumberController.text.trim(),
      },
      ownerId: authState.userId,
    );

    if (!mounted) return;

    if (submitted) {
      context.go(AppRoutes.partnerApplicationStatus);
    } else {
      final err = ref.read(shopApplicationProvider).errorMessage;
      setState(() => _stepError = err ?? 'Failed to submit application. Please try again.');
    }
  }

  void _showAddServiceDialog() {
    final nameCtrl = TextEditingController();
    final priceCtrl = TextEditingController(text: '300');
    final durationCtrl = TextEditingController(text: '30');
    String serviceCategory = _selectedCategory;

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text(
          'Add Service',
          style: AppTypography.titleMedium(AppColors.textPrimary).copyWith(fontWeight: FontWeight.bold),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            GlamTextField(
              controller: nameCtrl,
              label: 'Service Name',
              hintText: 'e.g. Hair Spa',
            ),
            AppSpacing.gapVerticalSm,
            GlamTextField(
              controller: priceCtrl,
              label: 'Price (₹)',
              hintText: '300',
              keyboardType: TextInputType.number,
            ),
            AppSpacing.gapVerticalSm,
            GlamTextField(
              controller: durationCtrl,
              label: 'Duration (Minutes)',
              hintText: '30',
              keyboardType: TextInputType.number,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text('Cancel', style: AppTypography.button(AppColors.textSecondary)),
          ),
          GlamPrimaryButton(
            label: 'Add',
            isFullWidth: false,
            onPressed: () {
              final name = nameCtrl.text.trim();
              final priceInRs = double.tryParse(priceCtrl.text.trim()) ?? 0;
              final duration = int.tryParse(durationCtrl.text.trim()) ?? 30;

              if (name.isNotEmpty && priceInRs > 0) {
                setState(() {
                  _services.add(
                    ShopApplicationService(
                      name: name,
                      category: serviceCategory,
                      pricePaise: (priceInRs * 100).toInt(),
                      durationMinutes: duration,
                    ),
                  );
                });
                Navigator.of(ctx).pop();
              }
            },
          ),
        ],
      ),
    );
  }

  void _showEditServiceDialog(int index) {
    final service = _services[index];
    final nameCtrl = TextEditingController(text: service.name);
    final priceCtrl = TextEditingController(text: service.priceRupees.toStringAsFixed(0));
    final durationCtrl = TextEditingController(text: service.durationMinutes.toString());
    final serviceCategory = service.category;

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text(
          'Edit Service',
          style: AppTypography.titleMedium(AppColors.textPrimary).copyWith(fontWeight: FontWeight.bold),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            GlamTextField(
              controller: nameCtrl,
              label: 'Service Name',
            ),
            AppSpacing.gapVerticalSm,
            GlamTextField(
              controller: priceCtrl,
              label: 'Price (₹)',
              keyboardType: TextInputType.number,
            ),
            AppSpacing.gapVerticalSm,
            GlamTextField(
              controller: durationCtrl,
              label: 'Duration (Minutes)',
              keyboardType: TextInputType.number,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text('Cancel', style: AppTypography.button(AppColors.textSecondary)),
          ),
          GlamPrimaryButton(
            label: 'Save Changes',
            isFullWidth: false,
            onPressed: () {
              final name = nameCtrl.text.trim();
              final priceInRs = double.tryParse(priceCtrl.text.trim()) ?? 0;
              final duration = int.tryParse(durationCtrl.text.trim()) ?? 30;

              if (name.isNotEmpty && priceInRs > 0) {
                setState(() {
                  _services[index] = ShopApplicationService(
                    name: name,
                    category: serviceCategory,
                    pricePaise: (priceInRs * 100).toInt(),
                    durationMinutes: duration,
                    description: service.description,
                  );
                });
                Navigator.of(ctx).pop();
              }
            },
          ),
        ],
      ),
    );
  }

  void _loadCategorySuggestions() {
    final suggestions = _getSuggestionsForCategory(_selectedCategory);
    setState(() {
      _services.addAll(suggestions);
    });
  }

  static List<ShopApplicationService> _getSuggestionsForCategory(String category) {
    switch (category) {
      case 'Salon':
        return const [
          ShopApplicationService(
            name: 'Haircut & Styling',
            category: 'Salon',
            pricePaise: 35000,
            durationMinutes: 30,
            description: 'Standard hair styling and grooming',
          ),
          ShopApplicationService(
            name: 'Hair Wash & Blow Dry',
            category: 'Salon',
            pricePaise: 25000,
            durationMinutes: 20,
            description: 'Shampoo wash with professional blow dry',
          ),
          ShopApplicationService(
            name: 'Hair Spa Treatment',
            category: 'Salon',
            pricePaise: 80000,
            durationMinutes: 45,
            description: 'Deep conditioning scalp and hair therapy',
          ),
        ];
      case 'Barber':
        return const [
          ShopApplicationService(
            name: "Men's Classic Haircut",
            category: 'Barber',
            pricePaise: 20000,
            durationMinutes: 25,
            description: 'Classic clipper and scissor haircut',
          ),
          ShopApplicationService(
            name: 'Beard Trim & Styling',
            category: 'Barber',
            pricePaise: 15000,
            durationMinutes: 15,
            description: 'Precision beard shaping and edging',
          ),
          ShopApplicationService(
            name: 'Hot Towel Shave',
            category: 'Barber',
            pricePaise: 25000,
            durationMinutes: 20,
            description: 'Traditional hot towel straight-razor shave',
          ),
        ];
      case 'Spa':
        return const [
          ShopApplicationService(
            name: 'Full Body Aromatherapy Massage',
            category: 'Spa',
            pricePaise: 180000,
            durationMinutes: 60,
            description: 'Relaxing full body essential oil massage',
          ),
          ShopApplicationService(
            name: 'Foot Reflexology',
            category: 'Spa',
            pricePaise: 70000,
            durationMinutes: 30,
            description: 'Therapeutic pressure-point foot massage',
          ),
        ];
      case 'Beauty Parlour':
        return const [
          ShopApplicationService(
            name: 'Fruit Facial & Clean-up',
            category: 'Beauty Parlour',
            pricePaise: 65000,
            durationMinutes: 45,
            description: 'Herbal fruit facial cleansing and scrub',
          ),
          ShopApplicationService(
            name: 'Eyebrow Threading & Upper Lip',
            category: 'Beauty Parlour',
            pricePaise: 10000,
            durationMinutes: 15,
            description: 'Precision threading and hair removal',
          ),
        ];
      case 'Boutique':
        return const [
          ShopApplicationService(
            name: 'Custom Blouse & Dress Stitching',
            category: 'Boutique',
            pricePaise: 80000,
            durationMinutes: 60,
            description: 'Made-to-measure tailored stitching',
          ),
          ShopApplicationService(
            name: 'Garment Alteration & Fitting',
            category: 'Boutique',
            pricePaise: 25000,
            durationMinutes: 20,
            description: 'Fitting adjustment and hemming',
          ),
        ];
      case 'Dry Cleaner':
        return const [
          ShopApplicationService(
            name: 'Suit & Blazer Dry Cleaning',
            category: 'Dry Cleaner',
            pricePaise: 35000,
            durationMinutes: 30,
            description: 'Professional garment cleaning and steam press',
          ),
          ShopApplicationService(
            name: 'Curtains & Drapery Cleaning',
            category: 'Dry Cleaner',
            pricePaise: 50000,
            durationMinutes: 45,
            description: 'Deep fabric cleaning and conditioning',
          ),
        ];
      case 'Car & Bike Washing':
        return const [
          ShopApplicationService(
            name: 'Foam Wash & Interior Vacuum',
            category: 'Car & Bike Washing',
            pricePaise: 45000,
            durationMinutes: 40,
            description: 'High-pressure foam wash and interior clean',
          ),
          ShopApplicationService(
            name: 'Full Body Wax & Polish',
            category: 'Car & Bike Washing',
            pricePaise: 120000,
            durationMinutes: 60,
            description: 'Machine polish and protective wax coat',
          ),
        ];
      case 'Car & Bike Servicing':
        return const [
          ShopApplicationService(
            name: 'General Periodic Maintenance',
            category: 'Car & Bike Servicing',
            pricePaise: 120000,
            durationMinutes: 90,
            description: 'Comprehensive 40-point vehicle check and tune-up',
          ),
          ShopApplicationService(
            name: 'Engine Oil & Filter Change',
            category: 'Car & Bike Servicing',
            pricePaise: 60000,
            durationMinutes: 30,
            description: 'Full synthetic oil replacement with filter',
          ),
        ];
      case 'Car & Bike Repairing':
        return const [
          ShopApplicationService(
            name: 'Brake Inspection & Pad Replacement',
            category: 'Car & Bike Repairing',
            pricePaise: 75000,
            durationMinutes: 45,
            description: 'Brake system check and pad replacement',
          ),
          ShopApplicationService(
            name: 'Wheel Alignment & Balancing',
            category: 'Car & Bike Repairing',
            pricePaise: 45000,
            durationMinutes: 30,
            description: 'Laser wheel alignment and rim balancing',
          ),
        ];
      case 'Car & Bike Modification':
        return const [
          ShopApplicationService(
            name: 'Vinyl Wrap / Decal Application',
            category: 'Car & Bike Modification',
            pricePaise: 250000,
            durationMinutes: 120,
            description: 'Custom body vinyl accents and styling',
          ),
          ShopApplicationService(
            name: 'Aftermarket Exhaust Installation',
            category: 'Car & Bike Modification',
            pricePaise: 350000,
            durationMinutes: 90,
            description: 'Performance exhaust fitting and clamp check',
          ),
        ];
      default:
        return [
          ShopApplicationService(
            name: '$category Standard Service',
            category: category,
            pricePaise: 30000,
            durationMinutes: 30,
            description: 'Core service offering for $category',
          ),
        ];
    }
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authControllerProvider);
    final appState = ref.watch(shopApplicationProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(
          'Register Your Shop',
          style: AppTypography.titleLarge(AppColors.textInverse).copyWith(fontWeight: FontWeight.bold),
        ),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: AppColors.textInverse),
          onPressed: () {
            if (_currentStep > 0) {
              setState(() => _currentStep--);
            } else {
              context.go('${AppRoutes.auth}?role=shop_owner');
            }
          },
        ),
        actions: [
          TextButton(
            onPressed: () => context.go('${AppRoutes.auth}?role=shop_owner'),
            child: Text(
              'Sign In',
              style: AppTypography.button(AppColors.primaryContainer),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: ResponsiveContainer(
          maxWidth: 640,
          padding: AppSpacing.screenPadding,
          child: ListView(
            children: [
              const GlamBrandHeader(),
              AppSpacing.gapVerticalMd,

              // Onboarding Progress Header
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _buildStepIndicator(0, 'Account'),
                  _buildStepIndicator(1, 'Shop'),
                  _buildStepIndicator(2, 'Services'),
                  _buildStepIndicator(3, 'Verify'),
                ],
              ),
              AppSpacing.gapVerticalMd,

              // Review process explanation banner
              Container(
                padding: AppSpacing.paddingAllSm,
                decoration: BoxDecoration(
                  color: AppColors.primaryContainer.withValues(alpha: 0.35),
                  borderRadius: AppRadius.borderMedium,
                  border: Border.all(color: AppColors.primary.withValues(alpha: 0.2)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.verified_outlined, color: AppColors.primary, size: 20),
                    AppSpacing.gapHorizontalSm,
                    Expanded(
                      child: Text(
                        'GlamQ reviews all partner shops before listing. You can track your approval status anytime.',
                        style: AppTypography.caption(AppColors.textSecondary),
                      ),
                    ),
                  ],
                ),
              ),
              AppSpacing.gapVerticalMd,

              // Step Error Banner
              if (_stepError != null) ...[
                Container(
                  padding: AppSpacing.paddingAllSm,
                  decoration: BoxDecoration(
                    color: AppColors.error.withValues(alpha: 0.1),
                    borderRadius: AppRadius.borderMedium,
                    border: Border.all(color: AppColors.error.withValues(alpha: 0.3)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.error_outline, color: AppColors.error, size: 20),
                      AppSpacing.gapHorizontalSm,
                      Expanded(
                        child: Text(
                          _stepError!,
                          style: AppTypography.bodySmall(AppColors.error),
                        ),
                      ),
                    ],
                  ),
                ),
                AppSpacing.gapVerticalMd,
              ],

              // STEP 0: Owner Account
              if (_currentStep == 0) _buildStep0Account(authState),

              // STEP 1: Shop Profile & Category
              if (_currentStep == 1) _buildStep1ShopDetails(),

              // STEP 2: Services Offered
              if (_currentStep == 2) _buildStep2Services(),

              // STEP 3: Verification & Review
              if (_currentStep == 3) _buildStep3Verification(appState),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStepIndicator(int stepIndex, String title) {
    final isDone = _currentStep > stepIndex;
    final isCurrent = _currentStep == stepIndex;

    return Expanded(
      child: Column(
        children: [
          CircleAvatar(
            radius: 14,
            backgroundColor: isDone
                ? AppColors.success
                : isCurrent
                    ? AppColors.primary
                    : AppColors.surfaceVariant,
            child: isDone
                ? const Icon(Icons.check, size: 16, color: AppColors.textInverse)
                : Text(
                    '${stepIndex + 1}',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: isCurrent ? AppColors.textInverse : AppColors.textSecondary,
                    ),
                  ),
          ),
          AppSpacing.gapVerticalXxs,
          Text(
            title,
            style: TextStyle(
              fontSize: 11,
              fontWeight: isCurrent ? FontWeight.bold : FontWeight.normal,
              color: isCurrent ? AppColors.primary : AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStep0Account(AuthState authState) {
    // Determine active account scenario
    final isDefaultDemo = authState.isDefaultCustomerDemo;
    final isCustomAuthenticated = authState.isAuthenticated && !isDefaultDemo;

    return GlamCard(
      padding: AppSpacing.paddingAllLg,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const GlamSectionHeader(
            title: 'Owner Account',
            subtitle: 'Enter your partner credentials for storefront administration',
          ),
          AppSpacing.gapVerticalMd,

          // 1. If active authenticated customer/user detected and not yet chosen to continue
          if (isCustomAuthenticated && !_continueWithExistingSession) ...[
            Container(
              padding: AppSpacing.paddingAllMd,
              decoration: BoxDecoration(
                color: AppColors.info.withValues(alpha: 0.08),
                borderRadius: AppRadius.borderMedium,
                border: Border.all(color: AppColors.info.withValues(alpha: 0.3)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.account_circle_outlined, color: AppColors.info, size: 24),
                      AppSpacing.gapHorizontalSm,
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Active Session: ${authState.userName}',
                              style: AppTypography.titleSmall(AppColors.textPrimary).copyWith(fontWeight: FontWeight.bold),
                            ),
                            Text(
                              '${authState.email ?? authState.phone ?? "No contact"} • ${authState.role == UserRole.customer ? "Customer Account" : "Partner Account"}',
                              style: AppTypography.caption(AppColors.textSecondary),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  AppSpacing.gapVerticalSm,
                  Text(
                    'You are already signed in. You can continue shop registration with this account, or sign out to create a dedicated partner account.',
                    style: AppTypography.bodySmall(AppColors.textPrimary),
                  ),
                  AppSpacing.gapVerticalMd,
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      GlamPrimaryButton(
                        label: 'Continue as ${authState.userName}',
                        icon: const Icon(Icons.arrow_forward, size: 16),
                        isFullWidth: false,
                        onPressed: () {
                          setState(() {
                            _continueWithExistingSession = true;
                            _nameController.text = authState.userName;
                            if (authState.phone != null) _phoneController.text = authState.phone!;
                            if (authState.email != null) _emailController.text = authState.email!;
                          });
                        },
                      ),
                      GlamOutlinedButton(
                        label: 'Sign Out & Register New',
                        icon: const Icon(Icons.logout, size: 16),
                        isFullWidth: false,
                        onPressed: _signOutActiveSession,
                      ),
                    ],
                  ),
                ],
              ),
            ),
            AppSpacing.gapVerticalMd,
          ]

          // 2. If user explicitly chose to continue with an existing session (real or demo)
          else if (_continueWithExistingSession && authState.isAuthenticated) ...[
            Container(
              padding: AppSpacing.paddingAllMd,
              decoration: BoxDecoration(
                color: AppColors.success.withValues(alpha: 0.08),
                borderRadius: AppRadius.borderMedium,
                border: Border.all(color: AppColors.success.withValues(alpha: 0.3)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.check_circle_outline, color: AppColors.success, size: 24),
                      AppSpacing.gapHorizontalSm,
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Registering as ${authState.userName}',
                              style: AppTypography.titleSmall(AppColors.textPrimary).copyWith(fontWeight: FontWeight.bold),
                            ),
                            Text(
                              authState.email ?? authState.phone ?? (isDefaultDemo ? 'Demo Account' : 'Partner Account'),
                              style: AppTypography.caption(AppColors.textSecondary),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  AppSpacing.gapVerticalSm,
                  Text(
                    isDefaultDemo
                        ? 'Using offline demo identity "Jerry" for test registration.'
                        : 'Using your signed-in account credentials for shop owner registration.',
                    style: AppTypography.caption(AppColors.textSecondary),
                  ),
                  AppSpacing.gapVerticalSm,
                  OutlinedButton.icon(
                    icon: const Icon(Icons.logout, size: 16),
                    label: const Text('Sign Out & Register Different Account'),
                    onPressed: _signOutActiveSession,
                  ),
                ],
              ),
            ),
            AppSpacing.gapVerticalMd,
          ]

          // 3. New Partner Registration Form (Default for unauthenticated and default demo)
          else ...[
            if (isDefaultDemo) ...[
              Container(
                padding: AppSpacing.paddingAllMd,
                decoration: BoxDecoration(
                  color: AppColors.secondary.withValues(alpha: 0.08),
                  borderRadius: AppRadius.borderMedium,
                  border: Border.all(color: AppColors.secondary.withValues(alpha: 0.25)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.science_outlined, color: AppColors.secondary, size: 20),
                        AppSpacing.gapHorizontalSm,
                        Expanded(
                          child: Text(
                            'Offline Demo Session (Jerry Active)',
                            style: AppTypography.titleSmall(AppColors.secondary).copyWith(fontWeight: FontWeight.bold),
                          ),
                        ),
                      ],
                    ),
                    AppSpacing.gapVerticalXs,
                    Text(
                      'Demo customer profile is active in offline mode. Enter your partner details below to register a new shop account, or continue with demo customer.',
                      style: AppTypography.caption(AppColors.textSecondary),
                    ),
                    AppSpacing.gapVerticalSm,
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        OutlinedButton.icon(
                          icon: const Icon(Icons.person_pin_outlined, size: 16),
                          label: const Text('Use Jerry (Demo)'),
                          onPressed: () {
                            setState(() {
                              _continueWithExistingSession = true;
                              _nameController.text = authState.userName;
                              if (authState.phone != null) _phoneController.text = authState.phone!;
                              if (authState.email != null) _emailController.text = authState.email!;
                            });
                          },
                        ),
                        TextButton.icon(
                          icon: const Icon(Icons.logout, size: 16, color: AppColors.error),
                          label: const Text('Sign Out Demo', style: TextStyle(color: AppColors.error)),
                          onPressed: _signOutActiveSession,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              AppSpacing.gapVerticalMd,
            ],

            GlamTextField(
              controller: _nameController,
              label: 'Owner Full Name',
              hintText: 'e.g. Ramesh Kumar',
              prefixIcon: const Icon(Icons.person_outline, size: 20),
            ),
            AppSpacing.gapVerticalSm,
            GlamTextField(
              controller: _phoneController,
              label: 'Owner Phone Number',
              hintText: '+91 98765 00001',
              keyboardType: TextInputType.phone,
              prefixIcon: const Icon(Icons.phone_outlined, size: 20),
            ),
            AppSpacing.gapVerticalSm,
            GlamTextField(
              controller: _emailController,
              label: 'Partner Email Address',
              hintText: 'owner@salon.com',
              keyboardType: TextInputType.emailAddress,
              prefixIcon: const Icon(Icons.email_outlined, size: 20),
            ),
            AppSpacing.gapVerticalSm,
            GlamTextField(
              controller: _passwordController,
              label: 'Account Password',
              hintText: '••••••••',
              obscureText: true,
              prefixIcon: const Icon(Icons.lock_outline, size: 20),
            ),
            AppSpacing.gapVerticalSm,
            GlamTextField(
              controller: _confirmPasswordController,
              label: 'Confirm Password',
              hintText: '••••••••',
              obscureText: true,
              prefixIcon: const Icon(Icons.lock_clock_outlined, size: 20),
            ),
            AppSpacing.gapVerticalMd,
          ],

          if (!isCustomAuthenticated || _continueWithExistingSession) ...[
            GlamPrimaryButton(
              label: 'Continue to Shop Details',
              icon: const Icon(Icons.arrow_forward, size: 18),
              onPressed: _validateAndAdvance,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildStep1ShopDetails() {
    return GlamCard(
      padding: AppSpacing.paddingAllLg,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const GlamSectionHeader(
            title: 'Shop Details & Category',
            subtitle: 'Provide your storefront name, category, and address',
          ),
          AppSpacing.gapVerticalMd,

          GlamTextField(
            controller: _shopNameController,
            label: 'Shop / Business Name',
            hintText: 'e.g. Apex Hair Studio',
            prefixIcon: const Icon(Icons.storefront_outlined, size: 20),
          ),
          AppSpacing.gapVerticalMd,

          Text(
            'Supported Business Category',
            style: AppTypography.titleSmall(AppColors.textPrimary).copyWith(fontWeight: FontWeight.w600),
          ),
          AppSpacing.gapVerticalXs,
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _supportedCategories.map((cat) {
              final isSelected = _selectedCategory == cat;
              return ChoiceChip(
                label: Text(cat),
                selected: isSelected,
                onSelected: (_) => setState(() {
                  _selectedCategory = cat;
                }),
                selectedColor: AppColors.primary,
                labelStyle: TextStyle(
                  color: isSelected ? AppColors.textInverse : AppColors.textPrimary,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              );
            }).toList(),
          ),
          AppSpacing.gapVerticalMd,

          GlamTextField(
            controller: _addressController,
            label: 'Full Business Address',
            hintText: 'e.g. 14 Park Street, Indiranagar, Bangalore - 560038',
            prefixIcon: const Icon(Icons.location_on_outlined, size: 20),
            maxLines: 2,
          ),
          AppSpacing.gapVerticalSm,

          GlamTextField(
            controller: _hoursController,
            label: 'Opening Hours & Days',
            hintText: '09:00 AM - 08:00 PM, Mon-Sat',
            prefixIcon: const Icon(Icons.access_time_outlined, size: 20),
          ),
          AppSpacing.gapVerticalLg,

          Row(
            children: [
              Expanded(
                child: GlamOutlinedButton(
                  label: 'Back',
                  onPressed: () => setState(() => _currentStep = 0),
                ),
              ),
              AppSpacing.gapHorizontalMd,
              Expanded(
                child: GlamPrimaryButton(
                  label: 'Next: Services',
                  icon: const Icon(Icons.arrow_forward, size: 18),
                  onPressed: _validateAndAdvance,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStep2Services() {
    return GlamCard(
      padding: AppSpacing.paddingAllLg,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Expanded(
                child: GlamSectionHeader(
                  title: 'Services & Pricing',
                  subtitle: 'List initial services offered by your storefront',
                ),
              ),
              if (_services.isNotEmpty) ...[
                GlamOutlinedButton(
                  label: '+ Add Service',
                  isFullWidth: false,
                  onPressed: _showAddServiceDialog,
                ),
              ],
            ],
          ),
          AppSpacing.gapVerticalMd,

          if (_services.isEmpty) ...[
            Container(
              padding: AppSpacing.paddingAllLg,
              decoration: BoxDecoration(
                color: AppColors.surfaceVariant.withValues(alpha: 0.2),
                borderRadius: AppRadius.borderMedium,
                border: Border.all(color: AppColors.surfaceVariant),
              ),
              child: Column(
                children: [
                  CircleAvatar(
                    radius: 28,
                    backgroundColor: AppColors.primaryContainer,
                    child: const Icon(Icons.design_services_outlined, color: AppColors.primary, size: 28),
                  ),
                  AppSpacing.gapVerticalMd,
                  Text(
                    'No Services Added Yet',
                    style: AppTypography.titleMedium(AppColors.textPrimary).copyWith(fontWeight: FontWeight.bold),
                  ),
                  AppSpacing.gapVerticalXs,
                  Text(
                    'Add the initial services and pricing offered by your storefront. At least one service is required before submitting your application.',
                    textAlign: TextAlign.center,
                    style: AppTypography.bodySmall(AppColors.textSecondary),
                  ),
                  AppSpacing.gapVerticalLg,
                  GlamPrimaryButton(
                    label: '+ Add Your First Service',
                    icon: const Icon(Icons.add, size: 18),
                    onPressed: _showAddServiceDialog,
                  ),
                  AppSpacing.gapVerticalSm,
                  GlamOutlinedButton(
                    label: 'Load suggested services for $_selectedCategory',
                    icon: const Icon(Icons.auto_awesome_outlined, size: 16),
                    onPressed: _loadCategorySuggestions,
                  ),
                ],
              ),
            ),
          ] else ...[
            ...List.generate(_services.length, (index) {
              final s = _services[index];
              return Container(
                margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                padding: AppSpacing.paddingAllMd,
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: AppRadius.borderMedium,
                  border: Border.all(color: AppColors.surfaceVariant),
                ),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 18,
                      backgroundColor: AppColors.primaryContainer,
                      child: const Icon(Icons.spa_outlined, color: AppColors.primary, size: 18),
                    ),
                    AppSpacing.gapHorizontalMd,
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            s.name,
                            style: AppTypography.titleSmall(AppColors.textPrimary).copyWith(fontWeight: FontWeight.bold),
                          ),
                          Text(
                            '${s.category} • ${s.durationMinutes} mins',
                            style: AppTypography.caption(AppColors.textSecondary),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      '₹${s.priceRupees.toStringAsFixed(0)}',
                      style: AppTypography.titleSmall(AppColors.primary).copyWith(fontWeight: FontWeight.bold),
                    ),
                    AppSpacing.gapHorizontalSm,
                    IconButton(
                      icon: const Icon(Icons.edit_outlined, size: 20, color: AppColors.textSecondary),
                      tooltip: 'Edit Service',
                      onPressed: () => _showEditServiceDialog(index),
                    ),
                    IconButton(
                      icon: const Icon(Icons.delete_outline, size: 20, color: AppColors.error),
                      tooltip: 'Delete Service',
                      onPressed: () => setState(() => _services.removeAt(index)),
                    ),
                  ],
                ),
              );
            }),
            AppSpacing.gapVerticalSm,
            Row(
              children: [
                Expanded(
                  child: GlamOutlinedButton(
                    label: '+ Add Another Service',
                    icon: const Icon(Icons.add, size: 16),
                    onPressed: _showAddServiceDialog,
                  ),
                ),
              ],
            ),
          ],

          AppSpacing.gapVerticalLg,
          Row(
            children: [
              Expanded(
                child: GlamOutlinedButton(
                  label: 'Back',
                  onPressed: () => setState(() => _currentStep = 1),
                ),
              ),
              AppSpacing.gapHorizontalMd,
              Expanded(
                child: GlamPrimaryButton(
                  label: 'Next: Verification',
                  icon: const Icon(Icons.arrow_forward, size: 18),
                  onPressed: _validateAndAdvance,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStep3Verification(ShopApplicationState appState) {
    return GlamCard(
      padding: AppSpacing.paddingAllLg,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const GlamSectionHeader(
            title: 'Business Verification & Review',
            subtitle: 'Provide verification credentials and confirm application details',
          ),
          AppSpacing.gapVerticalMd,

          Text(
            'Document Verification Type',
            style: AppTypography.titleSmall(AppColors.textPrimary).copyWith(fontWeight: FontWeight.w600),
          ),
          AppSpacing.gapVerticalXs,
          DropdownButtonFormField<String>(
            initialValue: _documentType,
            decoration: const InputDecoration(
              border: OutlineInputBorder(),
              contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            ),
            items: const [
              DropdownMenuItem(value: 'GSTIN', child: Text('GSTIN (Goods & Services Tax)')),
              DropdownMenuItem(value: 'PAN', child: Text('Business PAN Number')),
              DropdownMenuItem(value: 'Trade License', child: Text('Municipal Trade License')),
              DropdownMenuItem(value: 'Shop Act', child: Text('Shop & Establishment Registration')),
            ],
            onChanged: (val) {
              if (val != null) setState(() => _documentType = val);
            },
          ),
          AppSpacing.gapVerticalMd,

          GlamTextField(
            controller: _documentNumberController,
            label: '$_documentType Registration Number',
            hintText: 'e.g. 29ABCDE1234F1Z5',
            prefixIcon: const Icon(Icons.badge_outlined, size: 20),
          ),
          AppSpacing.gapVerticalMd,

          // Summary Card
          Container(
            padding: AppSpacing.paddingAllMd,
            decoration: BoxDecoration(
              color: AppColors.surfaceVariant.withValues(alpha: 0.5),
              borderRadius: AppRadius.borderMedium,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Application Summary',
                  style: AppTypography.titleSmall(AppColors.textPrimary).copyWith(fontWeight: FontWeight.bold),
                ),
                AppSpacing.gapVerticalXs,
                Text('• Shop Name: ${_shopNameController.text.trim()}'),
                Text('• Category: $_selectedCategory'),
                Text('• Address: ${_addressController.text.trim()}'),
                Text('• Services: ${_services.length} services configured'),
                Text('• Verification: $_documentType'),
              ],
            ),
          ),
          AppSpacing.gapVerticalMd,

          // Quality Agreement Checkbox
          CheckboxListTile(
            value: _agreedToTerms,
            onChanged: (val) => setState(() => _agreedToTerms = val ?? false),
            title: Text(
              'I certify that all details are accurate. I understand that GlamQ verifies partner credentials before storefront activation.',
              style: AppTypography.bodySmall(AppColors.textPrimary),
            ),
            controlAffinity: ListTileControlAffinity.leading,
            contentPadding: EdgeInsets.zero,
          ),
          AppSpacing.gapVerticalMd,

          Row(
            children: [
              Expanded(
                child: GlamOutlinedButton(
                  label: 'Back',
                  onPressed: () => setState(() => _currentStep = 2),
                ),
              ),
              AppSpacing.gapHorizontalMd,
              Expanded(
                child: GlamPrimaryButton(
                  label: appState.isSubmitting ? 'Submitting...' : 'Submit Application',
                  icon: appState.isSubmitting
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: AppColors.textInverse,
                          ),
                        )
                      : const Icon(Icons.send_outlined, size: 18),
                  onPressed: appState.isSubmitting ? null : _submitFullApplication,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
