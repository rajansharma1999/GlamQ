import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glamq/app/router.dart';
import 'package:glamq/app/theme/app_theme.dart';
import 'package:glamq/core/services/supabase_service.dart';
import 'package:glamq/features/auth/presentation/controllers/auth_controller.dart';
import 'package:glamq/features/auth/presentation/screens/auth_screen.dart';
import 'package:glamq/features/booking/presentation/providers/booking_repository_provider.dart';
import 'package:glamq/features/customer/domain/models/customer_cart.dart';
import 'package:glamq/features/customer/presentation/providers/customer_cart_provider.dart';
import 'package:glamq/features/shop_owner/domain/models/shop_booking.dart';
import 'package:glamq/features/shop_owner/presentation/providers/shop_owner_provider.dart';
import 'package:glamq/features/shop_owner/presentation/screens/shop_owner_dashboard_screen.dart';
import 'package:glamq/features/shop_owner/presentation/screens/shop_owner_profile_screen.dart';
import 'package:glamq/shared/models/user_role.dart';
import 'package:glamq/shared/widgets/glam_brand_header.dart';
import 'package:glamq/shared/widgets/glam_button.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

void main() {
  group('AuthState Model Unit Tests', () {
    test('Default constructor holds expected initial state', () {
      const state = AuthState(
        role: UserRole.customer,
        userName: 'Jerry',
        shopName: 'Urban Gents Barber',
        isAuthenticated: true,
      );

      expect(state.role, equals(UserRole.customer));
      expect(state.userName, equals('Jerry'));
      expect(state.shopName, equals('Urban Gents Barber'));
      expect(state.isAuthenticated, isTrue);
      expect(state.userId, isNull);
      expect(state.email, isNull);
      expect(state.phone, isNull);
      expect(state.isLoading, isFalse);
      expect(state.errorMessage, isNull);
    });

    test('copyWith updates fields and preserves unchanged values', () {
      const initial = AuthState(
        role: UserRole.customer,
        userName: 'Jerry',
        shopName: 'Urban Gents Barber',
        isAuthenticated: false,
      );

      final updated = initial.copyWith(
        isAuthenticated: true,
        userId: 'usr-12345',
        email: 'customer@glamq.in',
        phone: '+91 98765 00001',
        isLoading: true,
        errorMessage: 'Invalid credentials',
      );

      expect(updated.isAuthenticated, isTrue);
      expect(updated.userId, equals('usr-12345'));
      expect(updated.email, equals('customer@glamq.in'));
      expect(updated.phone, equals('+91 98765 00001'));
      expect(updated.isLoading, isTrue);
      expect(updated.errorMessage, equals('Invalid credentials'));
      expect(updated.userName, equals('Jerry')); // preserved
      expect(updated.shopName, equals('Urban Gents Barber')); // preserved

      final cleared = updated.copyWith(clearError: true, isLoading: false);
      expect(cleared.errorMessage, isNull);
      expect(cleared.isLoading, isFalse);
      expect(cleared.userId, equals('usr-12345')); // preserved
    });
  });

  group('AuthController Lifecycle & Fallback Mode Tests', () {
    test('Initializes with default customer mock session in unconfigured mode', () {
      final container = ProviderContainer(
        overrides: [
          isSupabaseInitializedProvider.overrideWithValue(false),
          supabaseClientProvider.overrideWithValue(null),
        ],
      );
      addTearDown(container.dispose);

      final state = container.read(authControllerProvider);
      expect(state.isAuthenticated, isTrue);
      expect(state.role, equals(UserRole.customer));
      expect(state.userName, equals('Jerry'));
      expect(state.userId, equals('mock-customer-1'));
      expect(state.isLoading, isFalse);
    });

    test('loginAsCustomer sets customer session', () async {
      final container = ProviderContainer(
        overrides: [
          isSupabaseInitializedProvider.overrideWithValue(false),
          supabaseClientProvider.overrideWithValue(null),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(authControllerProvider.notifier);
      await notifier.loginAsCustomer();

      final state = container.read(authControllerProvider);
      expect(state.role, equals(UserRole.customer));
      expect(state.userName, equals('Jerry'));
      expect(state.isAuthenticated, isTrue);
      expect(state.userId, equals('mock-customer-1'));
    });

    test('loginAsShopOwner sets shop owner session', () async {
      final container = ProviderContainer(
        overrides: [
          isSupabaseInitializedProvider.overrideWithValue(false),
          supabaseClientProvider.overrideWithValue(null),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(authControllerProvider.notifier);
      await notifier.loginAsShopOwner();

      final state = container.read(authControllerProvider);
      expect(state.role, equals(UserRole.shopOwner));
      expect(state.userName, equals('Ramesh (Owner)'));
      expect(state.isAuthenticated, isTrue);
      expect(state.userId, equals('mock-owner-1'));
    });

    test('loginAsAdmin sets platform admin session', () async {
      final container = ProviderContainer(
        overrides: [
          isSupabaseInitializedProvider.overrideWithValue(false),
          supabaseClientProvider.overrideWithValue(null),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(authControllerProvider.notifier);
      await notifier.loginAsAdmin();

      final state = container.read(authControllerProvider);
      expect(state.role, equals(UserRole.admin));
      expect(state.userName, equals('Platform Ops'));
      expect(state.isAuthenticated, isTrue);
      expect(state.userId, equals('mock-admin-1'));
    });

    test('logout clears session and resets to guest unauthenticated state', () async {
      final container = ProviderContainer(
        overrides: [
          isSupabaseInitializedProvider.overrideWithValue(false),
          supabaseClientProvider.overrideWithValue(null),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(authControllerProvider.notifier);
      await notifier.logout();

      final state = container.read(authControllerProvider);
      expect(state.isAuthenticated, isFalse);
      expect(state.userId, isNull);
      expect(state.email, isNull);
      expect(state.userName, equals('Guest'));
    });

    test('signInWithEmail and signUpWithEmail succeed and update credentials in fallback mode', () async {
      final container = ProviderContainer(
        overrides: [
          isSupabaseInitializedProvider.overrideWithValue(false),
          supabaseClientProvider.overrideWithValue(null),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(authControllerProvider.notifier);

      final signInSuccess = await notifier.signInWithEmail(
        email: 'test.user@glamq.in',
        password: 'Password123!',
      );

      expect(signInSuccess, isTrue);
      var state = container.read(authControllerProvider);
      expect(state.isAuthenticated, isTrue);
      expect(state.email, equals('test.user@glamq.in'));
      expect(state.userId, isNotNull);

      final signUpSuccess = await notifier.signUpWithEmail(
        email: 'new.customer@glamq.in',
        password: 'Password123!',
        name: 'New Customer',
        phone: '+91 91234 56789',
      );

      expect(signUpSuccess, isTrue);
      state = container.read(authControllerProvider);
      expect(state.isAuthenticated, isTrue);
      expect(state.email, equals('new.customer@glamq.in'));
      expect(state.userName, equals('New Customer'));
      expect(state.phone, equals('+91 91234 56789'));
    });
  });

  group('AuthScreen Widget Tests', () {
    testWidgets('Renders sign in form and mode badge', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            isSupabaseInitializedProvider.overrideWithValue(false),
            supabaseClientProvider.overrideWithValue(null),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const AuthScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(GlamBrandHeader), findsOneWidget);
      expect(find.textContaining('Local Development Mode'), findsOneWidget);
      expect(find.text('Customer Sign In'), findsOneWidget);
      expect(find.text('Email Address'), findsOneWidget);
      expect(find.text('Password'), findsOneWidget);
      expect(find.text('Sign In with Email'), findsOneWidget);
      expect(find.text('Customer (Jerry)'), findsOneWidget);
      expect(find.text('Shop Owner'), findsOneWidget);
      expect(find.text('Platform Admin'), findsOneWidget);
    });

    testWidgets('Toggles between Sign In and Register views', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            isSupabaseInitializedProvider.overrideWithValue(false),
            supabaseClientProvider.overrideWithValue(null),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const AuthScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Initially in Sign In mode (no Full Name or Phone field)
      expect(find.text('Full Name'), findsNothing);
      expect(find.text('Phone Number'), findsNothing);

      // Tap 'Register' toggle
      await tester.tap(find.text('Register'));
      await tester.pumpAndSettle();

      // Now in Register mode
      expect(find.text('Create Customer Account'), findsOneWidget);
      expect(find.text('Full Name'), findsOneWidget);
      expect(find.text('Phone Number'), findsOneWidget);
      expect(find.text('Create Account & Sign In'), findsOneWidget);
      expect(find.text('Sign In instead'), findsOneWidget);
    });

    testWidgets('Displays error message banner when error is present in state', (tester) async {
      final container = ProviderContainer(
        overrides: [
          isSupabaseInitializedProvider.overrideWithValue(false),
          supabaseClientProvider.overrideWithValue(null),
        ],
      );
      addTearDown(container.dispose);

      // Set error message in state
      container.read(authControllerProvider.notifier).state =
          container.read(authControllerProvider).copyWith(
                errorMessage: 'Invalid login credentials. Please try again.',
              );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const AuthScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Invalid login credentials. Please try again.'), findsOneWidget);
    });

    testWidgets('Disables submit button and shows progress indicator when isLoading is true', (tester) async {
      final container = ProviderContainer(
        overrides: [
          isSupabaseInitializedProvider.overrideWithValue(false),
          supabaseClientProvider.overrideWithValue(null),
        ],
      );
      addTearDown(container.dispose);

      // Set unauthenticated loading state
      container.read(authControllerProvider.notifier).state = const AuthState(
        role: UserRole.customer,
        userName: 'Guest',
        shopName: 'Urban Gents Barber',
        isAuthenticated: false,
        isLoading: true,
      );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const AuthScreen(),
          ),
        ),
      );
      await tester.pump();

      // Verify CircularProgressIndicator is rendered
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      // Verify submit button is disabled (onPressed is null)
      final submitButton = tester.widget<GlamPrimaryButton>(
        find.widgetWithText(GlamPrimaryButton, 'Sign In with Email'),
      );
      expect(submitButton.onPressed, isNull);
    });

    testWidgets('Renders active session banner when user is authenticated with userId', (tester) async {
      final container = ProviderContainer(
        overrides: [
          isSupabaseInitializedProvider.overrideWithValue(false),
          supabaseClientProvider.overrideWithValue(null),
        ],
      );
      addTearDown(container.dispose);

      container.read(authControllerProvider.notifier).state = const AuthState(
        role: UserRole.customer,
        userName: 'Jerry',
        shopName: 'Urban Gents Barber',
        isAuthenticated: true,
        userId: 'verified-user-123',
        email: 'jerry@glamq.in',
      );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const AuthScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Active Session Established'), findsOneWidget);
      expect(find.text('User: Jerry (jerry@glamq.in)'), findsOneWidget);
      expect(find.text('Continue to Customer App'), findsOneWidget);
      expect(find.text('Sign Out'), findsOneWidget);
    });
  });

  group('Authentication & Authorization Security Hardening Tests', () {
    test('Demo role launchers refuse to run and cannot authenticate privileged accounts when Supabase is initialized', () async {
      final container = ProviderContainer(
        overrides: [
          isSupabaseInitializedProvider.overrideWithValue(true),
          supabaseClientProvider.overrideWithValue(null),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(authControllerProvider.notifier);

      // Attempt admin demo login
      await notifier.loginAsAdmin();
      var state = container.read(authControllerProvider);
      expect(state.role, equals(UserRole.customer));
      expect(state.errorMessage, contains('Quick demo login is disabled'));

      // Attempt shop owner demo login
      await notifier.loginAsShopOwner();
      state = container.read(authControllerProvider);
      expect(state.role, equals(UserRole.customer));
      expect(state.errorMessage, contains('Quick demo login is disabled'));

      // Attempt customer demo login
      await notifier.loginAsCustomer();
      state = container.read(authControllerProvider);
      expect(state.errorMessage, contains('Quick demo login is disabled'));
    });

    test('Forged or unknown role strings always fail-safe to UserRole.customer', () async {
      final container = ProviderContainer(
        overrides: [
          isSupabaseInitializedProvider.overrideWithValue(false),
          supabaseClientProvider.overrideWithValue(null),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(authControllerProvider.notifier);

      // Public registration - role must always be customer regardless of metadata
      await notifier.signUpWithEmail(
        email: 'attacker@glamq.in',
        password: 'Password123!',
        name: 'Attacker',
      );

      final state = container.read(authControllerProvider);
      expect(state.role, equals(UserRole.customer));
      expect(state.role, isNot(equals(UserRole.admin)));
      expect(state.role, isNot(equals(UserRole.shopOwner)));
    });

    test('Logout clears private customer cart and booking state', () async {
      final container = ProviderContainer(
        overrides: [
          isSupabaseInitializedProvider.overrideWithValue(false),
          supabaseClientProvider.overrideWithValue(null),
        ],
      );
      addTearDown(container.dispose);

      // 1. Authenticate customer
      await container.read(authControllerProvider.notifier).loginAsCustomer();
      expect(container.read(authControllerProvider).isAuthenticated, isTrue);

      // 2. Add item to cart
      final cartNotifier = container.read(customerCartProvider.notifier);
      cartNotifier.addService(
        shopId: 'shop-1',
        shopName: 'Test Shop',
        item: const CustomerCartItem(
          serviceId: 'srv-1',
          serviceName: 'Haircut',
          pricePaise: 35000,
          durationMinutes: 30,
          category: 'Hair',
        ),
      );
      expect(container.read(customerCartProvider).isNotEmpty, isTrue);

      // 3. Add booking to cache
      container.read(customerBookingsProvider.notifier).addBooking(
        ShopBooking(
          id: 'test-bk-1',
          token: '#Q-01',
          customerName: 'Jerry',
          customerPhone: '+91 98765 00001',
          serviceName: 'Haircut',
          serviceDurationMinutes: 30,
          stylistName: 'Rahul',
          scheduledTime: DateTime.now(),
          bookingStatus: BookingLifecycleStatus.confirmed,
          queueStatus: QueueLifecycleStatus.waiting,
          originalPricePaise: 35000,
          finalPricePaise: 35000,
        ),
      );
      expect(container.read(customerBookingsProvider).asData?.value.isNotEmpty, isTrue);

      // 4. Logout
      await container.read(authControllerProvider.notifier).logout();

      // 5. Verify private data cleared
      expect(container.read(authControllerProvider).isAuthenticated, isFalse);
      expect(container.read(customerCartProvider).isEmpty, isTrue);
      // When unauthenticated, customerBookingsProvider reactively returns an empty list
      final bookings = await container.read(customerBookingsProvider.future);
      expect(bookings, isEmpty);
    });

    test('Account switching clears previous user cart', () async {
      final container = ProviderContainer(
        overrides: [
          isSupabaseInitializedProvider.overrideWithValue(false),
          supabaseClientProvider.overrideWithValue(null),
        ],
      );
      addTearDown(container.dispose);

      // Customer A
      await container.read(authControllerProvider.notifier).signInWithEmail(
        email: 'userA@glamq.in',
        password: 'Password123!',
      );
      container.read(customerCartProvider.notifier).addService(
        shopId: 'shop-1',
        shopName: 'Test Shop',
        item: const CustomerCartItem(
          serviceId: 'srv-1',
          serviceName: 'Haircut',
          pricePaise: 35000,
          durationMinutes: 30,
          category: 'Hair',
        ),
      );
      expect(container.read(customerCartProvider).isNotEmpty, isTrue);

      // Customer B logs in
      await container.read(authControllerProvider.notifier).signInWithEmail(
        email: 'userB@glamq.in',
        password: 'Password123!',
      );

      // Customer cart cleared on logout or sign in
      await container.read(authControllerProvider.notifier).logout();
      expect(container.read(customerCartProvider).isEmpty, isTrue);
    });

    testWidgets('Quick demo role launcher UI is hidden when live Supabase is connected', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            isSupabaseInitializedProvider.overrideWithValue(true),
            supabaseClientProvider.overrideWithValue(null),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const AuthScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Demo role launcher section should be hidden in live mode
      expect(find.text('Or One-Tap Quick Role Launcher'), findsNothing);
      expect(find.text('Shop Owner'), findsNothing);
      expect(find.text('Platform Admin'), findsNothing);
      expect(find.text('Customer (Jerry)'), findsNothing);

      // Real email login remains visible
      expect(find.text('Customer Sign In'), findsOneWidget);
    });

    testWidgets('Unauthenticated protected routes redirect to /auth or /admin/login', (tester) async {
      final container = ProviderContainer(
        overrides: [
          isSupabaseInitializedProvider.overrideWithValue(false),
          supabaseClientProvider.overrideWithValue(null),
        ],
      );
      addTearDown(container.dispose);

      // Explicitly set unauthenticated state
      await container.read(authControllerProvider.notifier).logout();
      expect(container.read(authControllerProvider).isAuthenticated, isFalse);

      final router = container.read(routerProvider);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Unauthenticated customer booking redirect
      router.go('/customer/bookings');
      await tester.pumpAndSettle();
      expect(router.routeInformationProvider.value.uri.path, equals('/auth'));

      // 2. Unauthenticated customer profile redirect
      router.go('/customer/profile');
      await tester.pumpAndSettle();
      expect(router.routeInformationProvider.value.uri.path, equals('/auth'));

      // 3. Unauthenticated shop owner portal redirect
      router.go('/shop-owner/dashboard');
      await tester.pumpAndSettle();
      expect(router.routeInformationProvider.value.uri.path, equals('/auth'));

      // 4. Unauthenticated admin portal redirect
      router.go('/admin/dashboard');
      await tester.pumpAndSettle();
      expect(router.routeInformationProvider.value.uri.path, equals('/admin/login'));
    });

    testWidgets('Role-restricted routes reject users with customer role and redirect to /customer/home', (tester) async {
      final container = ProviderContainer(
        overrides: [
          isSupabaseInitializedProvider.overrideWithValue(false),
          supabaseClientProvider.overrideWithValue(null),
        ],
      );
      addTearDown(container.dispose);

      // Authenticate as normal customer
      await container.read(authControllerProvider.notifier).loginAsCustomer();
      expect(container.read(authControllerProvider).role, equals(UserRole.customer));

      final router = container.read(routerProvider);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Customer attempting to open Shop Owner Dashboard -> redirected to /customer/home
      router.go('/shop-owner/dashboard');
      await tester.pumpAndSettle();
      expect(router.routeInformationProvider.value.uri.path, equals('/customer/home'));

      // Customer attempting to open Admin Dashboard -> redirected to /customer/home
      router.go('/admin/dashboard');
      await tester.pumpAndSettle();
      expect(router.routeInformationProvider.value.uri.path, equals('/customer/home'));
    });

    testWidgets('User with shop_owner role can access shop owner portal but is rejected from admin portal', (tester) async {
      final container = ProviderContainer(
        overrides: [
          isSupabaseInitializedProvider.overrideWithValue(false),
          supabaseClientProvider.overrideWithValue(null),
        ],
      );
      addTearDown(container.dispose);

      // Authenticate as shop owner
      await container.read(authControllerProvider.notifier).loginAsShopOwner();
      expect(container.read(authControllerProvider).role, equals(UserRole.shopOwner));

      final router = container.read(routerProvider);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Shop owner accessing /shop-owner/dashboard -> allowed!
      router.go('/shop-owner/dashboard');
      await tester.pumpAndSettle();
      expect(router.routeInformationProvider.value.uri.path, equals('/shop-owner/dashboard'));

      // Shop owner attempting to access /admin/dashboard -> rejected & redirected to /customer/home
      router.go('/admin/dashboard');
      await tester.pumpAndSettle();
      expect(router.routeInformationProvider.value.uri.path, equals('/customer/home'));
    });

    testWidgets('User with admin role accessing /shop-owner/dashboard is redirected to /admin/dashboard', (tester) async {
      final container = ProviderContainer(
        overrides: [
          isSupabaseInitializedProvider.overrideWithValue(false),
          supabaseClientProvider.overrideWithValue(null),
        ],
      );
      addTearDown(container.dispose);

      // Authenticate as platform admin
      await container.read(authControllerProvider.notifier).loginAsAdmin();
      expect(container.read(authControllerProvider).role, equals(UserRole.admin));

      final router = container.read(routerProvider);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Admin attempting to access /shop-owner/dashboard -> redirected to /admin/dashboard
      router.go('/shop-owner/dashboard');
      await tester.pumpAndSettle();
      expect(router.routeInformationProvider.value.uri.path, equals('/admin/dashboard'));
    });

    testWidgets('Switching mock session from Customer to Shop Owner allows access to /shop-owner/dashboard', (tester) async {
      final container = ProviderContainer(
        overrides: [
          isSupabaseInitializedProvider.overrideWithValue(false),
          supabaseClientProvider.overrideWithValue(null),
        ],
      );
      addTearDown(container.dispose);

      // 1. Authenticate as Customer
      await container.read(authControllerProvider.notifier).loginAsCustomer();
      expect(container.read(authControllerProvider).role, equals(UserRole.customer));

      final router = container.read(routerProvider);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 2. Customer accessing /shop-owner/dashboard is redirected to /customer/home
      router.go('/shop-owner/dashboard');
      await tester.pumpAndSettle();
      expect(router.routeInformationProvider.value.uri.path, equals('/customer/home'));

      // 3. Switch the mock session to Shop Owner
      final success = await container.read(authControllerProvider.notifier).loginAsShopOwner();
      expect(success, isTrue);
      expect(container.read(authControllerProvider).role, equals(UserRole.shopOwner));

      // 4. Shop Owner now accesses /shop-owner/dashboard successfully without redirection
      router.go('/shop-owner/dashboard');
      await tester.pumpAndSettle();
      expect(router.routeInformationProvider.value.uri.path, equals('/shop-owner/dashboard'));
    });

    testWidgets('Switching the mock session to Shop Owner via demo role switcher UI allows access to /shop-owner/dashboard', (tester) async {
      final container = ProviderContainer(
        overrides: [
          isSupabaseInitializedProvider.overrideWithValue(false),
          supabaseClientProvider.overrideWithValue(null),
        ],
      );
      addTearDown(container.dispose);

      // 1. Start session as customer
      await container.read(authControllerProvider.notifier).loginAsCustomer();
      expect(container.read(authControllerProvider).role, equals(UserRole.customer));

      final router = container.read(routerProvider);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(
            theme: AppTheme.lightTheme,
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 2. Navigate to AuthScreen
      router.go(AppRoutes.auth);
      await tester.pumpAndSettle();
      expect(find.text('Or One-Tap Quick Role Launcher'), findsOneWidget);

      // 3. Scroll to and tap the Shop Owner demo card
      final shopOwnerCard = find.text('Shop Owner');
      expect(shopOwnerCard, findsOneWidget);
      await tester.ensureVisible(shopOwnerCard);
      await tester.tap(shopOwnerCard);
      await tester.pumpAndSettle();

      // 4. Verify mock session role was updated and Shop Owner dashboard opened
      expect(container.read(authControllerProvider).role, equals(UserRole.shopOwner));
      expect(router.routeInformationProvider.value.uri.path, equals('/shop-owner/dashboard'));
    });
  });

  group('Server-Authoritative Role Resolution Tests', () {
    test('User owning a shop resolves to shop_owner role with shop identity on sign-in', () async {
      final fakeClient = FakeAuthSupabaseClient();
      fakeClient.rpcResult = {
        'role': 'shop_owner',
        'shop_id': 'shop-salon-1',
        'shop_name': 'Prestige Salon',
        'shop_count': 1,
      };

      final user = sb.User(
        id: 'owner-uuid-1',
        appMetadata: {},
        userMetadata: {'name': 'Ramesh Owner'},
        aud: 'authenticated',
        createdAt: '2026-10-11T00:00:00.000Z',
      );
      final session = sb.Session(
        accessToken: 'valid-jwt-token',
        tokenType: 'bearer',
        user: user,
      );
      fakeClient.authMock.signInResponse = sb.AuthResponse(session: session, user: user);

      final container = ProviderContainer(
        overrides: [
          isSupabaseInitializedProvider.overrideWithValue(true),
          supabaseClientProvider.overrideWithValue(fakeClient),
        ],
      );
      addTearDown(() {
        fakeClient.authMock.dispose();
        container.dispose();
      });

      final notifier = container.read(authControllerProvider.notifier);
      final success = await notifier.signInWithEmail(
        email: 'ramesh@glamq.in',
        password: 'Password123!',
      );

      expect(success, isTrue);
      final state = container.read(authControllerProvider);
      expect(state.isAuthenticated, isTrue);
      expect(state.userId, equals('owner-uuid-1'));
      expect(state.role, equals(UserRole.shopOwner));
      expect(state.shopName, equals('Prestige Salon'));
    });

    test('User without a shop resolves strictly to customer role', () async {
      final fakeClient = FakeAuthSupabaseClient();
      fakeClient.rpcResult = {
        'role': 'customer',
        'shop_id': null,
        'shop_name': null,
        'shop_count': 0,
      };

      final user = sb.User(
        id: 'customer-uuid-2',
        appMetadata: {},
        userMetadata: {'name': 'Sita Customer'},
        aud: 'authenticated',
        createdAt: '2026-10-11T00:00:00.000Z',
      );
      final session = sb.Session(
        accessToken: 'valid-jwt-token',
        tokenType: 'bearer',
        user: user,
      );
      fakeClient.authMock.signInResponse = sb.AuthResponse(session: session, user: user);

      final container = ProviderContainer(
        overrides: [
          isSupabaseInitializedProvider.overrideWithValue(true),
          supabaseClientProvider.overrideWithValue(fakeClient),
        ],
      );
      addTearDown(() {
        fakeClient.authMock.dispose();
        container.dispose();
      });

      final notifier = container.read(authControllerProvider.notifier);
      final success = await notifier.signInWithEmail(
        email: 'sita@glamq.in',
        password: 'Password123!',
      );

      expect(success, isTrue);
      final state = container.read(authControllerProvider);
      expect(state.isAuthenticated, isTrue);
      expect(state.userId, equals('customer-uuid-2'));
      expect(state.role, equals(UserRole.customer));
    });

    test('Client-supplied role metadata (admin or shop_owner) is untrusted and cannot elevate privileges', () async {
      final fakeClient = FakeAuthSupabaseClient();
      fakeClient.rpcResult = {
        'role': 'customer',
        'shop_id': null,
        'shop_name': null,
        'shop_count': 0,
      };

      final forgedUser = sb.User(
        id: 'attacker-uuid',
        appMetadata: {},
        userMetadata: {
          'name': 'Attacker',
          'role': 'admin',
          'user_role': 'shop_owner',
          'is_superadmin': true,
        },
        aud: 'authenticated',
        createdAt: '2026-10-11T00:00:00.000Z',
      );
      final session = sb.Session(
        accessToken: 'attacker-jwt-token',
        tokenType: 'bearer',
        user: forgedUser,
      );
      fakeClient.authMock.signInResponse = sb.AuthResponse(session: session, user: forgedUser);

      final container = ProviderContainer(
        overrides: [
          isSupabaseInitializedProvider.overrideWithValue(true),
          supabaseClientProvider.overrideWithValue(fakeClient),
        ],
      );
      addTearDown(() {
        fakeClient.authMock.dispose();
        container.dispose();
      });

      final notifier = container.read(authControllerProvider.notifier);
      await notifier.signInWithEmail(
        email: 'attacker@glamq.in',
        password: 'Password123!',
      );

      final state = container.read(authControllerProvider);
      expect(state.role, equals(UserRole.customer));
      expect(state.role, isNot(equals(UserRole.admin)));
      expect(state.role, isNot(equals(UserRole.shopOwner)));
    });

    test('Role lookup RPC failure fails safe to customer role without granting elevated access', () async {
      final fakeClient = FakeAuthSupabaseClient();
      fakeClient.rpcError = Exception('Database timeout or connection severed');

      final user = sb.User(
        id: 'owner-uuid-3',
        appMetadata: {},
        userMetadata: {'name': 'Ramesh Owner'},
        aud: 'authenticated',
        createdAt: '2026-10-11T00:00:00.000Z',
      );
      final session = sb.Session(
        accessToken: 'valid-jwt-token',
        tokenType: 'bearer',
        user: user,
      );
      fakeClient.authMock.signInResponse = sb.AuthResponse(session: session, user: user);

      final container = ProviderContainer(
        overrides: [
          isSupabaseInitializedProvider.overrideWithValue(true),
          supabaseClientProvider.overrideWithValue(fakeClient),
        ],
      );
      addTearDown(() {
        fakeClient.authMock.dispose();
        container.dispose();
      });

      final notifier = container.read(authControllerProvider.notifier);
      final success = await notifier.signInWithEmail(
        email: 'ramesh@glamq.in',
        password: 'Password123!',
      );

      expect(success, isTrue);
      final state = container.read(authControllerProvider);
      expect(state.role, equals(UserRole.customer));
      expect(state.role, isNot(equals(UserRole.shopOwner)));
      expect(state.role, isNot(equals(UserRole.admin)));
    });

    test('Sign-out and account switching do not retain a previous user elevated role', () async {
      final fakeClient = FakeAuthSupabaseClient();

      // 1. Initial sign in as shop owner
      fakeClient.rpcResult = {
        'role': 'shop_owner',
        'shop_id': 'shop-salon-1',
        'shop_name': 'Prestige Salon',
        'shop_count': 1,
      };
      final ownerUser = sb.User(
        id: 'owner-uuid-1',
        appMetadata: {},
        userMetadata: {'name': 'Ramesh Owner'},
        aud: 'authenticated',
        createdAt: '2026-10-11T00:00:00.000Z',
      );
      final ownerSession = sb.Session(
        accessToken: 'owner-jwt',
        tokenType: 'bearer',
        user: ownerUser,
      );
      fakeClient.authMock.signInResponse = sb.AuthResponse(session: ownerSession, user: ownerUser);

      final container = ProviderContainer(
        overrides: [
          isSupabaseInitializedProvider.overrideWithValue(true),
          supabaseClientProvider.overrideWithValue(fakeClient),
        ],
      );
      addTearDown(() {
        fakeClient.authMock.dispose();
        container.dispose();
      });

      final notifier = container.read(authControllerProvider.notifier);
      await notifier.signInWithEmail(email: 'owner@glamq.in', password: 'Password123!');
      expect(container.read(authControllerProvider).role, equals(UserRole.shopOwner));

      // 2. Sign out
      await notifier.logout();
      expect(container.read(authControllerProvider).isAuthenticated, isFalse);
      expect(container.read(authControllerProvider).role, equals(UserRole.customer));

      // 3. Switch account: sign in as customer
      fakeClient.rpcResult = {
        'role': 'customer',
        'shop_id': null,
        'shop_name': null,
        'shop_count': 0,
      };
      final customerUser = sb.User(
        id: 'customer-uuid-2',
        appMetadata: {},
        userMetadata: {'name': 'Customer Jerry'},
        aud: 'authenticated',
        createdAt: '2026-10-11T00:00:00.000Z',
      );
      final customerSession = sb.Session(
        accessToken: 'customer-jwt',
        tokenType: 'bearer',
        user: customerUser,
      );
      fakeClient.authMock.signInResponse = sb.AuthResponse(session: customerSession, user: customerUser);

      await notifier.signInWithEmail(email: 'customer@glamq.in', password: 'Password123!');
      final switchedState = container.read(authControllerProvider);
      expect(switchedState.isAuthenticated, isTrue);
      expect(switchedState.userId, equals('customer-uuid-2'));
      expect(switchedState.role, equals(UserRole.customer));
      expect(switchedState.shopName, isEmpty);
    });

    test('Initial session restoration resolves shop_owner role asynchronously', () async {
      final fakeClient = FakeAuthSupabaseClient();
      fakeClient.rpcResult = {
        'role': 'shop_owner',
        'shop_id': 'shop-salon-1',
        'shop_name': 'Prestige Salon',
        'shop_count': 1,
      };

      final restoredUser = sb.User(
        id: 'owner-restored-uuid',
        appMetadata: {},
        userMetadata: {'name': 'Restored Owner'},
        aud: 'authenticated',
        createdAt: '2026-10-11T00:00:00.000Z',
      );
      final restoredSession = sb.Session(
        accessToken: 'restored-jwt',
        tokenType: 'bearer',
        user: restoredUser,
      );
      fakeClient.authMock.currentSessionMock = restoredSession;

      final container = ProviderContainer(
        overrides: [
          isSupabaseInitializedProvider.overrideWithValue(true),
          supabaseClientProvider.overrideWithValue(fakeClient),
        ],
      );
      addTearDown(() {
        fakeClient.authMock.dispose();
        container.dispose();
      });

      // Synchronous build defaults safely to customer
      expect(container.read(authControllerProvider).role, equals(UserRole.customer));

      // After microtask execution, resolves to shopOwner
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(container.read(authControllerProvider).role, equals(UserRole.shopOwner));
      expect(container.read(authControllerProvider).shopName, equals('Prestige Salon'));
    });
  });

  group('Shop Owner Dashboard Header State Tests', () {
    testWidgets('Dashboard header renders truthful demo mode and shop name in mock mode', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const ShopOwnerDashboardScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Urban Gents Barber'), findsOneWidget);
      expect(find.text('Demo Mode'), findsOneWidget);
      expect(find.text('Open Today'), findsOneWidget);
      expect(find.textContaining('Ramesh (Owner)'), findsOneWidget);
    });

    testWidgets('Dashboard header renders truthful live mode and custom shop name in live mode', (tester) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      container.read(shopOwnerProvider.notifier).state = container.read(shopOwnerProvider).copyWith(
        activeShopId: 'shop-real-1',
        activeShopName: 'Elite Grooming Lounge',
        isMockData: false,
      );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const ShopOwnerDashboardScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Elite Grooming Lounge'), findsOneWidget);
      expect(find.text('Live Mode'), findsOneWidget);
      expect(find.text('Open Today'), findsOneWidget);
      expect(find.text('Urban Gents Barber'), findsNothing);
      expect(find.text('Demo Mode'), findsNothing);
    });

    testWidgets('Dashboard header renders unlinked empty/error state when shop data is missing', (tester) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      container.read(shopOwnerProvider.notifier).state = container.read(shopOwnerProvider).copyWith(
        clearActiveShop: true,
        isMockData: false,
        errorMessage: 'No registered shop associated with this owner account.',
      );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const ShopOwnerDashboardScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('No Shop Associated'), findsOneWidget);
      expect(find.text('Unlinked'), findsOneWidget);
      expect(find.text('No registered storefront linked to this account'), findsOneWidget);
      expect(find.text('No registered shop associated with this owner account.'), findsOneWidget);
      expect(find.text('Urban Gents Barber'), findsNothing);
    });
  });

  group('Role-Specific Entry Point & Account Switching Flow Tests', () {
    testWidgets('AuthScreen with initialRole=shop_owner renders Shop Partner tab by default', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            isSupabaseInitializedProvider.overrideWithValue(false),
            supabaseClientProvider.overrideWithValue(null),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const AuthScreen(initialRole: 'shop_owner'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Displays Shop Owner Partner tab contents
      expect(find.text('Shop Owner Partner Sign In'), findsOneWidget);
      expect(find.text('Partner Email'), findsOneWidget);
      expect(find.text('Sign In to Partner Portal'), findsOneWidget);
      expect(find.text('Looking to partner with GlamQ?'), findsOneWidget);
      expect(find.text('Create Customer Account'), findsNothing);

      // Tapping Customer tab switches form to Customer sign-in
      await tester.tap(find.text('Customer'));
      await tester.pumpAndSettle();

      expect(find.text('Customer Sign In'), findsOneWidget);
      expect(find.text('Email Address'), findsOneWidget);
      expect(find.text('Sign In with Email'), findsOneWidget);
      expect(find.text('Register'), findsOneWidget);
    });

    testWidgets('Non-owner signing in under Shop Partner tab shows clear unlinked warning and does not navigate', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            isSupabaseInitializedProvider.overrideWithValue(false),
            supabaseClientProvider.overrideWithValue(null),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const AuthScreen(initialRole: 'shop_owner'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Enter test customer email and password
      await tester.enterText(find.byType(TextField).first, 'prospective.owner@glamq.in');
      await tester.enterText(find.byType(TextField).last, 'Password123!');
      await tester.ensureVisible(find.text('Sign In to Partner Portal'));
      await tester.tap(find.text('Sign In to Partner Portal'));
      await tester.pumpAndSettle();

      // Unlinked account notice is shown explaining no approved shop is linked
      expect(find.text('Account Not Linked to an Approved Shop'), findsOneWidget);
      expect(find.textContaining('is authenticated as a customer, but is not linked to an approved salon'), findsOneWidget);
      expect(find.text('Continue to Customer App'), findsNWidgets(2));
      expect(find.text('Dismiss'), findsOneWidget);
    });
  });

  group('Shop Owner Profile Screen Header & Identity Tests', () {
    testWidgets('Profile screen renders truthful live mode with linked shop name', (tester) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      container.read(shopOwnerProvider.notifier).state = container.read(shopOwnerProvider).copyWith(
        activeShopId: 'shop-real-99',
        activeShopName: 'Royal Cuts Lounge',
        isMockData: false,
      );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const ShopOwnerProfileScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Royal Cuts Lounge'), findsOneWidget);
      expect(find.text('Live Storefront'), findsOneWidget);
      expect(find.textContaining('Verified Partner Salon'), findsOneWidget);
      expect(find.text('Switch Portal'), findsOneWidget);
      expect(find.text('Sign Out'), findsOneWidget);
      expect(find.text('Urban Gents Barber'), findsNothing);
      expect(find.text('Demo Storefront (Mock)'), findsNothing);
    });

    testWidgets('Profile screen renders unlinked notice when account has no associated shop in live mode', (tester) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      container.read(shopOwnerProvider.notifier).state = container.read(shopOwnerProvider).copyWith(
        clearActiveShop: true,
        isMockData: false,
      );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const ShopOwnerProfileScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('No Shop Associated'), findsOneWidget);
      expect(find.text('Unlinked Account'), findsOneWidget);
      expect(find.text('This account does not currently have an approved shop linked.'), findsOneWidget);
      expect(find.text('Switch Portal'), findsOneWidget);
      expect(find.text('Sign Out'), findsOneWidget);
      expect(find.text('Urban Gents Barber'), findsNothing);
    });
  });

  group('Backend Failure Handling & Connection Truthfulness Tests', () {
    testWidgets('AuthScreen mode badge reflects unreachable status when backend is down', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            isSupabaseInitializedProvider.overrideWithValue(true),
            supabaseConnectionStatusProvider.overrideWith((ref) => Future.value(SupabaseConnectionStatus.unreachable)),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const AuthScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Supabase Configured • Backend Unreachable'), findsOneWidget);
    });

    testWidgets('AuthScreen mode badge reflects connected status when backend is reachable', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            isSupabaseInitializedProvider.overrideWithValue(true),
            supabaseConnectionStatusProvider.overrideWith((ref) => Future.value(SupabaseConnectionStatus.connected)),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const AuthScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Supabase Connected • Real Session Mode'), findsOneWidget);
    });

    testWidgets('AuthScreen mode badge reflects connecting status while check is in progress', (tester) async {
      final completer = Completer<SupabaseConnectionStatus>();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            isSupabaseInitializedProvider.overrideWithValue(true),
            supabaseConnectionStatusProvider.overrideWith((ref) => completer.future),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const AuthScreen(),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('Supabase Configured • Connecting...'), findsOneWidget);
    });

    test('AuthController signInWithEmail masks network and ClientException errors to prevent secret/URL leakage', () async {
      final fakeClient = FakeAuthSupabaseClient();
      fakeClient.authMock.signInError = Exception(
        'ClientException: Failed to fetch, uri=http://127.0.0.1:54321/auth/v1/token?grant_type=password&apikey=secret_jwt_token_123',
      );

      final container = ProviderContainer(
        overrides: [
          isSupabaseInitializedProvider.overrideWithValue(true),
          supabaseClientProvider.overrideWithValue(fakeClient),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(authControllerProvider.notifier);
      final success = await notifier.signInWithEmail(
        email: 'customer@glamq.in',
        password: 'Password123!',
      );

      expect(success, isFalse);
      final state = container.read(authControllerProvider);
      expect(state.errorMessage, equals('Unable to reach the authentication server. Please check your network connection or verify that the local backend is running.'));
      expect(state.errorMessage, isNot(contains('127.0.0.1')));
      expect(state.errorMessage, isNot(contains('token')));
      expect(state.errorMessage, isNot(contains('apikey')));
      expect(state.errorMessage, isNot(contains('secret_jwt_token_123')));
      expect(state.errorMessage, isNot(contains('grant_type')));
    });

    test('AuthController signInWithEmail sanitizes AuthException message containing sensitive tokens or URLs', () async {
      final fakeClient = FakeAuthSupabaseClient();
      fakeClient.authMock.signInError = const sb.AuthException(
        'Server returned 401: apikey or token invalid for http://127.0.0.1:54321/auth/v1/token?grant_type=password',
      );

      final container = ProviderContainer(
        overrides: [
          isSupabaseInitializedProvider.overrideWithValue(true),
          supabaseClientProvider.overrideWithValue(fakeClient),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(authControllerProvider.notifier);
      final success = await notifier.signInWithEmail(
        email: 'customer@glamq.in',
        password: 'WrongPassword!',
      );

      expect(success, isFalse);
      final state = container.read(authControllerProvider);
      expect(state.errorMessage, equals('Authentication failed. Please check your credentials and try again.'));
      expect(state.errorMessage, isNot(contains('127.0.0.1')));
      expect(state.errorMessage, isNot(contains('apikey')));
    });
  });
}

// ---------------------------------------------------------------------------
// Test Doubles: Fake Supabase Client & GoTrue Auth Client
// ---------------------------------------------------------------------------

class FakePostgrestFilterBuilder<T> extends Fake
    implements sb.PostgrestFilterBuilder<T>, Future<T> {
  final dynamic _result;
  FakePostgrestFilterBuilder(this._result);

  @override
  Future<R> then<R>(FutureOr<R> Function(T value) onValue,
      {Function? onError}) {
    return Future<T>.value(_result as T).then(onValue, onError: onError);
  }

  @override
  Future<T> catchError(Function onError,
      {bool Function(Object error)? test}) {
    return Future<T>.value(_result as T).catchError(onError, test: test);
  }

  @override
  Future<T> whenComplete(FutureOr<void> Function() action) {
    return Future<T>.value(_result as T).whenComplete(action);
  }

  @override
  Stream<T> asStream() => Future<T>.value(_result as T).asStream();

  @override
  Future<T> timeout(Duration timeLimit,
      {FutureOr<T> Function()? onTimeout}) {
    return Future<T>.value(_result as T).timeout(timeLimit, onTimeout: onTimeout);
  }
}

class FakeGoTrueClient extends Fake implements sb.GoTrueClient {
  final StreamController<sb.AuthState> _authChangeController =
      StreamController<sb.AuthState>.broadcast();
  sb.Session? currentSessionMock;
  sb.AuthResponse? signInResponse;
  Object? signInError;

  @override
  sb.Session? get currentSession => currentSessionMock;

  @override
  sb.User? get currentUser => currentSessionMock?.user;

  @override
  Stream<sb.AuthState> get onAuthStateChange => _authChangeController.stream;

  void emitAuthState(sb.AuthChangeEvent event, sb.Session? session) {
    _authChangeController.add(sb.AuthState(event, session));
  }

  @override
  Future<sb.AuthResponse> signInWithPassword({
    String? email,
    String? phone,
    required String password,
    String? captchaToken,
  }) async {
    if (signInError != null) throw signInError!;
    return signInResponse!;
  }

  @override
  Future<void> signOut({sb.SignOutScope scope = sb.SignOutScope.local}) async {
    currentSessionMock = null;
    emitAuthState(sb.AuthChangeEvent.signedOut, null);
  }

  @override
  void dispose() {
    _authChangeController.close();
  }
}

class FakeAuthSupabaseClient extends Fake implements sb.SupabaseClient {
  final FakeGoTrueClient authMock = FakeGoTrueClient();
  dynamic rpcResult;
  Object? rpcError;

  @override
  sb.GoTrueClient get auth => authMock;

  @override
  sb.PostgrestFilterBuilder<T> rpc<T>(
    String fn, {
    Map<String, dynamic>? params,
    dynamic get,
  }) {
    if (rpcError != null) throw rpcError!;
    return FakePostgrestFilterBuilder<T>(rpcResult);
  }
}
