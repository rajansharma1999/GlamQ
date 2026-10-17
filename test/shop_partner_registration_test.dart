import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:glamq/app/router.dart';
import 'package:glamq/app/theme/app_theme.dart';
import 'package:glamq/core/services/supabase_service.dart';
import 'package:glamq/features/auth/presentation/controllers/auth_controller.dart';
import 'package:glamq/features/shop_owner/data/repositories/shop_application_repository.dart';
import 'package:glamq/features/shop_owner/domain/models/shop_application.dart';
import 'package:glamq/features/shop_owner/presentation/providers/shop_application_provider.dart';
import 'package:glamq/features/shop_owner/presentation/screens/shop_application_status_screen.dart';
import 'package:glamq/features/shop_owner/presentation/screens/shop_partner_register_screen.dart';
import 'package:glamq/shared/models/user_role.dart';
import 'package:glamq/shared/widgets/glam_text_field.dart';

class MockUnauthenticatedAuthNotifier extends AuthController {
  @override
  AuthState build() {
    return const AuthState(
      role: UserRole.customer,
      userName: 'Guest',
      shopName: '',
      isAuthenticated: false,
      isLoading: false,
    );
  }
}

class MockActiveCustomerAuthNotifier extends AuthController {
  @override
  AuthState build() {
    return const AuthState(
      role: UserRole.customer,
      userName: 'Priya Sharma',
      shopName: '',
      isAuthenticated: true,
      userId: 'customer-priya-uuid',
      email: 'priya@example.com',
      phone: '+91 98765 44321',
      isLoading: false,
    );
  }
}

class SpyAuthNotifier extends AuthController {
  int signUpCalls = 0;

  @override
  AuthState build() {
    return const AuthState(
      role: UserRole.customer,
      userName: 'Guest',
      shopName: '',
      isAuthenticated: false,
      isLoading: false,
    );
  }

  @override
  Future<bool> signUpWithEmail({
    required String email,
    required String password,
    String? name,
    String? phone,
  }) async {
    signUpCalls++;
    state = state.copyWith(
      isAuthenticated: true,
      userId: 'spy-user-123',
      email: email,
      phone: phone,
      userName: name ?? 'New Partner',
      role: UserRole.customer,
      isLoading: false,
    );
    return true;
  }
}

class EmailUnconfirmedAuthNotifier extends AuthController {
  @override
  AuthState build() {
    return const AuthState(
      role: UserRole.customer,
      userName: 'Guest',
      shopName: '',
      isAuthenticated: false,
      isLoading: false,
    );
  }

  @override
  Future<bool> signUpWithEmail({
    required String email,
    required String password,
    String? name,
    String? phone,
  }) async {
    state = state.copyWith(
      isLoading: false,
      errorMessage: 'Registration received! Please check your email ($email) to confirm your account before logging in.',
    );
    return false;
  }
}

class FlakyShopApplicationRepository extends ShopApplicationRepository {
  int submitCalls = 0;
  final bool shouldFailFirst;

  FlakyShopApplicationRepository({this.shouldFailFirst = true})
      : super(isInitialized: false);

  @override
  Future<ShopApplication> submitApplication({
    required String applicantName,
    required String applicantPhone,
    required String applicantEmail,
    required String shopName,
    required String category,
    required String businessAddress,
    required String openingHours,
    List<ShopApplicationService> services = const [],
    Map<String, dynamic> verificationDetails = const {},
    String? ownerId,
  }) async {
    submitCalls++;
    if (shouldFailFirst && submitCalls == 1) {
      throw Exception('Transient network timeout. Please retry.');
    }
    final app = ShopApplication(
      id: 'app_retry_test_1',
      ownerId: ownerId ?? 'retry-user-id',
      applicantName: applicantName,
      applicantPhone: applicantPhone,
      applicantEmail: applicantEmail,
      shopName: shopName,
      category: category,
      businessAddress: businessAddress,
      openingHours: openingHours,
      services: services,
      verificationDetails: verificationDetails,
      status: ShopApplicationStatus.submitted,
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );
    setMockApplication(app);
    return app;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Shop Application Domain Model Tests', () {
    test('Serialization toMap and fromMap preserves all fields', () {
      final now = DateTime.now();
      final app = ShopApplication(
        id: 'app_test_123',
        ownerId: 'owner_user_456',
        applicantName: 'Vikram Seth',
        applicantEmail: 'vikram@salon.com',
        applicantPhone: '+91 98765 43210',
        shopName: 'Elite Hair Studio',
        category: 'Salon',
        businessAddress: '100 Feet Road, Indiranagar, Bangalore',
        openingHours: '09:00 AM - 09:00 PM, All Days',
        services: const [
          ShopApplicationService(
            name: 'Haircut',
            category: 'Salon',
            pricePaise: 45000,
            durationMinutes: 30,
            description: 'Premium cut & styling',
          ),
        ],
        verificationDetails: const {
          'doc_type': 'GSTIN',
          'doc_number': '29ABCDE1234F1Z5',
        },
        status: ShopApplicationStatus.submitted,
        createdAt: now,
        updatedAt: now,
      );

      final map = app.toMap();
      final parsed = ShopApplication.fromMap(map);

      expect(parsed.id, 'app_test_123');
      expect(parsed.ownerId, 'owner_user_456');
      expect(parsed.applicantName, 'Vikram Seth');
      expect(parsed.shopName, 'Elite Hair Studio');
      expect(parsed.category, 'Salon');
      expect(parsed.services.length, 1);
      expect(parsed.services.first.name, 'Haircut');
      expect(parsed.services.first.pricePaise, 45000);
      expect(parsed.services.first.priceRupees, 450.0);
      expect(parsed.verificationDetails['doc_number'], '29ABCDE1234F1Z5');
      expect(parsed.isPending, isTrue);
      expect(parsed.isApproved, isFalse);
      expect(parsed.isRejected, isFalse);
    });

    test('Status transitions and helper predicates report accurately', () {
      final now = DateTime.now();
      final baseApp = ShopApplication(
        id: 'app_1',
        ownerId: 'owner_1',
        applicantName: 'Owner',
        applicantEmail: 'owner@test.com',
        applicantPhone: '9876543210',
        shopName: 'Test Shop',
        category: 'Barber',
        businessAddress: 'Street 1, Area',
        openingHours: '10 AM - 8 PM',
        createdAt: now,
        updatedAt: now,
      );

      final underReview = baseApp.copyWith(status: ShopApplicationStatus.underReview);
      expect(underReview.isPending, isTrue);

      final rejected = baseApp.copyWith(
        status: ShopApplicationStatus.rejected,
        rejectionReason: 'Invalid registration certificate.',
      );
      expect(rejected.isPending, isFalse);
      expect(rejected.isRejected, isTrue);
      expect(rejected.rejectionReason, 'Invalid registration certificate.');

      final approved = baseApp.copyWith(
        status: ShopApplicationStatus.approved,
        approvedShopId: 'shop_live_99',
      );
      expect(approved.isApproved, isTrue);
      expect(approved.approvedShopId, 'shop_live_99');
    });
  });

  group('Shop Application Repository & Notifier Tests', () {
    test('Submit, get, and resubmit application lifecycle', () async {
      final repo = ShopApplicationRepository(isInitialized: false);

      final submitted = await repo.submitApplication(
        applicantName: 'Ananya Sharma',
        applicantPhone: '+91 99887 76655',
        applicantEmail: 'ananya@spa.com',
        shopName: 'Lotus Ayurvedic Spa',
        category: 'Spa',
        businessAddress: 'Koramangala 5th Block, Bangalore',
        openingHours: '08:00 AM - 08:00 PM, Daily',
      );

      expect(submitted.shopName, 'Lotus Ayurvedic Spa');
      expect(submitted.status, ShopApplicationStatus.submitted);

      final fetched = await repo.getMyApplication();
      expect(fetched, isNotNull);
      expect(fetched?.shopName, 'Lotus Ayurvedic Spa');

      // Resubmit flow
      final resubmitted = await repo.resubmitApplication(
        applicationId: submitted.id,
        shopName: 'Lotus Wellness & Spa',
        category: 'Spa',
        businessAddress: 'Koramangala 5th Block, Bangalore',
        openingHours: '08:00 AM - 08:00 PM, Daily',
      );

      expect(resubmitted.shopName, 'Lotus Wellness & Spa');
      expect(resubmitted.status, ShopApplicationStatus.submitted);
    });

    test('Account switching clears application state in notifier', () async {
      final container = ProviderContainer(
        overrides: [
          isSupabaseInitializedProvider.overrideWithValue(false),
          supabaseClientProvider.overrideWithValue(null),
        ],
      );
      addTearDown(container.dispose);

      final repo = container.read(shopApplicationRepositoryProvider);
      repo.setMockApplication(
        ShopApplication(
          id: 'app_user_1',
          ownerId: 'user_1',
          applicantName: 'Applicant 1',
          applicantEmail: 'app1@test.com',
          applicantPhone: '9876543210',
          shopName: 'Shop One',
          category: 'Salon',
          businessAddress: 'Address 1',
          openingHours: '10 AM - 8 PM',
          createdAt: DateTime.now(),
          updatedAt: DateTime.now(),
        ),
      );

      // Load for User 1
      await container.read(shopApplicationProvider.notifier).loadApplication();
      expect(container.read(shopApplicationProvider).application?.shopName, 'Shop One');

      // Switch to unauthenticated / logout
      await container.read(authControllerProvider.notifier).logout();
      expect(container.read(shopApplicationProvider).application, isNull);
    });
  });

  Finder findTextFieldWithLabel(String label) {
    return find.descendant(
      of: find.widgetWithText(GlamTextField, label),
      matching: find.byType(TextField),
    );
  }

  group('Shop Partner Register Screen Widget Tests', () {
    testWidgets('New unauthenticated visitor starts with clean account creation form, not demo identity', (tester) async {
      tester.view.physicalSize = const Size(1280, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            isSupabaseInitializedProvider.overrideWithValue(false),
            supabaseClientProvider.overrideWithValue(null),
            authControllerProvider.overrideWith(MockUnauthenticatedAuthNotifier.new),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const ShopPartnerRegisterScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Register Your Shop'), findsOneWidget);
      expect(find.text('Owner Account'), findsOneWidget);
      // Clean form fields are present
      expect(find.text('Owner Full Name'), findsOneWidget);
      expect(find.text('Owner Phone Number'), findsOneWidget);
      expect(find.text('Partner Email Address'), findsOneWidget);
      expect(find.text('Account Password'), findsOneWidget);
      expect(find.text('Confirm Password'), findsOneWidget);
      // Demo identity is NOT displayed
      expect(find.text('Authenticated as Jerry'), findsNothing);
      expect(find.text('Jerry'), findsNothing);
    });

    testWidgets('Default mock session displays demo banner and requires credentials or explicit choice', (tester) async {
      tester.view.physicalSize = const Size(1280, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            isSupabaseInitializedProvider.overrideWithValue(false),
            supabaseClientProvider.overrideWithValue(null),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const ShopPartnerRegisterScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Register Your Shop'), findsOneWidget);
      expect(find.text('Owner Account'), findsOneWidget);
      // Clean account form is displayed by default, NOT silent bypass
      expect(find.text('Owner Full Name'), findsOneWidget);
      expect(find.text('Owner Phone Number'), findsOneWidget);
      expect(find.text('Offline Demo Session (Jerry Active)'), findsOneWidget);
      expect(find.text('Use Jerry (Demo)'), findsOneWidget);
      expect(find.text('Sign Out Demo'), findsOneWidget);

      // Attempting to advance without filling form displays validation error
      await tester.ensureVisible(find.text('Continue to Shop Details'));
      await tester.tap(find.text('Continue to Shop Details'));
      await tester.pumpAndSettle();
      expect(find.text('Please enter your full name (at least 2 characters).'), findsOneWidget);

      // Tapping "Use Jerry (Demo)" explicitly allows demo test workflow
      await tester.ensureVisible(find.text('Use Jerry (Demo)'));
      await tester.tap(find.text('Use Jerry (Demo)'));
      await tester.pumpAndSettle();
      expect(find.text('Registering as Jerry'), findsOneWidget);
      expect(find.text('Sign Out & Register Different Account'), findsOneWidget);

      // Can now advance to Step 1
      await tester.ensureVisible(find.text('Continue to Shop Details'));
      await tester.tap(find.text('Continue to Shop Details'));
      await tester.pumpAndSettle();
      expect(find.text('Shop Details & Category'), findsOneWidget);
    });

    testWidgets('Active customer session is handled explicitly and allows sign out', (tester) async {
      tester.view.physicalSize = const Size(1280, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final container = ProviderContainer(
        overrides: [
          isSupabaseInitializedProvider.overrideWithValue(false),
          supabaseClientProvider.overrideWithValue(null),
          authControllerProvider.overrideWith(MockActiveCustomerAuthNotifier.new),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const ShopPartnerRegisterScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Explicit explanation of active customer session
      expect(find.text('Active Session: Priya Sharma'), findsOneWidget);
      expect(find.text('Continue as Priya Sharma'), findsOneWidget);
      expect(find.text('Sign Out & Register New'), findsOneWidget);

      // Tapping sign out resets auth and shows clean form
      await tester.ensureVisible(find.text('Sign Out & Register New'));
      await tester.tap(find.text('Sign Out & Register New'));
      await tester.pumpAndSettle();

      // State is now unauthenticated
      expect(container.read(authControllerProvider).isAuthenticated, isFalse);
      expect(find.text('Owner Full Name'), findsOneWidget);
      expect(find.text('Partner Email Address'), findsOneWidget);
    });

    testWidgets('New application starts with zero services, shows empty state, and allows adding services', (tester) async {
      tester.view.physicalSize = const Size(1280, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            isSupabaseInitializedProvider.overrideWithValue(false),
            supabaseClientProvider.overrideWithValue(null),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const ShopPartnerRegisterScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Choose to test as Jerry to advance quickly through Step 0
      await tester.ensureVisible(find.text('Use Jerry (Demo)'));
      await tester.tap(find.text('Use Jerry (Demo)'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Continue to Shop Details'));
      await tester.tap(find.text('Continue to Shop Details'));
      await tester.pumpAndSettle();

      // Fill Step 1 details
      await tester.enterText(findTextFieldWithLabel('Shop / Business Name'), 'Radiance Spa & Wellness');
      await tester.enterText(findTextFieldWithLabel('Full Business Address'), '12 Indiranagar 100ft Road, Bangalore');
      // Tap Spa category chip
      await tester.ensureVisible(find.text('Spa'));
      await tester.tap(find.text('Spa'));
      await tester.pumpAndSettle();

      // Advance to Step 2: Services & Pricing
      await tester.ensureVisible(find.text('Next: Services'));
      await tester.tap(find.text('Next: Services'));
      await tester.pumpAndSettle();

      // ZERO services default - empty state shown!
      expect(find.text('Services & Pricing'), findsOneWidget);
      expect(find.text('No Services Added Yet'), findsOneWidget);
      expect(find.text('+ Add Your First Service'), findsOneWidget);
      expect(find.text('Load suggested services for Spa'), findsOneWidget);
      // Buggy default service is ABSENT!
      expect(find.text('Haircut & Styling'), findsNothing);

      // Attempting to advance without services triggers validation
      await tester.ensureVisible(find.text('Next: Verification'));
      await tester.tap(find.text('Next: Verification'));
      await tester.pumpAndSettle();
      expect(find.text('Please add at least one service offered by your shop.'), findsOneWidget);

      // Tap "+ Add Your First Service" and add a service
      await tester.ensureVisible(find.text('+ Add Your First Service'));
      await tester.tap(find.text('+ Add Your First Service'));
      await tester.pumpAndSettle();

      expect(find.text('Add Service'), findsOneWidget);
      await tester.enterText(findTextFieldWithLabel('Service Name'), 'Deep Tissue Massage');
      await tester.enterText(findTextFieldWithLabel('Price (₹)'), '1500');
      await tester.enterText(findTextFieldWithLabel('Duration (Minutes)'), '60');
      await tester.tap(find.text('Add'));
      await tester.pumpAndSettle();

      // Service is now listed
      expect(find.text('Deep Tissue Massage'), findsOneWidget);
      expect(find.text('Spa • 60 mins'), findsOneWidget);
      expect(find.text('₹1500'), findsOneWidget);
      expect(find.byIcon(Icons.delete_outline), findsOneWidget);
      expect(find.byIcon(Icons.edit_outlined), findsOneWidget);

      // Now can successfully advance to Step 3
      await tester.ensureVisible(find.text('Next: Verification'));
      await tester.tap(find.text('Next: Verification'));
      await tester.pumpAndSettle();
      expect(find.text('Business Verification & Review'), findsOneWidget);
    });

    testWidgets('Category suggestions populate matching services without prefilling unrelated Spa defaults', (tester) async {
      tester.view.physicalSize = const Size(1280, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            isSupabaseInitializedProvider.overrideWithValue(false),
            supabaseClientProvider.overrideWithValue(null),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const ShopPartnerRegisterScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Use Jerry (Demo)'));
      await tester.tap(find.text('Use Jerry (Demo)'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Continue to Shop Details'));
      await tester.tap(find.text('Continue to Shop Details'));
      await tester.pumpAndSettle();

      await tester.enterText(findTextFieldWithLabel('Shop / Business Name'), 'Royal Cut Barber');
      await tester.enterText(findTextFieldWithLabel('Full Business Address'), '44 MG Road, Bangalore');
      await tester.ensureVisible(find.text('Barber'));
      await tester.tap(find.text('Barber'));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Next: Services'));
      await tester.tap(find.text('Next: Services'));
      await tester.pumpAndSettle();

      expect(find.text('Load suggested services for Barber'), findsOneWidget);
      // Load suggestions explicitly
      await tester.ensureVisible(find.text('Load suggested services for Barber'));
      await tester.tap(find.text('Load suggested services for Barber'));
      await tester.pumpAndSettle();

      // Barber suggestions loaded, NOT Spa or Haircut & Styling
      expect(find.text("Men's Classic Haircut"), findsOneWidget);
      expect(find.text('Beard Trim & Styling'), findsOneWidget);
      expect(find.text('Hot Towel Shave'), findsOneWidget);
      expect(find.text('Haircut & Styling'), findsNothing);
    });

    testWidgets('Changing category retains already added services and does not mutate them', (tester) async {
      tester.view.physicalSize = const Size(1280, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            isSupabaseInitializedProvider.overrideWithValue(false),
            supabaseClientProvider.overrideWithValue(null),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const ShopPartnerRegisterScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Use Jerry (Demo)'));
      await tester.tap(find.text('Use Jerry (Demo)'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Continue to Shop Details'));
      await tester.tap(find.text('Continue to Shop Details'));
      await tester.pumpAndSettle();

      await tester.enterText(findTextFieldWithLabel('Shop / Business Name'), 'Radiance Parlour');
      await tester.enterText(findTextFieldWithLabel('Full Business Address'), '88 MG Road, Bangalore');
      await tester.ensureVisible(find.text('Beauty Parlour'));
      await tester.tap(find.text('Beauty Parlour'));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Next: Services'));
      await tester.tap(find.text('Next: Services'));
      await tester.pumpAndSettle();

      // Add a custom service
      await tester.ensureVisible(find.text('+ Add Your First Service'));
      await tester.tap(find.text('+ Add Your First Service'));
      await tester.pumpAndSettle();

      await tester.enterText(findTextFieldWithLabel('Service Name'), 'Herbal Facial Cleanse');
      await tester.enterText(findTextFieldWithLabel('Price (₹)'), '750');
      await tester.enterText(findTextFieldWithLabel('Duration (Minutes)'), '40');
      await tester.tap(find.text('Add'));
      await tester.pumpAndSettle();

      expect(find.text('Herbal Facial Cleanse'), findsOneWidget);
      expect(find.text('₹750'), findsOneWidget);

      // Go back to Step 1
      await tester.ensureVisible(find.text('Back'));
      await tester.tap(find.text('Back'));
      await tester.pumpAndSettle();

      // Change category to Spa
      await tester.ensureVisible(find.text('Spa'));
      await tester.tap(find.text('Spa'));
      await tester.pumpAndSettle();

      // Go forward to Step 2
      await tester.ensureVisible(find.text('Next: Services'));
      await tester.tap(find.text('Next: Services'));
      await tester.pumpAndSettle();

      // Verify original service remains intact!
      expect(find.text('Herbal Facial Cleanse'), findsOneWidget);
      expect(find.text('₹750'), findsOneWidget);
    });

    testWidgets('Retry after submission failure uses authenticated session and prevents duplicate account creation', (tester) async {
      tester.view.physicalSize = const Size(1280, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final spyAuthNotifier = SpyAuthNotifier();
      final flakyRepo = FlakyShopApplicationRepository(shouldFailFirst: true);

      final router = GoRouter(
        initialLocation: AppRoutes.partnerRegister,
        routes: [
          GoRoute(
            path: AppRoutes.partnerRegister,
            builder: (context, state) => const ShopPartnerRegisterScreen(),
          ),
          GoRoute(
            path: AppRoutes.partnerApplicationStatus,
            builder: (context, state) => const Scaffold(body: Text('Status Screen Reached')),
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            isSupabaseInitializedProvider.overrideWithValue(false),
            supabaseClientProvider.overrideWithValue(null),
            authControllerProvider.overrideWith(() => spyAuthNotifier),
            shopApplicationRepositoryProvider.overrideWithValue(flakyRepo),
          ],
          child: MaterialApp.router(
            theme: AppTheme.lightTheme,
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Step 0: Fill Account Form
      await tester.enterText(findTextFieldWithLabel('Owner Full Name'), 'Rohan Joshi');
      await tester.enterText(findTextFieldWithLabel('Owner Phone Number'), '9876543210');
      await tester.enterText(findTextFieldWithLabel('Partner Email Address'), 'rohan@joshisalon.in');
      await tester.enterText(findTextFieldWithLabel('Account Password'), 'password123');
      await tester.enterText(findTextFieldWithLabel('Confirm Password'), 'password123');

      await tester.ensureVisible(find.text('Continue to Shop Details'));
      await tester.tap(find.text('Continue to Shop Details'));
      await tester.pumpAndSettle();

      // Step 1: Fill Shop Details
      await tester.enterText(findTextFieldWithLabel('Shop / Business Name'), 'Joshi Hair Lounge');
      await tester.enterText(findTextFieldWithLabel('Full Business Address'), '12 Brigade Road, Bangalore');
      await tester.ensureVisible(find.text('Next: Services'));
      await tester.tap(find.text('Next: Services'));
      await tester.pumpAndSettle();

      // Step 2: Add Service
      await tester.ensureVisible(find.text('+ Add Your First Service'));
      await tester.tap(find.text('+ Add Your First Service'));
      await tester.pumpAndSettle();
      await tester.enterText(findTextFieldWithLabel('Service Name'), 'Signature Cut');
      await tester.enterText(findTextFieldWithLabel('Price (₹)'), '400');
      await tester.enterText(findTextFieldWithLabel('Duration (Minutes)'), '30');
      await tester.tap(find.text('Add'));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Next: Verification'));
      await tester.tap(find.text('Next: Verification'));
      await tester.pumpAndSettle();

      // Step 3: Verification
      await tester.enterText(findTextFieldWithLabel('GSTIN Registration Number'), '29ABCDE1234F1Z5');
      await tester.ensureVisible(find.byType(CheckboxListTile));
      await tester.tap(find.byType(CheckboxListTile));
      await tester.pumpAndSettle();

      // Attempt 1: Submit Application -> Repository fails on attempt 1
      await tester.ensureVisible(find.text('Submit Application'));
      await tester.tap(find.text('Submit Application'));
      await tester.pumpAndSettle();

      expect(spyAuthNotifier.signUpCalls, equals(1));
      expect(flakyRepo.submitCalls, equals(1));
      expect(find.text('Transient network timeout. Please retry.'), findsOneWidget);

      // Attempt 2: User taps "Submit Application" again
      await tester.ensureVisible(find.text('Submit Application'));
      await tester.tap(find.text('Submit Application'));
      await tester.pumpAndSettle();

      // Verifies signUpWithEmail was NOT invoked a second time!
      expect(spyAuthNotifier.signUpCalls, equals(1));
      expect(flakyRepo.submitCalls, equals(2));
      expect(find.text('Status Screen Reached'), findsOneWidget);
    });

    testWidgets('Unconfirmed email session blocks submission and displays actionable verification message', (tester) async {
      tester.view.physicalSize = const Size(1280, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final unconfirmedAuthNotifier = EmailUnconfirmedAuthNotifier();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            isSupabaseInitializedProvider.overrideWithValue(false),
            supabaseClientProvider.overrideWithValue(null),
            authControllerProvider.overrideWith(() => unconfirmedAuthNotifier),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const ShopPartnerRegisterScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Step 0: Fill Account Form
      await tester.enterText(findTextFieldWithLabel('Owner Full Name'), 'Karan Verma');
      await tester.enterText(findTextFieldWithLabel('Owner Phone Number'), '9876543210');
      await tester.enterText(findTextFieldWithLabel('Partner Email Address'), 'karan@vermasalon.in');
      await tester.enterText(findTextFieldWithLabel('Account Password'), 'password123');
      await tester.enterText(findTextFieldWithLabel('Confirm Password'), 'password123');

      await tester.ensureVisible(find.text('Continue to Shop Details'));
      await tester.tap(find.text('Continue to Shop Details'));
      await tester.pumpAndSettle();

      // Step 1: Shop Details
      await tester.enterText(findTextFieldWithLabel('Shop / Business Name'), 'Verma Cuts');
      await tester.enterText(findTextFieldWithLabel('Full Business Address'), '55 Commercial St, Bangalore');
      await tester.ensureVisible(find.text('Next: Services'));
      await tester.tap(find.text('Next: Services'));
      await tester.pumpAndSettle();

      // Step 2: Add Service
      await tester.ensureVisible(find.text('+ Add Your First Service'));
      await tester.tap(find.text('+ Add Your First Service'));
      await tester.pumpAndSettle();
      await tester.enterText(findTextFieldWithLabel('Service Name'), 'Haircut');
      await tester.enterText(findTextFieldWithLabel('Price (₹)'), '300');
      await tester.enterText(findTextFieldWithLabel('Duration (Minutes)'), '30');
      await tester.tap(find.text('Add'));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Next: Verification'));
      await tester.tap(find.text('Next: Verification'));
      await tester.pumpAndSettle();

      // Step 3: Verification
      await tester.enterText(findTextFieldWithLabel('GSTIN Registration Number'), '29ABCDE1234F1Z5');
      await tester.ensureVisible(find.byType(CheckboxListTile));
      await tester.tap(find.byType(CheckboxListTile));
      await tester.pumpAndSettle();

      // Tap Submit Application
      await tester.ensureVisible(find.text('Submit Application'));
      await tester.tap(find.text('Submit Application'));
      await tester.pumpAndSettle();

      expect(find.text('Registration received! Please check your email (karan@vermasalon.in) to confirm your account before logging in.'), findsOneWidget);
    });
  });

  group('Shop Application Status Screen Widget Tests', () {
    testWidgets('Renders pending application details and operations review timeline', (tester) async {
      final now = DateTime.now();
      final mockApp = ShopApplication(
        id: 'APP_TEST_PENDING_01',
        ownerId: 'mock-owner-1',
        applicantName: 'Sunita Rao',
        applicantEmail: 'sunita@glowandgo.com',
        applicantPhone: '+91 98765 00042',
        shopName: 'Glow & Go Salon',
        category: 'Salon',
        businessAddress: '14 Park Street, Metro Pillar 42, Bangalore',
        openingHours: '09:00 AM - 08:30 PM, Mon-Sat',
        services: const [
          ShopApplicationService(
            name: 'Hair Spa',
            category: 'Salon',
            pricePaise: 70000,
            durationMinutes: 45,
          ),
        ],
        verificationDetails: const {
          'doc_type': 'GSTIN',
          'doc_number': '29ABCDE1234F1Z5',
        },
        status: ShopApplicationStatus.submitted,
        createdAt: now,
        updatedAt: now,
      );

      final repo = ShopApplicationRepository(isInitialized: false);
      repo.setMockApplication(mockApp);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            isSupabaseInitializedProvider.overrideWithValue(false),
            supabaseClientProvider.overrideWithValue(null),
            shopApplicationRepositoryProvider.overrideWithValue(repo),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const ShopApplicationStatusScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Application Status'), findsOneWidget);
      expect(find.text('Glow & Go Salon'), findsOneWidget);
      expect(find.text('Ref: APP_TEST_PENDING_01'), findsOneWidget);
      expect(find.text('Submitted'), findsNWidgets(2)); // chip and timeline
      expect(find.text('Under Review by GlamQ Operations'), findsOneWidget);
      expect(find.text('Submitted Shop Details'), findsOneWidget);
      expect(find.text('14 Park Street, Metro Pillar 42, Bangalore'), findsOneWidget);
      expect(find.text('GSTIN: 29ABCDE1234F1Z5'), findsOneWidget);
    });

    testWidgets('Renders rejected status with server rejection reason and resubmit action', (tester) async {
      final now = DateTime.now();
      final mockApp = ShopApplication(
        id: 'APP_TEST_REJECTED_02',
        ownerId: 'mock-owner-2',
        applicantName: 'Vikram Singhania',
        applicantEmail: 'vikram@cuts.com',
        applicantPhone: '+91 98765 99887',
        shopName: 'Razor & Blade Barbers',
        category: 'Barber',
        businessAddress: '12 Commercial Street, Bangalore',
        openingHours: '10:00 AM - 08:00 PM, Tue-Sun',
        status: ShopApplicationStatus.rejected,
        rejectionReason: 'Trade license document expired. Please provide a valid certificate.',
        createdAt: now,
        updatedAt: now,
      );

      final repo = ShopApplicationRepository(isInitialized: false);
      repo.setMockApplication(mockApp);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            isSupabaseInitializedProvider.overrideWithValue(false),
            supabaseClientProvider.overrideWithValue(null),
            shopApplicationRepositoryProvider.overrideWithValue(repo),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const ShopApplicationStatusScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Application Needs Revision'), findsOneWidget);
      expect(find.text('Trade license document expired. Please provide a valid certificate.'), findsOneWidget);
      expect(find.text('Update & Resubmit Application'), findsOneWidget);

      // Tap resubmit button
      await tester.tap(find.text('Update & Resubmit Application'));
      await tester.pumpAndSettle();

      // Displays update dialog
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(find.text('Resubmit'), findsOneWidget);
    });

    testWidgets('Renders approved status with activation banner and dashboard CTA', (tester) async {
      final now = DateTime.now();
      final mockApp = ShopApplication(
        id: 'APP_TEST_APPROVED_03',
        ownerId: 'mock-owner-3',
        applicantName: 'Sneha Roy',
        applicantEmail: 'sneha@parlour.com',
        applicantPhone: '+91 98765 11223',
        shopName: 'Radiance Beauty Parlour',
        category: 'Beauty Parlour',
        businessAddress: 'Shop 8, City Center Mall, 2nd Floor, Bangalore',
        openingHours: '10:00 AM - 07:00 PM, Daily',
        status: ShopApplicationStatus.approved,
        approvedShopId: 'shop_radiance_99',
        createdAt: now,
        updatedAt: now,
      );

      final repo = ShopApplicationRepository(isInitialized: false);
      repo.setMockApplication(mockApp);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            isSupabaseInitializedProvider.overrideWithValue(false),
            supabaseClientProvider.overrideWithValue(null),
            shopApplicationRepositoryProvider.overrideWithValue(repo),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const ShopApplicationStatusScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Storefront Approved & Activated!'), findsOneWidget);
      expect(find.text('Enter Shop Owner Dashboard'), findsOneWidget);
    });
  });

  group('Shop Owner Route Protection Tests', () {
    testWidgets('Unauthenticated user is redirected away from shop owner portal', (tester) async {
      final container = ProviderContainer(
        overrides: [
          isSupabaseInitializedProvider.overrideWithValue(false),
          supabaseClientProvider.overrideWithValue(null),
          authControllerProvider.overrideWith(MockUnauthenticatedAuthNotifier.new),
        ],
      );
      addTearDown(container.dispose);

      final router = container.read(routerProvider);
      router.go(AppRoutes.shopOwnerDashboard);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(router.state.uri.path, AppRoutes.auth);
      expect(router.state.uri.queryParameters['role'], 'shop_owner');
    });

    testWidgets('Customer role cannot access shop owner portal and is redirected to customer home', (tester) async {
      final container = ProviderContainer(
        overrides: [
          isSupabaseInitializedProvider.overrideWithValue(false),
          supabaseClientProvider.overrideWithValue(null),
          authControllerProvider.overrideWith(MockActiveCustomerAuthNotifier.new),
        ],
      );
      addTearDown(container.dispose);

      final router = container.read(routerProvider);
      router.go(AppRoutes.shopOwnerDashboard);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(router.state.uri.path, AppRoutes.customerHome);
    });
  });
}
