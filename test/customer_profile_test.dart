import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glamq/core/errors/failure.dart';
import 'package:glamq/features/customer/domain/models/customer_catalog.dart';
import 'package:glamq/features/customer/domain/models/customer_notification_preferences.dart';
import 'package:glamq/features/customer/domain/repositories/customer_address_repository.dart';
import 'package:glamq/features/customer/domain/repositories/customer_notification_preferences_repository.dart';
import 'package:glamq/features/customer/domain/repositories/customer_saved_shops_repository.dart';
import 'package:glamq/shared/models/user_role.dart';
import 'package:glamq/app/theme/app_theme.dart';
import 'package:glamq/core/services/supabase_service.dart';
import 'package:glamq/features/auth/presentation/controllers/auth_controller.dart';
import 'package:glamq/features/customer/domain/models/customer_address.dart';
import 'package:glamq/features/customer/presentation/providers/customer_address_provider.dart';
import 'package:glamq/features/customer/presentation/providers/customer_notification_preferences_provider.dart';
import 'package:glamq/features/customer/presentation/providers/customer_saved_shops_provider.dart';
import 'package:glamq/features/customer/presentation/screens/customer_addresses_screen.dart';
import 'package:glamq/features/customer/presentation/screens/customer_edit_profile_screen.dart';
import 'package:glamq/features/customer/presentation/screens/customer_help_screen.dart';
import 'package:glamq/features/customer/presentation/screens/customer_notifications_screen.dart';
import 'package:glamq/features/customer/presentation/screens/customer_profile_screen.dart';
import 'package:glamq/features/customer/presentation/screens/customer_saved_shops_screen.dart';
import 'package:glamq/features/customer/presentation/screens/customer_security_screen.dart';
import 'package:glamq/shared/widgets/glam_button.dart';
import 'package:glamq/shared/widgets/glam_empty_state.dart';

class MockCustomerSavedShopsRepository implements CustomerSavedShopsRepository {
  final Map<String, List<ExploreShopItem>> storedShops = {};
  bool shouldFail = false;
  String? delayCustomerId;
  Completer<void>? delayCompleter;

  @override
  Future<List<ExploreShopItem>> getSavedShops(String customerId) async {
    if (delayCompleter != null && (delayCustomerId == null || delayCustomerId == customerId)) {
      await delayCompleter!.future;
    }
    if (shouldFail) throw const ServerFailure(message: 'Simulated backend failure fetching saved shops');
    return List.from(storedShops[customerId] ?? []);
  }

  @override
  Future<void> saveShop({required String customerId, required String shopId}) async {
    if (shouldFail) throw const ServerFailure(message: 'Simulated backend failure saving shop');
    final list = storedShops.putIfAbsent(customerId, () => []);
    if (!list.any((s) => s.id == shopId)) {
      list.add(
        ExploreShopItem(
          id: shopId,
          name: 'Shop $shopId',
          address: 'Location $shopId',
          rating: '4.8',
          group: 'Hair & Skin',
          categories: const ['Haircuts'],
          availability: 'Open',
          queueInfo: 'Walk-ins Welcome',
        ),
      );
    }
  }

  @override
  Future<void> removeShop({required String customerId, required String shopId}) async {
    if (shouldFail) throw const ServerFailure(message: 'Simulated backend failure removing shop');
    storedShops[customerId]?.removeWhere((s) => s.id == shopId || s.effectiveId == shopId);
  }
}

class MockCustomerAddressRepository implements CustomerAddressRepository {
  final Map<String, List<CustomerAddress>> storedAddresses = {};
  bool shouldFail = false;
  int _idSeq = 0;
  String? delayCustomerId;
  Completer<void>? delayCompleter;

  @override
  Future<List<CustomerAddress>> getAddresses(String customerId) async {
    if (delayCompleter != null && (delayCustomerId == null || delayCustomerId == customerId)) {
      await delayCompleter!.future;
    }
    if (shouldFail) throw const ServerFailure(message: 'Simulated backend failure fetching addresses');
    return List.from(storedAddresses[customerId] ?? []);
  }

  @override
  Future<CustomerAddress> saveAddress({required String customerId, required CustomerAddress address}) async {
    if (shouldFail) throw const ServerFailure(message: 'Simulated backend failure saving address');
    final list = storedAddresses.putIfAbsent(customerId, () => []);
    final saved = address.copyWith(
      id: address.id.startsWith('addr-temp-') ? 'addr-persisted-${_idSeq++}' : address.id,
    );
    if (saved.isDefault) {
      for (var i = 0; i < list.length; i++) {
        list[i] = list[i].copyWith(isDefault: false);
      }
    }
    final existingIdx = list.indexWhere((a) => a.id == saved.id);
    if (existingIdx >= 0) {
      list[existingIdx] = saved;
    } else {
      list.add(saved);
    }
    return saved;
  }

  @override
  Future<void> deleteAddress({required String customerId, required String addressId}) async {
    if (shouldFail) throw const ServerFailure(message: 'Simulated backend failure deleting address');
    storedAddresses[customerId]?.removeWhere((a) => a.id == addressId);
  }

  @override
  Future<void> setDefaultAddress({required String customerId, required String addressId}) async {
    if (shouldFail) throw const ServerFailure(message: 'Simulated backend failure setting default address');
    final list = storedAddresses[customerId];
    if (list != null) {
      for (var i = 0; i < list.length; i++) {
        list[i] = list[i].copyWith(isDefault: list[i].id == addressId);
      }
    }
  }
}

class MockCustomerNotificationPreferencesRepository implements CustomerNotificationPreferencesRepository {
  final Map<String, CustomerNotificationPreferences> storedPrefs = {};
  bool shouldFail = false;
  String? delayCustomerId;
  Completer<void>? delayCompleter;

  @override
  Future<CustomerNotificationPreferences> getPreferences(String customerId) async {
    if (delayCompleter != null && (delayCustomerId == null || delayCustomerId == customerId)) {
      await delayCompleter!.future;
    }
    if (shouldFail) throw const ServerFailure(message: 'Simulated backend failure fetching preferences');
    return storedPrefs[customerId] ?? const CustomerNotificationPreferences();
  }

  @override
  Future<void> savePreferences({required String customerId, required CustomerNotificationPreferences preferences}) async {
    if (shouldFail) throw const ServerFailure(message: 'Simulated backend failure saving preferences');
    storedPrefs[customerId] = preferences;
  }
}

class TestAuthController extends AuthController {
  TestAuthController([AuthState? initial]) : _initial = initial;
  final AuthState? _initial;

  @override
  AuthState build() {
    return _initial ??
        const AuthState(
          role: UserRole.customer,
          userName: 'Alice Smith',
          shopName: '',
          isAuthenticated: true,
          userId: 'cust-uuid-101',
          email: 'alice@glamq.in',
        );
  }

  void switchUser(AuthState nextState) {
    state = nextState;
  }
}

void main() {
  group('Customer Profile Hub UI Tests', () {
    testWidgets('Renders customer initials, name, verified badges, and metrics', (tester) async {
      final container = ProviderContainer(
        overrides: [
          isSupabaseInitializedProvider.overrideWithValue(false),
          supabaseClientProvider.overrideWithValue(null),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const CustomerProfileScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Avatar initials & Customer Name
      expect(find.text('J'), findsOneWidget);
      expect(find.text('Jerry'), findsOneWidget);
      expect(find.text('+91 98765 00001'), findsOneWidget);

      // Truthful verification badges
      expect(find.text('Phone Verified'), findsOneWidget);
      expect(find.text('Email Verified'), findsOneWidget);

      // Quick Metric Counters
      expect(find.text('Favorites'), findsOneWidget);
      expect(find.text('Saved Shops'), findsOneWidget);
      expect(find.text('Addresses'), findsOneWidget);
      expect(find.text('Turn Alerts'), findsOneWidget);

      // Action items
      expect(find.text('Edit Profile Details'), findsOneWidget);
      expect(find.text('Saved Addresses'), findsOneWidget);
      expect(find.text('Notifications & Turn Alerts'), findsOneWidget);
      expect(find.text('Login & Security'), findsOneWidget);
      expect(find.text('Help & Support'), findsOneWidget);
      expect(find.text('Sign Out'), findsOneWidget);
    });

    testWidgets('Sign Out button opens confirmation dialog and can cancel', (tester) async {
      final container = ProviderContainer(
        overrides: [
          isSupabaseInitializedProvider.overrideWithValue(false),
          supabaseClientProvider.overrideWithValue(null),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const CustomerProfileScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Tap Sign Out
      await tester.ensureVisible(find.widgetWithText(GlamOutlinedButton, 'Sign Out'));
      await tester.tap(find.widgetWithText(GlamOutlinedButton, 'Sign Out'));
      await tester.pumpAndSettle();

      expect(find.text('Sign Out?'), findsOneWidget);
      expect(find.text('Cancel'), findsOneWidget);

      // Tap Cancel closes dialog without signing out
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(find.text('Sign Out?'), findsNothing);
      expect(container.read(authControllerProvider).isAuthenticated, isTrue);
    });
  });

  group('Customer Edit Profile Screen Tests', () {
    testWidgets('Prepopulates data, validates inputs, and saves updated name & phone', (tester) async {
      final container = ProviderContainer(
        overrides: [
          isSupabaseInitializedProvider.overrideWithValue(false),
          supabaseClientProvider.overrideWithValue(null),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const CustomerEditProfileScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Jerry'), findsOneWidget);
      expect(find.text('+91 98765 00001'), findsOneWidget);

      // Clear name and verify validation error
      await tester.enterText(find.widgetWithText(TextFormField, 'Jerry'), '');
      await tester.ensureVisible(find.widgetWithText(GlamPrimaryButton, 'Save Changes'));
      await tester.tap(find.widgetWithText(GlamPrimaryButton, 'Save Changes'));
      await tester.pumpAndSettle();

      expect(find.text('Please enter your full name.'), findsOneWidget);

      // Enter updated name and phone
      await tester.enterText(find.widgetWithText(TextFormField, ''), 'Jerry Sharma');
      await tester.enterText(find.widgetWithText(TextFormField, '+91 98765 00001'), '+91 98765 43210');
      await tester.ensureVisible(find.widgetWithText(GlamPrimaryButton, 'Save Changes'));
      await tester.tap(find.widgetWithText(GlamPrimaryButton, 'Save Changes'));
      await tester.pumpAndSettle();

      // Verify state updated
      final auth = container.read(authControllerProvider);
      expect(auth.userName, equals('Jerry Sharma'));
      expect(auth.phone, equals('+91 98765 43210'));
      expect(find.text('Profile updated successfully.'), findsOneWidget);
    });
  });

  group('Customer Saved Shops Tests', () {
    testWidgets('Renders saved shops list, allows removing a shop, and shows empty state', (tester) async {
      final container = ProviderContainer(
        overrides: [
          isSupabaseInitializedProvider.overrideWithValue(false),
          supabaseClientProvider.overrideWithValue(null),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const CustomerSavedShopsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verify pre-populated favorites for Jerry
      expect(find.text('Urban Gents Barber'), findsOneWidget);
      expect(find.byIcon(Icons.favorite), findsNWidgets(2));

      // Remove the first shop
      await tester.tap(find.byIcon(Icons.favorite).first);
      await tester.pumpAndSettle();

      expect(container.read(customerSavedShopsProvider).length, equals(1));
      expect(find.textContaining('Removed'), findsOneWidget);

      // Remove the remaining shop
      await tester.tap(find.byIcon(Icons.favorite).first);
      await tester.pumpAndSettle();

      expect(container.read(customerSavedShopsProvider).isEmpty, isTrue);
      expect(find.byType(GlamEmptyState), findsOneWidget);
      expect(find.text('No Saved Shops Yet'), findsOneWidget);
      expect(find.text('Explore Nearby Shops'), findsOneWidget);
    });
  });

  group('Customer Addresses Management Tests', () {
    testWidgets('Renders addresses, sets default, adds new address, and deletes with confirmation', (tester) async {
      final container = ProviderContainer(
        overrides: [
          isSupabaseInitializedProvider.overrideWithValue(false),
          supabaseClientProvider.overrideWithValue(null),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const CustomerAddressesScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Default pre-populated address for Jerry
      expect(find.text('Home'), findsOneWidget);
      expect(find.text('Default'), findsOneWidget);
      expect(find.textContaining('Palm Heights'), findsOneWidget);

      // Add a second address directly via notifier to test multiple addresses
      container.read(customerAddressesProvider.notifier).addAddress(
            label: 'Office',
            type: AddressLabelType.work,
            recipientName: 'Jerry',
            recipientPhone: '+91 98765 00001',
            addressLine1: 'Cyber City, Building 10',
            city: 'Gurugram',
            stateName: 'Haryana',
            postalCode: '122002',
            isDefault: false,
          );
      await tester.pumpAndSettle();

      expect(find.text('Office'), findsOneWidget);
      expect(container.read(customerAddressesProvider).length, equals(2));

      // Set Office as default
      final officeAddress = container.read(customerAddressesProvider).firstWhere((a) => a.label == 'Office');
      container.read(customerAddressesProvider.notifier).setDefault(officeAddress.id);
      await tester.pumpAndSettle();

      expect(officeAddress.isDefault, isFalse); // old instance
      expect(container.read(customerAddressesProvider).firstWhere((a) => a.label == 'Office').isDefault, isTrue);

      // Delete an address
      container.read(customerAddressesProvider.notifier).deleteAddress(officeAddress.id);
      await tester.pumpAndSettle();

      expect(container.read(customerAddressesProvider).length, equals(1));
    });
  });

  group('Customer Notification Preferences Tests', () {
    testWidgets('Toggles notification preferences cleanly and displays feedback', (tester) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const CustomerNotificationSettingsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Booking Confirmations'), findsOneWidget);
      expect(find.text('Live Turn Approaching Alerts'), findsOneWidget);
      expect(find.text('Promotional Messages & Offers'), findsOneWidget);

      // Initial preferences
      expect(container.read(customerNotificationPreferencesProvider).promotionalUpdates, isFalse);

      // Toggle promotional offers
      final promoSwitch = find.widgetWithText(SwitchListTile, 'Promotional Messages & Offers');
      await tester.ensureVisible(promoSwitch);
      await tester.tap(promoSwitch);
      await tester.pumpAndSettle();

      expect(container.read(customerNotificationPreferencesProvider).promotionalUpdates, isTrue);
    });
  });

  group('Customer Help & Security Tests', () {
    testWidgets('Help screen renders FAQs, contact details, and problem reporting sheet', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: const CustomerHelpSupportScreen(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('GlamQ Support Desk'), findsOneWidget);
      expect(find.text('support@glamq.in'), findsOneWidget);
      expect(find.text('How do I book an appointment or service?'), findsOneWidget);
      expect(find.text('Report a Problem'), findsOneWidget);

      // Open report problem sheet
      await tester.tap(find.text('Report a Problem'));
      await tester.pumpAndSettle();

      expect(find.text('Describe the Problem *'), findsOneWidget);
      expect(find.text('Submit Report'), findsOneWidget);
    });

    testWidgets('Security screen validates password match and provides account deletion request', (tester) async {
      final container = ProviderContainer(
        overrides: [
          isSupabaseInitializedProvider.overrideWithValue(false),
          supabaseClientProvider.overrideWithValue(null),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const CustomerSecuritySettingsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Change Password'), findsOneWidget);
      expect(find.text('Request Account Deletion'), findsOneWidget);

      // Enter mismatched passwords
      await tester.enterText(find.byType(TextFormField).first, 'Password123');
      await tester.enterText(find.byType(TextFormField).last, 'Different456');
      await tester.ensureVisible(find.widgetWithText(GlamPrimaryButton, 'Update Password'));
      await tester.tap(find.widgetWithText(GlamPrimaryButton, 'Update Password'));
      await tester.pumpAndSettle();

      expect(find.text('Passwords do not match.'), findsOneWidget);

      // Request deletion dialog
      final deleteBtn = find.text('Request Account Deletion');
      await tester.ensureVisible(deleteBtn);
      await tester.tap(deleteBtn);
      await tester.pumpAndSettle();

      expect(find.text('Delete Account Request'), findsOneWidget);
      expect(find.text('Submit Deletion Request'), findsOneWidget);
    });

    testWidgets('Profile hub renders at 360x640 without overflow', (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final container = ProviderContainer(
        overrides: [
          isSupabaseInitializedProvider.overrideWithValue(false),
          supabaseClientProvider.overrideWithValue(null),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const CustomerProfileScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
    });
  });

  group('Customer Persistence — Saved Shops Unit & Rollback Tests', () {
    test('Saving a shop updates state and propagates to repository', () async {
      final mockRepo = MockCustomerSavedShopsRepository();
      final authController = TestAuthController();

      final container = ProviderContainer(
        overrides: [
          customerSavedShopsRepositoryProvider.overrideWithValue(mockRepo),
          authControllerProvider.overrideWith(() => authController),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(customerSavedShopsProvider.notifier);
      const testShop = ExploreShopItem(
        id: 'shop-uuid-1',
        name: 'Royal Shave Studio',
        address: 'MG Road, Bengaluru',
        rating: '4.9',
        group: 'Hair & Skin',
        categories: ['Haircuts', 'Beard Trim'],
        availability: 'Open',
        queueInfo: '2 in queue',
      );

      final success = await notifier.saveShop(testShop);
      expect(success, isTrue);
      expect(container.read(customerSavedShopsProvider).length, equals(1));
      expect(container.read(customerSavedShopsProvider).first.id, equals('shop-uuid-1'));
      expect(mockRepo.storedShops['cust-uuid-101']?.length, equals(1));
    });

    test('Prevent duplicate saved shops (idempotent addition)', () async {
      final mockRepo = MockCustomerSavedShopsRepository();
      final authController = TestAuthController();

      final container = ProviderContainer(
        overrides: [
          customerSavedShopsRepositoryProvider.overrideWithValue(mockRepo),
          authControllerProvider.overrideWith(() => authController),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(customerSavedShopsProvider.notifier);
      const testShop = ExploreShopItem(
        id: 'shop-uuid-1',
        name: 'Royal Shave Studio',
        address: 'MG Road, Bengaluru',
        rating: '4.9',
        group: 'Hair & Skin',
        categories: ['Haircuts'],
        availability: 'Open',
        queueInfo: 'Open',
      );

      await notifier.saveShop(testShop);
      final secondSave = await notifier.saveShop(testShop);
      expect(secondSave, isTrue);
      expect(container.read(customerSavedShopsProvider).length, equals(1));
      expect(mockRepo.storedShops['cust-uuid-101']?.length, equals(1));
    });

    test('Optimistic rollback when saving a shop fails on backend', () async {
      final mockRepo = MockCustomerSavedShopsRepository()..shouldFail = true;
      final authController = TestAuthController();

      final container = ProviderContainer(
        overrides: [
          customerSavedShopsRepositoryProvider.overrideWithValue(mockRepo),
          authControllerProvider.overrideWith(() => authController),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(customerSavedShopsProvider.notifier);
      const testShop = ExploreShopItem(
        id: 'shop-uuid-fail',
        name: 'Failing Salon',
        address: 'Indiranagar',
        rating: '4.5',
        group: 'Hair & Skin',
        categories: ['Spa'],
        availability: 'Open',
        queueInfo: 'Open',
      );

      final success = await notifier.saveShop(testShop);
      expect(success, isFalse);
      expect(container.read(customerSavedShopsProvider).isEmpty, isTrue);
      expect(notifier.errorMessage, contains('Simulated backend failure'));
    });

    test('Optimistic rollback when removing a shop fails on backend', () async {
      final mockRepo = MockCustomerSavedShopsRepository();
      final authController = TestAuthController();

      const existingShop = ExploreShopItem(
        id: 'shop-uuid-keep',
        name: 'Persistent Salon',
        address: 'Koramangala',
        rating: '4.7',
        group: 'Hair & Skin',
        categories: ['Haircut'],
        availability: 'Open',
        queueInfo: 'Open',
      );
      mockRepo.storedShops['cust-uuid-101'] = [existingShop];

      final container = ProviderContainer(
        overrides: [
          customerSavedShopsRepositoryProvider.overrideWithValue(mockRepo),
          authControllerProvider.overrideWith(() => authController),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(customerSavedShopsProvider.notifier);
      await notifier.loadSavedShops('cust-uuid-101');
      expect(container.read(customerSavedShopsProvider).length, equals(1));

      mockRepo.shouldFail = true;
      final removeResult = await notifier.removeShop('shop-uuid-keep');
      expect(removeResult, isFalse);
      expect(container.read(customerSavedShopsProvider).length, equals(1));
      expect(container.read(customerSavedShopsProvider).first.id, equals('shop-uuid-keep'));
      expect(notifier.errorMessage, contains('Simulated backend failure'));
    });
  });

  group('Customer Persistence — Addresses Single-Default & Concurrency Tests', () {
    test('Adding first address automatically sets it as default', () async {
      final mockRepo = MockCustomerAddressRepository();
      final authController = TestAuthController();

      final container = ProviderContainer(
        overrides: [
          customerAddressRepositoryProvider.overrideWithValue(mockRepo),
          authControllerProvider.overrideWith(() => authController),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(customerAddressesProvider.notifier);
      final success = await notifier.addAddress(
        label: 'Home',
        type: AddressLabelType.home,
        recipientName: 'Alice',
        recipientPhone: '+91 99999 88888',
        addressLine1: '123 Palm Ave',
        city: 'Bengaluru',
        stateName: 'Karnataka',
        postalCode: '560001',
        isDefault: false,
      );

      expect(success, isTrue);
      final addresses = container.read(customerAddressesProvider);
      expect(addresses.length, equals(1));
      expect(addresses.first.isDefault, isTrue);
    });

    test('Adding second non-default address preserves single default', () async {
      final mockRepo = MockCustomerAddressRepository();
      final authController = TestAuthController();

      final container = ProviderContainer(
        overrides: [
          customerAddressRepositoryProvider.overrideWithValue(mockRepo),
          authControllerProvider.overrideWith(() => authController),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(customerAddressesProvider.notifier);
      await notifier.addAddress(
        label: 'Home',
        type: AddressLabelType.home,
        recipientName: 'Alice',
        recipientPhone: '+91 99999 88888',
        addressLine1: '123 Palm Ave',
        city: 'Bengaluru',
        stateName: 'Karnataka',
        postalCode: '560001',
        isDefault: true,
      );

      await notifier.addAddress(
        label: 'Work',
        type: AddressLabelType.work,
        recipientName: 'Alice',
        recipientPhone: '+91 99999 88888',
        addressLine1: 'Tech Park, Whitefield',
        city: 'Bengaluru',
        stateName: 'Karnataka',
        postalCode: '560066',
        isDefault: false,
      );

      final addresses = container.read(customerAddressesProvider);
      expect(addresses.length, equals(2));
      final defaultAddresses = addresses.where((a) => a.isDefault).toList();
      expect(defaultAddresses.length, equals(1));
      expect(defaultAddresses.first.label, equals('Home'));
    });

    test('Adding second address with isDefault=true unsets previous default', () async {
      final mockRepo = MockCustomerAddressRepository();
      final authController = TestAuthController();

      final container = ProviderContainer(
        overrides: [
          customerAddressRepositoryProvider.overrideWithValue(mockRepo),
          authControllerProvider.overrideWith(() => authController),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(customerAddressesProvider.notifier);
      await notifier.addAddress(
        label: 'Home',
        type: AddressLabelType.home,
        recipientName: 'Alice',
        recipientPhone: '+91 99999 88888',
        addressLine1: '123 Palm Ave',
        city: 'Bengaluru',
        stateName: 'Karnataka',
        postalCode: '560001',
        isDefault: true,
      );

      await notifier.addAddress(
        label: 'Work',
        type: AddressLabelType.work,
        recipientName: 'Alice',
        recipientPhone: '+91 99999 88888',
        addressLine1: 'Tech Park, Whitefield',
        city: 'Bengaluru',
        stateName: 'Karnataka',
        postalCode: '560066',
        isDefault: true,
      );

      final addresses = container.read(customerAddressesProvider);
      expect(addresses.length, equals(2));
      final defaultAddresses = addresses.where((a) => a.isDefault).toList();
      expect(defaultAddresses.length, equals(1));
      expect(defaultAddresses.first.label, equals('Work'));
      expect(addresses.firstWhere((a) => a.label == 'Home').isDefault, isFalse);
    });

    test('setDefault updates state ensuring exactly one default address at most', () async {
      final mockRepo = MockCustomerAddressRepository();
      final authController = TestAuthController();

      final container = ProviderContainer(
        overrides: [
          customerAddressRepositoryProvider.overrideWithValue(mockRepo),
          authControllerProvider.overrideWith(() => authController),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(customerAddressesProvider.notifier);
      await notifier.addAddress(
        label: 'Home',
        type: AddressLabelType.home,
        recipientName: 'Alice',
        recipientPhone: '+91 99999 88888',
        addressLine1: '123 Palm Ave',
        city: 'Bengaluru',
        stateName: 'Karnataka',
        postalCode: '560001',
        isDefault: true,
      );

      await notifier.addAddress(
        label: 'Work',
        type: AddressLabelType.work,
        recipientName: 'Alice',
        recipientPhone: '+91 99999 88888',
        addressLine1: 'Tech Park',
        city: 'Bengaluru',
        stateName: 'Karnataka',
        postalCode: '560066',
        isDefault: false,
      );

      final workAddress = container.read(customerAddressesProvider).firstWhere((a) => a.label == 'Work');
      final success = await notifier.setDefault(workAddress.id);
      expect(success, isTrue);

      final addresses = container.read(customerAddressesProvider);
      final defaultAddresses = addresses.where((a) => a.isDefault).toList();
      expect(defaultAddresses.length, equals(1));
      expect(defaultAddresses.first.label, equals('Work'));
      expect(addresses.firstWhere((a) => a.label == 'Home').isDefault, isFalse);
    });

    test('Deleting default address does not automatically promote another address (P3)', () async {
      final mockRepo = MockCustomerAddressRepository();
      final authController = TestAuthController();

      final container = ProviderContainer(
        overrides: [
          customerAddressRepositoryProvider.overrideWithValue(mockRepo),
          authControllerProvider.overrideWith(() => authController),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(customerAddressesProvider.notifier);
      await notifier.addAddress(
        label: 'Home',
        type: AddressLabelType.home,
        recipientName: 'Alice',
        recipientPhone: '+91 99999 88888',
        addressLine1: '123 Palm Ave',
        city: 'Bengaluru',
        stateName: 'Karnataka',
        postalCode: '560001',
        isDefault: true,
      );

      await notifier.addAddress(
        label: 'Work',
        type: AddressLabelType.work,
        recipientName: 'Alice',
        recipientPhone: '+91 99999 88888',
        addressLine1: 'Tech Park',
        city: 'Bengaluru',
        stateName: 'Karnataka',
        postalCode: '560066',
        isDefault: false,
      );

      final homeAddress = container.read(customerAddressesProvider).firstWhere((a) => a.label == 'Home');
      final success = await notifier.deleteAddress(homeAddress.id);
      expect(success, isTrue);

      final addresses = container.read(customerAddressesProvider);
      expect(addresses.length, equals(1));
      expect(addresses.first.label, equals('Work'));
      expect(addresses.first.isDefault, isFalse);
    });

    test('Deleting the only address leaves address list empty (P3)', () async {
      final mockRepo = MockCustomerAddressRepository();
      final authController = TestAuthController();

      final container = ProviderContainer(
        overrides: [
          customerAddressRepositoryProvider.overrideWithValue(mockRepo),
          authControllerProvider.overrideWith(() => authController),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(customerAddressesProvider.notifier);
      await notifier.addAddress(
        label: 'Home',
        type: AddressLabelType.home,
        recipientName: 'Alice',
        recipientPhone: '+91 99999 88888',
        addressLine1: '123 Palm Ave',
        city: 'Bengaluru',
        stateName: 'Karnataka',
        postalCode: '560001',
        isDefault: true,
      );

      final homeAddress = container.read(customerAddressesProvider).firstWhere((a) => a.label == 'Home');
      final success = await notifier.deleteAddress(homeAddress.id);
      expect(success, isTrue);

      final addresses = container.read(customerAddressesProvider);
      expect(addresses.isEmpty, isTrue);
    });

    test('Failed address deletion restores the previous list and default selection (P3)', () async {
      final mockRepo = MockCustomerAddressRepository();
      final authController = TestAuthController();

      final container = ProviderContainer(
        overrides: [
          customerAddressRepositoryProvider.overrideWithValue(mockRepo),
          authControllerProvider.overrideWith(() => authController),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(customerAddressesProvider.notifier);
      await notifier.addAddress(
        label: 'Home',
        type: AddressLabelType.home,
        recipientName: 'Alice',
        recipientPhone: '+91 99999 88888',
        addressLine1: '123 Palm Ave',
        city: 'Bengaluru',
        stateName: 'Karnataka',
        postalCode: '560001',
        isDefault: true,
      );

      await notifier.addAddress(
        label: 'Work',
        type: AddressLabelType.work,
        recipientName: 'Alice',
        recipientPhone: '+91 99999 88888',
        addressLine1: 'Tech Park',
        city: 'Bengaluru',
        stateName: 'Karnataka',
        postalCode: '560066',
        isDefault: false,
      );

      mockRepo.shouldFail = true;
      final homeAddress = container.read(customerAddressesProvider).firstWhere((a) => a.label == 'Home');
      final success = await notifier.deleteAddress(homeAddress.id);
      expect(success, isFalse);

      final addresses = container.read(customerAddressesProvider);
      expect(addresses.length, equals(2));
      expect(addresses.firstWhere((a) => a.label == 'Home').isDefault, isTrue);
      expect(addresses.firstWhere((a) => a.label == 'Work').isDefault, isFalse);
      expect(notifier.errorMessage, contains('Simulated backend failure'));
    });

    test('Optimistic rollback when saving address fails on backend', () async {
      final mockRepo = MockCustomerAddressRepository()..shouldFail = true;
      final authController = TestAuthController();

      final container = ProviderContainer(
        overrides: [
          customerAddressRepositoryProvider.overrideWithValue(mockRepo),
          authControllerProvider.overrideWith(() => authController),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(customerAddressesProvider.notifier);
      final success = await notifier.addAddress(
        label: 'Glitch Address',
        type: AddressLabelType.other,
        recipientName: 'Alice',
        recipientPhone: '+91 99999 88888',
        addressLine1: 'Err St',
        city: 'Bengaluru',
        stateName: 'Karnataka',
        postalCode: '560001',
      );

      expect(success, isFalse);
      expect(container.read(customerAddressesProvider).isEmpty, isTrue);
      expect(notifier.errorMessage, contains('Simulated backend failure'));
    });

    test('Optimistic rollback when setDefault fails on backend', () async {
      final mockRepo = MockCustomerAddressRepository();
      final authController = TestAuthController();

      final container = ProviderContainer(
        overrides: [
          customerAddressRepositoryProvider.overrideWithValue(mockRepo),
          authControllerProvider.overrideWith(() => authController),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(customerAddressesProvider.notifier);
      await notifier.addAddress(
        label: 'Home',
        type: AddressLabelType.home,
        recipientName: 'Alice',
        recipientPhone: '+91 99999 88888',
        addressLine1: '123 Palm Ave',
        city: 'Bengaluru',
        stateName: 'Karnataka',
        postalCode: '560001',
        isDefault: true,
      );

      await notifier.addAddress(
        label: 'Work',
        type: AddressLabelType.work,
        recipientName: 'Alice',
        recipientPhone: '+91 99999 88888',
        addressLine1: 'Tech Park',
        city: 'Bengaluru',
        stateName: 'Karnataka',
        postalCode: '560066',
        isDefault: false,
      );

      mockRepo.shouldFail = true;
      final workAddress = container.read(customerAddressesProvider).firstWhere((a) => a.label == 'Work');
      final success = await notifier.setDefault(workAddress.id);
      expect(success, isFalse);

      final addresses = container.read(customerAddressesProvider);
      expect(addresses.firstWhere((a) => a.label == 'Home').isDefault, isTrue);
      expect(addresses.firstWhere((a) => a.label == 'Work').isDefault, isFalse);
      expect(notifier.errorMessage, contains('Simulated backend failure'));
    });
  });

  group('Customer Persistence — Notification Preferences Tests', () {
    test('Loads preferences from repository on authentication', () async {
      final mockRepo = MockCustomerNotificationPreferencesRepository();
      mockRepo.storedPrefs['cust-uuid-101'] = const CustomerNotificationPreferences(
        bookingConfirmations: true,
        appointmentReminders: false,
        turnApproachingAlerts: true,
        promotionalUpdates: true,
        emailReceipts: false,
      );

      final authController = TestAuthController();
      final container = ProviderContainer(
        overrides: [
          customerNotificationPreferencesRepositoryProvider.overrideWithValue(mockRepo),
          authControllerProvider.overrideWith(() => authController),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(customerNotificationPreferencesProvider.notifier);
      await notifier.loadPreferences('cust-uuid-101');

      final prefs = container.read(customerNotificationPreferencesProvider);
      expect(prefs.bookingConfirmations, isTrue);
      expect(prefs.appointmentReminders, isFalse);
      expect(prefs.turnApproachingAlerts, isTrue);
      expect(prefs.promotionalUpdates, isTrue);
      expect(prefs.emailReceipts, isFalse);
    });

    test('Toggling transactional and promotional preferences persists to repository', () async {
      final mockRepo = MockCustomerNotificationPreferencesRepository();
      final authController = TestAuthController();

      final container = ProviderContainer(
        overrides: [
          customerNotificationPreferencesRepositoryProvider.overrideWithValue(mockRepo),
          authControllerProvider.overrideWith(() => authController),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(customerNotificationPreferencesProvider.notifier);
      final toggleResult = await notifier.togglePromotionalUpdates(true);
      expect(toggleResult, isTrue);

      expect(container.read(customerNotificationPreferencesProvider).promotionalUpdates, isTrue);
      expect(mockRepo.storedPrefs['cust-uuid-101']?.promotionalUpdates, isTrue);
    });

    test('Optimistic rollback when saving notification preferences fails on backend', () async {
      final mockRepo = MockCustomerNotificationPreferencesRepository()..shouldFail = true;
      final authController = TestAuthController();

      final container = ProviderContainer(
        overrides: [
          customerNotificationPreferencesRepositoryProvider.overrideWithValue(mockRepo),
          authControllerProvider.overrideWith(() => authController),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(customerNotificationPreferencesProvider.notifier);
      expect(container.read(customerNotificationPreferencesProvider).promotionalUpdates, isFalse);

      final toggleResult = await notifier.togglePromotionalUpdates(true);
      expect(toggleResult, isFalse);

      expect(container.read(customerNotificationPreferencesProvider).promotionalUpdates, isFalse);
      expect(notifier.errorMessage, contains('Simulated backend failure'));
    });
  });

  group('Customer Account Isolation & Sign-Out Cleanup Tests', () {
    test('Sign out resets saved shops, addresses, and notification preferences to guest state', () async {
      final mockShopsRepo = MockCustomerSavedShopsRepository();
      final mockAddressRepo = MockCustomerAddressRepository();
      final mockPrefsRepo = MockCustomerNotificationPreferencesRepository();

      final authController = TestAuthController(
        const AuthState(
          role: UserRole.customer,
          userName: 'Alice Smith',
          shopName: '',
          isAuthenticated: true,
          userId: 'cust-uuid-101',
          email: 'alice@glamq.in',
        ),
      );

      final container = ProviderContainer(
        overrides: [
          customerSavedShopsRepositoryProvider.overrideWithValue(mockShopsRepo),
          customerAddressRepositoryProvider.overrideWithValue(mockAddressRepo),
          customerNotificationPreferencesRepositoryProvider.overrideWithValue(mockPrefsRepo),
          authControllerProvider.overrideWith(() => authController),
        ],
      );
      addTearDown(container.dispose);

      await container.read(customerSavedShopsProvider.notifier).saveShop(
        const ExploreShopItem(
          id: 'shop-uuid-1',
          name: 'Alice Barber',
          address: 'Road 1',
          rating: '4.8',
          group: 'Hair & Skin',
          categories: ['Haircuts'],
          availability: 'Open',
          queueInfo: 'Open',
        ),
      );

      await container.read(customerAddressesProvider.notifier).addAddress(
        label: 'Alice Home',
        type: AddressLabelType.home,
        recipientName: 'Alice',
        recipientPhone: '+91 99999 88888',
        addressLine1: 'Alice Residence',
        city: 'Bengaluru',
        stateName: 'Karnataka',
        postalCode: '560001',
      );

      expect(container.read(customerSavedShopsProvider).length, equals(1));
      expect(container.read(customerAddressesProvider).length, equals(1));

      authController.logout();

      expect(container.read(customerSavedShopsProvider).isEmpty, isTrue);
      expect(container.read(customerAddressesProvider).isEmpty, isTrue);
      expect(container.read(customerNotificationPreferencesProvider).promotionalUpdates, isFalse);
    });

    test('Account switching cleanly reloads data for the new customer without leaking previous customer data', () async {
      final mockShopsRepo = MockCustomerSavedShopsRepository();
      final mockAddressRepo = MockCustomerAddressRepository();
      final mockPrefsRepo = MockCustomerNotificationPreferencesRepository();

      mockShopsRepo.storedShops['user-1'] = [
        const ExploreShopItem(
          id: 'shop-user-1',
          name: 'User 1 Salon',
          address: 'Loc 1',
          rating: '4.8',
          group: 'Hair & Skin',
          categories: ['Haircuts'],
          availability: 'Open',
          queueInfo: 'Open',
        ),
      ];

      mockShopsRepo.storedShops['user-2'] = [
        const ExploreShopItem(
          id: 'shop-user-2',
          name: 'User 2 Spa',
          address: 'Loc 2',
          rating: '4.9',
          group: 'Hair & Skin',
          categories: ['Spa'],
          availability: 'Open',
          queueInfo: 'Open',
        ),
      ];

      final authController = TestAuthController(
        const AuthState(
          role: UserRole.customer,
          userName: 'User One',
          shopName: '',
          isAuthenticated: true,
          userId: 'user-1',
        ),
      );

      final container = ProviderContainer(
        overrides: [
          customerSavedShopsRepositoryProvider.overrideWithValue(mockShopsRepo),
          customerAddressRepositoryProvider.overrideWithValue(mockAddressRepo),
          customerNotificationPreferencesRepositoryProvider.overrideWithValue(mockPrefsRepo),
          authControllerProvider.overrideWith(() => authController),
        ],
      );
      addTearDown(container.dispose);

      await container.read(customerSavedShopsProvider.notifier).loadSavedShops('user-1');
      expect(container.read(customerSavedShopsProvider).first.name, equals('User 1 Salon'));

      authController.switchUser(
        const AuthState(
          role: UserRole.customer,
          userName: 'User Two',
          shopName: '',
          isAuthenticated: true,
          userId: 'user-2',
        ),
      );

      await container.read(customerSavedShopsProvider.notifier).loadSavedShops('user-2');
      final shopsUser2 = container.read(customerSavedShopsProvider);
      expect(shopsUser2.length, equals(1));
      expect(shopsUser2.first.name, equals('User 2 Spa'));
      expect(shopsUser2.any((s) => s.name == 'User 1 Salon'), isFalse);
    });

    test('Stale async load for Customer A is discarded when switching to Customer B (Saved Shops) (P2)', () async {
      final mockShopsRepo = MockCustomerSavedShopsRepository();
      final completerA = Completer<void>();
      mockShopsRepo.delayCustomerId = 'user-A';
      mockShopsRepo.delayCompleter = completerA;
      mockShopsRepo.storedShops['user-A'] = [
        const ExploreShopItem(
          id: 'shop-A',
          name: 'Shop of User A',
          address: 'Street A',
          rating: '4.8',
          group: 'Hair & Skin',
          categories: ['Haircuts'],
          availability: 'Open',
          queueInfo: 'Open',
        ),
      ];
      mockShopsRepo.storedShops['user-B'] = [
        const ExploreShopItem(
          id: 'shop-B',
          name: 'Shop of User B',
          address: 'Street B',
          rating: '4.9',
          group: 'Hair & Skin',
          categories: ['Spa'],
          availability: 'Open',
          queueInfo: 'Open',
        ),
      ];

      final authController = TestAuthController(
        const AuthState(
          role: UserRole.customer,
          userName: 'User A',
          shopName: '',
          isAuthenticated: true,
          userId: 'user-A',
        ),
      );

      final container = ProviderContainer(
        overrides: [
          customerSavedShopsRepositoryProvider.overrideWithValue(mockShopsRepo),
          authControllerProvider.overrideWith(() => authController),
        ],
      );
      addTearDown(container.dispose);

      // Trigger load for User A (which will await completerA)
      final loadFutureA = container.read(customerSavedShopsProvider.notifier).loadSavedShops('user-A');

      // Immediately switch to User B
      authController.switchUser(
        const AuthState(
          role: UserRole.customer,
          userName: 'User B',
          shopName: '',
          isAuthenticated: true,
          userId: 'user-B',
        ),
      );

      // Remove the delay for User B and load User B
      mockShopsRepo.delayCompleter = null;
      await container.read(customerSavedShopsProvider.notifier).loadSavedShops('user-B');
      expect(container.read(customerSavedShopsProvider).map((s) => s.name), contains('Shop of User B'));

      // Now complete the delayed request for User A
      completerA.complete();
      await loadFutureA;

      // Verify User A data NEVER overwrote User B state
      final currentShops = container.read(customerSavedShopsProvider);
      expect(currentShops.length, equals(1));
      expect(currentShops.first.name, equals('Shop of User B'));
      expect(currentShops.any((s) => s.name == 'Shop of User A'), isFalse);
    });

    test('Stale async load for Customer A is discarded when switching to Customer B (Addresses) (P2)', () async {
      final mockAddressRepo = MockCustomerAddressRepository();
      final completerA = Completer<void>();
      mockAddressRepo.delayCustomerId = 'user-A';
      mockAddressRepo.delayCompleter = completerA;
      mockAddressRepo.storedAddresses['user-A'] = [
        CustomerAddress(
          id: 'addr-A',
          label: 'User A Home',
          type: AddressLabelType.home,
          recipientName: 'User A',
          recipientPhone: '+91 99999 11111',
          addressLine1: 'Line A',
          city: 'City A',
          state: 'State A',
          postalCode: '111001',
          createdAt: DateTime.now(),
        ),
      ];
      mockAddressRepo.storedAddresses['user-B'] = [
        CustomerAddress(
          id: 'addr-B',
          label: 'User B Work',
          type: AddressLabelType.work,
          recipientName: 'User B',
          recipientPhone: '+91 99999 22222',
          addressLine1: 'Line B',
          city: 'City B',
          state: 'State B',
          postalCode: '222002',
          createdAt: DateTime.now(),
        ),
      ];

      final authController = TestAuthController(
        const AuthState(
          role: UserRole.customer,
          userName: 'User A',
          shopName: '',
          isAuthenticated: true,
          userId: 'user-A',
        ),
      );

      final container = ProviderContainer(
        overrides: [
          customerAddressRepositoryProvider.overrideWithValue(mockAddressRepo),
          authControllerProvider.overrideWith(() => authController),
        ],
      );
      addTearDown(container.dispose);

      // Trigger load for User A (awaits completerA)
      final loadFutureA = container.read(customerAddressesProvider.notifier).loadAddresses('user-A');

      // Immediately switch to User B
      authController.switchUser(
        const AuthState(
          role: UserRole.customer,
          userName: 'User B',
          shopName: '',
          isAuthenticated: true,
          userId: 'user-B',
        ),
      );

      mockAddressRepo.delayCompleter = null;
      await container.read(customerAddressesProvider.notifier).loadAddresses('user-B');
      expect(container.read(customerAddressesProvider).map((a) => a.label), contains('User B Work'));

      // Complete delayed request for User A
      completerA.complete();
      await loadFutureA;

      // Verify User A data NEVER overwrote User B state
      final currentAddresses = container.read(customerAddressesProvider);
      expect(currentAddresses.length, equals(1));
      expect(currentAddresses.first.label, equals('User B Work'));
      expect(currentAddresses.any((a) => a.label == 'User A Home'), isFalse);
    });

    test('Stale async load for Customer A is discarded when switching to Customer B (Notification Preferences) (P2)', () async {
      final mockPrefsRepo = MockCustomerNotificationPreferencesRepository();
      final completerA = Completer<void>();
      mockPrefsRepo.delayCustomerId = 'user-A';
      mockPrefsRepo.delayCompleter = completerA;
      mockPrefsRepo.storedPrefs['user-A'] = const CustomerNotificationPreferences(
        bookingConfirmations: false,
        appointmentReminders: false,
        promotionalUpdates: true,
      );
      mockPrefsRepo.storedPrefs['user-B'] = const CustomerNotificationPreferences(
        bookingConfirmations: true,
        appointmentReminders: true,
        promotionalUpdates: false,
      );

      final authController = TestAuthController(
        const AuthState(
          role: UserRole.customer,
          userName: 'User A',
          shopName: '',
          isAuthenticated: true,
          userId: 'user-A',
        ),
      );

      final container = ProviderContainer(
        overrides: [
          customerNotificationPreferencesRepositoryProvider.overrideWithValue(mockPrefsRepo),
          authControllerProvider.overrideWith(() => authController),
        ],
      );
      addTearDown(container.dispose);

      // Trigger load for User A
      final loadFutureA = container.read(customerNotificationPreferencesProvider.notifier).loadPreferences('user-A');

      // Switch to User B
      authController.switchUser(
        const AuthState(
          role: UserRole.customer,
          userName: 'User B',
          shopName: '',
          isAuthenticated: true,
          userId: 'user-B',
        ),
      );

      mockPrefsRepo.delayCompleter = null;
      await container.read(customerNotificationPreferencesProvider.notifier).loadPreferences('user-B');
      expect(container.read(customerNotificationPreferencesProvider).promotionalUpdates, isFalse);

      // Complete delayed request for User A
      completerA.complete();
      await loadFutureA;

      // Verify User A data NEVER overwrote User B state
      final currentPrefs = container.read(customerNotificationPreferencesProvider);
      expect(currentPrefs.promotionalUpdates, isFalse);
      expect(currentPrefs.bookingConfirmations, isTrue);
    });
  });
}
