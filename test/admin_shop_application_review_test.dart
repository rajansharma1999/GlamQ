import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glamq/app/router.dart';
import 'package:glamq/app/theme/app_theme.dart';
import 'package:glamq/core/services/supabase_service.dart';
import 'package:glamq/features/admin/presentation/screens/admin_shops_screen.dart';
import 'package:glamq/features/auth/presentation/controllers/auth_controller.dart';
import 'package:glamq/features/shop_owner/data/repositories/shop_application_repository.dart';
import 'package:glamq/features/shop_owner/domain/models/shop_application.dart';
import 'package:glamq/shared/models/user_role.dart';
import 'package:glamq/shared/widgets/glam_status_chip.dart';

class MockAdminAuthNotifier extends AuthController {
  @override
  AuthState build() {
    return const AuthState(
      role: UserRole.admin,
      userName: 'Platform Ops Admin',
      shopName: 'GlamQ Operations',
      isAuthenticated: true,
      userId: 'admin-uuid-999',
      isLoading: false,
    );
  }
}

class MockCustomerAuthNotifier extends AuthController {
  @override
  AuthState build() {
    return const AuthState(
      role: UserRole.customer,
      userName: 'Ordinary Customer',
      shopName: '',
      isAuthenticated: true,
      userId: 'customer-uuid-111',
      isLoading: false,
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final testApp1 = ShopApplication(
    id: 'app_test_01',
    ownerId: 'owner_user_01',
    applicantName: 'Kunal Kapoor',
    applicantEmail: 'kunal@barber.com',
    applicantPhone: '+91 98765 11111',
    shopName: 'Kunal Barber Lounge',
    category: 'Barber',
    businessAddress: '10 Brigade Road, Bangalore',
    openingHours: '09:00 AM - 08:00 PM, Tue-Sun',
    services: const [
      ShopApplicationService(
        name: 'Classic Haircut',
        category: 'Barber',
        pricePaise: 25000,
        durationMinutes: 25,
        description: 'Standard clipper haircut',
      ),
      ShopApplicationService(
        name: 'Beard Trim',
        category: 'Barber',
        pricePaise: 15000,
        durationMinutes: 15,
      ),
    ],
    verificationDetails: const {
      'doc_type': 'GSTIN',
      'doc_number': '29ABCDE1234F1Z5',
    },
    status: ShopApplicationStatus.submitted,
    createdAt: DateTime.now().subtract(const Duration(hours: 2)),
    updatedAt: DateTime.now().subtract(const Duration(hours: 2)),
  );

  final testApp2 = ShopApplication(
    id: 'app_test_02',
    ownerId: 'owner_user_02',
    applicantName: 'Sunita Mehra',
    applicantEmail: 'sunita@spa.com',
    applicantPhone: '+91 98765 22222',
    shopName: 'Bliss Ayurvedic Spa',
    category: 'Spa',
    businessAddress: '55 Indiranagar 100ft Road, Bangalore',
    openingHours: '10:00 AM - 08:00 PM, Daily',
    services: const [
      ShopApplicationService(
        name: 'Aromatherapy Massage',
        category: 'Spa',
        pricePaise: 180000,
        durationMinutes: 60,
      ),
    ],
    verificationDetails: const {
      'doc_type': 'Trade License',
      'doc_number': 'TL-BLR-998877',
    },
    status: ShopApplicationStatus.rejected,
    rejectionReason: 'Trade license document expired. Please re-upload.',
    createdAt: DateTime.now().subtract(const Duration(days: 2)),
    updatedAt: DateTime.now().subtract(const Duration(days: 2)),
  );

  group('Admin Shop Approvals UI Widget Tests', () {
    testWidgets('Renders onboarding review queue with applications and filter chips', (tester) async {
      tester.view.physicalSize = const Size(1280, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final repo = ShopApplicationRepository(isInitialized: false);
      repo.setMockAdminApplications([testApp1, testApp2]);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            isSupabaseInitializedProvider.overrideWithValue(false),
            supabaseClientProvider.overrideWithValue(null),
            shopApplicationRepositoryProvider.overrideWithValue(repo),
            authControllerProvider.overrideWith(MockAdminAuthNotifier.new),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const AdminShopsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Shop Approvals'), findsOneWidget);
      expect(find.text('Onboarding Review Queue'), findsOneWidget);

      // Filters exist
      expect(find.text('Pending'), findsOneWidget);
      expect(find.text('Approved'), findsOneWidget);
      expect(find.text('Rejected'), findsOneWidget);
      expect(find.text('All'), findsOneWidget);

      // Pending application card renders
      expect(find.text('Kunal Barber Lounge'), findsOneWidget);
      expect(find.text('Applicant: Kunal Kapoor • Barber'), findsOneWidget);
      expect(find.text('GSTIN: 29ABCDE1234F1Z5'), findsOneWidget);
      expect(find.text('2 services proposed'), findsOneWidget);
      expect(find.text('Pending Review'), findsOneWidget);
      expect(find.text('Approve'), findsOneWidget);
      expect(find.text('Reject'), findsOneWidget);
      expect(find.text('Review Details'), findsOneWidget);
    });

    testWidgets('Opens application details dialog and inspects proposed services', (tester) async {
      tester.view.physicalSize = const Size(1280, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final repo = ShopApplicationRepository(isInitialized: false);
      repo.setMockAdminApplications([testApp1]);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            isSupabaseInitializedProvider.overrideWithValue(false),
            supabaseClientProvider.overrideWithValue(null),
            shopApplicationRepositoryProvider.overrideWithValue(repo),
            authControllerProvider.overrideWith(MockAdminAuthNotifier.new),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const AdminShopsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Review Details'));
      await tester.pumpAndSettle();

      // Dialog opens
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(find.text('Applicant Information'), findsOneWidget);
      expect(find.text('Storefront Details'), findsOneWidget);
      expect(find.text('Verification Credentials'), findsOneWidget);
      expect(find.text('Proposed Services (2)'), findsOneWidget);
      expect(find.text('Classic Haircut'), findsOneWidget);
      expect(find.text('₹250'), findsOneWidget);
      expect(find.text('Beard Trim'), findsOneWidget);
      expect(find.text('₹150'), findsOneWidget);

      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
    });

    testWidgets('Approving an application opens confirmation dialog and updates status', (tester) async {
      tester.view.physicalSize = const Size(1280, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final repo = ShopApplicationRepository(isInitialized: false);
      repo.setMockAdminApplications([testApp1]);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            isSupabaseInitializedProvider.overrideWithValue(false),
            supabaseClientProvider.overrideWithValue(null),
            shopApplicationRepositoryProvider.overrideWithValue(repo),
            authControllerProvider.overrideWith(MockAdminAuthNotifier.new),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const AdminShopsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Approve'));
      await tester.pumpAndSettle();

      // Confirmation dialog opens
      expect(find.text('Approve Application'), findsOneWidget);
      expect(find.text('Confirm Approval'), findsOneWidget);

      await tester.tap(find.text('Confirm Approval'));
      await tester.pumpAndSettle();

      // Successfully approved
      expect(find.descendant(of: find.byType(GlamStatusChip), matching: find.text('Approved')), findsOneWidget);
      expect(find.text('Shop "Kunal Barber Lounge" approved and activated!'), findsOneWidget);
    });

    testWidgets('Rejecting an application requires mandatory reason and updates status', (tester) async {
      tester.view.physicalSize = const Size(1280, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final repo = ShopApplicationRepository(isInitialized: false);
      repo.setMockAdminApplications([testApp1]);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            isSupabaseInitializedProvider.overrideWithValue(false),
            supabaseClientProvider.overrideWithValue(null),
            shopApplicationRepositoryProvider.overrideWithValue(repo),
            authControllerProvider.overrideWith(MockAdminAuthNotifier.new),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const AdminShopsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Reject'));
      await tester.pumpAndSettle();

      expect(find.text('Reject Application'), findsNWidgets(2)); // title and button

      // Attempt to submit empty reason -> validation error
      await tester.tap(find.widgetWithText(FilledButton, 'Reject Application'));
      await tester.pumpAndSettle();
      expect(find.text('Rejection reason is required.'), findsOneWidget);

      // Enter valid rejection reason
      await tester.enterText(find.byType(TextField), 'GSTIN certificate is blurry and cannot be verified.');
      await tester.tap(find.widgetWithText(FilledButton, 'Reject Application'));
      await tester.pumpAndSettle();

      // Successfully rejected
      expect(find.descendant(of: find.byType(GlamStatusChip), matching: find.text('Rejected')), findsOneWidget);
      expect(find.text('Reason: GSTIN certificate is blurry and cannot be verified.'), findsOneWidget);
    });
  });

  group('Admin Portal Route Protection Tests', () {
    testWidgets('Unauthenticated user is redirected to /admin/login from /admin/shops', (tester) async {
      final container = ProviderContainer(
        overrides: [
          isSupabaseInitializedProvider.overrideWithValue(false),
          supabaseClientProvider.overrideWithValue(null),
        ],
      );
      addTearDown(container.dispose);

      // Force unauthenticated
      await container.read(authControllerProvider.notifier).logout();

      final router = container.read(routerProvider);
      router.go('/admin/shops');

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(router.state.uri.path, AppRoutes.adminLogin);
    });

    testWidgets('Customer role cannot access /admin/* and is redirected to /customer/home', (tester) async {
      final container = ProviderContainer(
        overrides: [
          isSupabaseInitializedProvider.overrideWithValue(false),
          supabaseClientProvider.overrideWithValue(null),
          authControllerProvider.overrideWith(MockCustomerAuthNotifier.new),
        ],
      );
      addTearDown(container.dispose);

      final router = container.read(routerProvider);
      router.go('/admin/shops');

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

    testWidgets('Pending applicant (customer role) cannot access /shop-owner/dashboard and is redirected to /customer/home', (tester) async {
      final container = ProviderContainer(
        overrides: [
          isSupabaseInitializedProvider.overrideWithValue(false),
          supabaseClientProvider.overrideWithValue(null),
          authControllerProvider.overrideWith(MockCustomerAuthNotifier.new),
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
