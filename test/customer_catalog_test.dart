import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glamq/app/theme/app_theme.dart';
import 'package:glamq/core/errors/failure.dart';
import 'package:glamq/core/services/supabase_service.dart';
import 'package:glamq/features/customer/data/repositories/mock_customer_catalog_repository.dart';
import 'package:glamq/features/customer/data/repositories/supabase_customer_catalog_repository.dart';
import 'package:glamq/features/customer/domain/models/customer_cart.dart';
import 'package:glamq/features/customer/domain/models/customer_catalog.dart';
import 'package:glamq/features/customer/domain/repositories/customer_catalog_repository.dart';
import 'package:glamq/features/customer/presentation/providers/customer_cart_provider.dart';
import 'package:glamq/features/customer/presentation/providers/customer_catalog_provider.dart';
import 'package:glamq/app/router.dart';
import 'package:glamq/features/customer/presentation/screens/customer_explore_screen.dart';
import 'package:glamq/features/customer/presentation/screens/customer_home_screen.dart';
import 'package:glamq/features/customer/presentation/screens/customer_shop_detail_screen.dart';
import 'package:glamq/features/customer/presentation/widgets/shop_services_modal.dart';
import 'package:glamq/features/customer/domain/models/customer_address.dart';
import 'package:glamq/features/customer/domain/models/shop_storefront_details.dart';
import 'package:glamq/features/customer/presentation/providers/customer_address_provider.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide AuthState;
import 'package:glamq/core/constants/app_constants.dart';
import 'package:glamq/features/auth/presentation/controllers/auth_controller.dart';
import 'package:glamq/features/booking/presentation/providers/booking_repository_provider.dart';
import 'package:glamq/features/shop_owner/domain/models/shop_booking.dart';
import 'package:glamq/shared/models/user_role.dart';
import 'package:glamq/shared/widgets/glam_brand_header.dart';

class _FakeCatalogRepository extends CustomerCatalogRepository {
  final CustomerCatalog Function() _catalogProvider;
  final Future<ShopStorefrontDetails> Function(String shopId)? _storefrontProvider;
  int callCount = 0;

  _FakeCatalogRepository(this._catalogProvider, [this._storefrontProvider]);

  @override
  Future<CustomerCatalog> getCatalog() async {
    callCount++;
    return _catalogProvider();
  }

  @override
  Future<ShopStorefrontDetails> getShopStorefrontDetails(String shopId) async {
    if (_storefrontProvider != null) {
      return _storefrontProvider!(shopId);
    }
    return super.getShopStorefrontDetails(shopId);
  }
}

void main() {
  group('Customer Catalog Model & ID Preservation Tests', () {
    test('ExploreShopItem.fromSupabase maps real shop ID and calculates derived fields', () {
      final rawShop = {
        'id': 'shop_6885ada9ddab',
        'name': 'Laxmi beauty parlour',
        'address': 'ashok vihar phase 2 gurgaon',
        'rating': '4.8',
        'interaction_model': 'appointment_queue',
      };

      final s1 = ExploreServiceItem.fromSupabase(
        {
          'id': 'srv_08c81f744ff0',
          'shop_id': 'shop_6885ada9ddab',
          'name': 'Fruit Facial & Clean-up',
          'category': 'Beauty Parlour',
          'price_paise': 65000,
          'duration_minutes': 45,
          'description': 'Rejuvenating herbal facial',
          'is_active': true,
        },
        shopName: 'Laxmi beauty parlour',
      );

      final s2 = ExploreServiceItem.fromSupabase(
        {
          'id': 'srv_7ea09ff33aeb',
          'shop_id': 'shop_6885ada9ddab',
          'name': 'Eyebrow Threading & Upper Lip',
          'category': 'Beauty Parlour',
          'price_paise': 10000,
          'duration_minutes': 15,
          'description': 'Precision threading',
          'is_active': true,
        },
        shopName: 'Laxmi beauty parlour',
      );

      final shop = ExploreShopItem.fromSupabase(rawShop, [s1, s2]);

      expect(shop.id, equals('shop_6885ada9ddab'));
      expect(shop.effectiveId, equals('shop_6885ada9ddab'));
      expect(shop.name, equals('Laxmi beauty parlour'));
      expect(shop.address, equals('ashok vihar phase 2 gurgaon'));
      expect(shop.rating, equals('4.8'));
      expect(shop.categories, equals(['Beauty Parlour']));
      expect(shop.group, equals('Hair & Skin'));
      expect(shop.servicesOffered, equals(['Fruit Facial & Clean-up', 'Eyebrow Threading & Upper Lip']));
      expect(shop.startingPrice, equals('₹100'));
      expect(shop.duration, equals('15–45 mins'));
      expect(shop.serves, equals('Women only'));
    });

    test('ExploreServiceItem.fromSupabase preserves exact database IDs and prices', () {
      final s = ExploreServiceItem.fromSupabase(
        {
          'id': 'srv_08c81f744ff0',
          'shop_id': 'shop_6885ada9ddab',
          'name': 'Fruit Facial & Clean-up',
          'category': 'Beauty Parlour',
          'price_paise': 65000,
          'duration_minutes': 45,
          'is_active': true,
        },
        shopName: 'Laxmi beauty parlour',
      );

      expect(s.id, equals('srv_08c81f744ff0'));
      expect(s.effectiveId, equals('srv_08c81f744ff0'));
      expect(s.shopId, equals('shop_6885ada9ddab'));
      expect(s.effectiveShopId, equals('shop_6885ada9ddab'));
      expect(s.pricePaise, equals(65000));
      expect(s.price, equals('₹650'));
      expect(s.durationMinutes, equals(45));
      expect(s.duration, equals('45 mins'));
      expect(s.group, equals('Hair & Skin'));
      expect(s.serviceMode, equals(ServiceMode.service));
    });

    test('Real database IDs flow into CustomerCartItem and BookingServiceItem', () {
      final s = ExploreServiceItem.fromSupabase(
        {
          'id': 'srv_7ea09ff33aeb',
          'shop_id': 'shop_6885ada9ddab',
          'name': 'Eyebrow Threading & Upper Lip',
          'category': 'Beauty Parlour',
          'price_paise': 10000,
          'duration_minutes': 15,
        },
        shopName: 'Laxmi beauty parlour',
      );

      final cartItem = CustomerCartItem(
        serviceId: s.effectiveId,
        serviceName: s.name,
        pricePaise: s.pricePaise,
        durationMinutes: s.durationMinutes,
        category: s.category,
      );

      expect(cartItem.serviceId, equals('srv_7ea09ff33aeb'));
      expect(cartItem.pricePaise, equals(10000));

      final bookingItem = cartItem.toBookingServiceItem(stylist: 'Senior Stylist');
      expect(bookingItem.serviceId, equals('srv_7ea09ff33aeb'));
      expect(bookingItem.serviceName, equals('Eyebrow Threading & Upper Lip'));
      expect(bookingItem.pricePaise, equals(10000));
      expect(bookingItem.durationMinutes, equals(15));
      expect(bookingItem.category, equals('Beauty Parlour'));
      expect(bookingItem.stylistName, equals('Senior Stylist'));
    });
  });

  group('Customer Explore Screen with Real Catalog Discovery', () {
    late CustomerCatalog testCatalog;

    setUp(() {
      final s1 = ExploreServiceItem.fromSupabase(
        {
          'id': 'srv_08c81f744ff0',
          'shop_id': 'shop_6885ada9ddab',
          'name': 'Fruit Facial & Clean-up',
          'category': 'Beauty Parlour',
          'price_paise': 65000,
          'duration_minutes': 45,
          'is_active': true,
        },
        shopName: 'Laxmi beauty parlour',
      );

      final s2 = ExploreServiceItem.fromSupabase(
        {
          'id': 'srv_7ea09ff33aeb',
          'shop_id': 'shop_6885ada9ddab',
          'name': 'Eyebrow Threading & Upper Lip',
          'category': 'Beauty Parlour',
          'price_paise': 10000,
          'duration_minutes': 15,
          'is_active': true,
        },
        shopName: 'Laxmi beauty parlour',
      );

      final shop = ExploreShopItem.fromSupabase(
        {
          'id': 'shop_6885ada9ddab',
          'name': 'Laxmi beauty parlour',
          'address': 'ashok vihar phase 2 gurgaon',
          'rating': '4.8',
        },
        [s1, s2],
      );

      testCatalog = CustomerCatalog(
        shops: [shop],
        services: [s1, s2],
        isMockData: false,
      );
    });

    testWidgets('Explore screen renders Laxmi beauty parlour and its services from catalog', (tester) async {
      final repo = _FakeCatalogRepository(() => testCatalog);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            customerCatalogRepositoryProvider.overrideWithValue(repo),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const CustomerExploreScreen(),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Verify Laxmi beauty parlour is discovered
      expect(find.text('Laxmi beauty parlour'), findsWidgets);
      expect(find.text('Fruit Facial & Clean-up'), findsOneWidget);
      expect(find.text('Eyebrow Threading & Upper Lip'), findsOneWidget);
      expect(find.text('₹650'), findsOneWidget);
      expect(find.text('₹100'), findsOneWidget);
      expect(find.textContaining('Starting from ₹100'), findsOneWidget);
    });

    testWidgets('Explore screen filters services by category correctly', (tester) async {
      final repo = _FakeCatalogRepository(() => testCatalog);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            customerCatalogRepositoryProvider.overrideWithValue(repo),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const CustomerExploreScreen(initialCategory: 'Beauty Parlour'),
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('Laxmi beauty parlour'), findsWidgets);
      expect(find.text('Fruit Facial & Clean-up'), findsOneWidget);
      expect(find.text('Eyebrow Threading & Upper Lip'), findsOneWidget);
    });

    testWidgets('Explore screen search filter matches Laxmi services', (tester) async {
      final repo = _FakeCatalogRepository(() => testCatalog);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            customerCatalogRepositoryProvider.overrideWithValue(repo),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const CustomerExploreScreen(),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Search for 'Fruit'
      await tester.enterText(find.byType(TextField).first, 'Fruit');
      await tester.pumpAndSettle();

      expect(find.text('Fruit Facial & Clean-up'), findsOneWidget);
      expect(find.text('Eyebrow Threading & Upper Lip'), findsNothing);
    });

    testWidgets('Explore screen displays error state and supports retry', (tester) async {
      var shouldFail = true;
      final repo = _FakeCatalogRepository(() {
        if (shouldFail) {
          throw Exception('Network unreachable');
        }
        return testCatalog;
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            customerCatalogRepositoryProvider.overrideWithValue(repo),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const CustomerExploreScreen(),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Error state displayed
      expect(find.text('Failed to load catalogue'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);

      // Now resolve and tap retry
      shouldFail = false;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();

      expect(find.text('Laxmi beauty parlour'), findsWidgets);
      expect(find.text('Fruit Facial & Clean-up'), findsOneWidget);
    });
  });

  group('Customer Home Screen with Shared Catalog', () {
    testWidgets('Home screen renders Laxmi beauty parlour under Available Shops', (tester) async {
      final s1 = ExploreServiceItem.fromSupabase(
        {
          'id': 'srv_08c81f744ff0',
          'shop_id': 'shop_6885ada9ddab',
          'name': 'Fruit Facial & Clean-up',
          'category': 'Beauty Parlour',
          'price_paise': 65000,
          'duration_minutes': 45,
        },
        shopName: 'Laxmi beauty parlour',
      );

      final shop = ExploreShopItem.fromSupabase(
        {
          'id': 'shop_6885ada9ddab',
          'name': 'Laxmi beauty parlour',
          'address': 'ashok vihar phase 2 gurgaon',
          'rating': '4.8',
        },
        [s1],
      );

      final catalog = CustomerCatalog(
        shops: [shop],
        services: [s1],
        isMockData: false,
      );

      final repo = _FakeCatalogRepository(() => catalog);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            customerCatalogRepositoryProvider.overrideWithValue(repo),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const CustomerHomeScreen(),
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('Available Shops'), findsOneWidget);
      expect(find.text('Laxmi beauty parlour'), findsOneWidget);
      expect(find.text('Beauty Parlour'), findsWidgets);
    });

    testWidgets('Home screen displays useful empty state when zero shops are available', (tester) async {
      const emptyCatalog = CustomerCatalog(
        shops: [],
        services: [],
        isMockData: false,
      );

      final repo = _FakeCatalogRepository(() => emptyCatalog);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            customerCatalogRepositoryProvider.overrideWithValue(repo),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const CustomerHomeScreen(),
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('No partner shops currently available.'), findsOneWidget);
    });

    testWidgets('Home screen renders Laxmi beauty parlour when placed beyond the original first four entries', (tester) async {
      final shops = <ExploreShopItem>[
        for (int i = 1; i <= 4; i++)
          ExploreShopItem(
            id: 'shop_seed_$i',
            name: 'Seed Salon $i',
            address: 'Main Street $i',
            rating: '4.7',
            group: 'Hair & Skin',
            categories: const ['Salon'],
            availability: 'Open',
            queueInfo: 'Available',
          ),
        // 5th shop: Laxmi beauty parlour (index 4, beyond original first four entries)
        const ExploreShopItem(
          id: 'shop_6885ada9ddab',
          name: 'Laxmi beauty parlour',
          address: 'ashok vihar phase 2 gurgaon',
          rating: '4.8',
          group: 'Hair & Skin',
          categories: ['Beauty Parlour'],
          availability: 'Open',
          queueInfo: 'Available',
        ),
        // 6th and 7th shops to test preview expansion and View All button
        const ExploreShopItem(
          id: 'shop_seed_6',
          name: 'Seed Salon 6',
          address: 'Main Street 6',
          rating: '4.6',
          group: 'Hair & Skin',
          categories: ['Salon'],
          availability: 'Open',
          queueInfo: 'Available',
        ),
        const ExploreShopItem(
          id: 'shop_seed_7',
          name: 'Seed Salon 7',
          address: 'Main Street 7',
          rating: '4.5',
          group: 'Hair & Skin',
          categories: ['Salon'],
          availability: 'Open',
          queueInfo: 'Available',
        ),
      ];

      final catalog = CustomerCatalog(
        shops: shops,
        services: const [],
        isMockData: false,
      );

      final repo = _FakeCatalogRepository(() => catalog);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            customerCatalogRepositoryProvider.overrideWithValue(repo),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const CustomerHomeScreen(),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Laxmi beauty parlour is rendered despite being beyond first four
      expect(find.text('Laxmi beauty parlour'), findsOneWidget);
      // Section header View All action is rendered
      expect(find.text('View All'), findsOneWidget);
      // Bottom View All button is rendered for the 7 shops
      expect(find.text('View All 7 Shops'), findsOneWidget);
    });

    testWidgets('Home screen View All action triggers navigation to Customer Explore', (tester) async {
      final shops = <ExploreShopItem>[
        for (int i = 1; i <= 7; i++)
          ExploreShopItem(
            id: 'shop_seed_$i',
            name: 'Seed Salon $i',
            address: 'Main Street $i',
            rating: '4.7',
            group: 'Hair & Skin',
            categories: const ['Salon'],
            availability: 'Open',
            queueInfo: 'Available',
          ),
      ];

      final catalog = CustomerCatalog(
        shops: shops,
        services: const [],
        isMockData: false,
      );

      final repo = _FakeCatalogRepository(() => catalog);

      final router = GoRouter(
        initialLocation: '/customer/home',
        routes: [
          GoRoute(
            path: '/customer/home',
            builder: (context, state) => const CustomerHomeScreen(),
          ),
          GoRoute(
            path: '/customer/explore',
            builder: (context, state) => const Scaffold(body: Text('Explore Destination Page')),
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            customerCatalogRepositoryProvider.overrideWithValue(repo),
          ],
          child: MaterialApp.router(
            theme: AppTheme.lightTheme,
            routerConfig: router,
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Tap View All in header
      final viewAllFinder = find.text('View All');
      await tester.ensureVisible(viewAllFinder);
      await tester.tap(viewAllFinder);
      await tester.pumpAndSettle();

      expect(find.text('Explore Destination Page'), findsOneWidget);
    });

    testWidgets('Tapping Laxmi beauty parlour card on Home navigates to Customer Shop Detail and displays active services', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final s1 = ExploreServiceItem.fromSupabase(
        {
          'id': 'srv_08c81f744ff0',
          'shop_id': 'shop_6885ada9ddab',
          'name': 'Fruit Facial & Clean-up',
          'category': 'Beauty Parlour',
          'price_paise': 65000,
          'duration_minutes': 45,
        },
        shopName: 'Laxmi beauty parlour',
      );

      final s2 = ExploreServiceItem.fromSupabase(
        {
          'id': 'srv_7ea09ff33aeb',
          'shop_id': 'shop_6885ada9ddab',
          'name': 'Eyebrow Threading & Upper Lip',
          'category': 'Beauty Parlour',
          'price_paise': 10000,
          'duration_minutes': 15,
        },
        shopName: 'Laxmi beauty parlour',
      );

      const otherService = ExploreServiceItem(
        id: 'srv_other_1',
        shopId: 'shop_seed_other',
        name: 'Men Haircut Deluxe',
        shopName: 'Urban Barber',
        category: 'Barber',
        group: 'Hair & Skin',
        duration: '30 mins',
        price: '₹300',
        pricePaise: 30000,
        durationMinutes: 30,
        queueState: 'Available',
        serviceMode: ServiceMode.service,
        icon: Icons.content_cut_outlined,
      );

      final laxmiShop = ExploreShopItem.fromSupabase(
        {
          'id': 'shop_6885ada9ddab',
          'name': 'Laxmi beauty parlour',
          'address': 'ashok vihar phase 2 gurgaon',
          'rating': '4.8',
        },
        [s1, s2],
      );

      const otherShop = ExploreShopItem(
        id: 'shop_seed_other',
        name: 'Urban Barber',
        address: 'MG Road, Gurgaon',
        rating: '4.7',
        group: 'Hair & Skin',
        categories: ['Barber'],
        availability: 'Open',
        queueInfo: 'Available',
      );

      final catalog = CustomerCatalog(
        shops: [laxmiShop, otherShop],
        services: [s1, s2, otherService],
        isMockData: false,
      );

      final confirmedWeeklySchedule = [
        for (int day = 0; day < 7; day++)
          ShopOperatingHour(
            dayOfWeek: day,
            openingTime: '09:00:00',
            closingTime: '20:30:00',
            isClosed: false,
          ),
      ];

      final laxmiStorefront = ShopStorefrontDetails(
        id: laxmiShop.effectiveId,
        name: laxmiShop.name,
        address: laxmiShop.address,
        rating: laxmiShop.rating,
        hasRealRating: laxmiShop.hasRealRating,
        description: laxmiShop.description,
        amenities: laxmiShop.amenities ?? const [],
        categories: laxmiShop.categories,
        serves: laxmiShop.serves,
        operatingHoursConfirmed: true,
        weeklySchedule: confirmedWeeklySchedule,
        activeServices: [s1, s2],
        timezone: 'Asia/Kolkata',
        timezoneConfirmed: true,
      );

      final repo = _FakeCatalogRepository(
        () => catalog,
        (shopId) async {
          if (shopId != laxmiShop.effectiveId) {
            throw StateError('Unexpected storefront request: $shopId');
          }
          return laxmiStorefront;
        },
      );

      final router = GoRouter(
        initialLocation: '/customer/home',
        routes: [
          GoRoute(
            path: '/customer/home',
            builder: (context, state) => const CustomerHomeScreen(),
          ),
          GoRoute(
            path: '/customer/explore',
            builder: (context, state) => CustomerExploreScreen(
              initialCategory: state.uri.queryParameters['category'],
              initialService: state.uri.queryParameters['service'],
              initialShopId: state.uri.queryParameters['shopId'] ??
                  state.uri.queryParameters['shop_id'],
            ),
          ),
          GoRoute(
            path: AppRoutes.customerShopDetail,
            builder: (context, state) {
              final shopId = state.pathParameters['shopId'] ?? '';
              final shopExtra = state.extra as ExploreShopItem?;
              return CustomerShopDetailScreen(
                shopId: shopId,
                initialShop: shopExtra,
              );
            },
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            customerCatalogRepositoryProvider.overrideWithValue(repo),
          ],
          child: MaterialApp.router(
            theme: AppTheme.lightTheme,
            routerConfig: router,
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Verify Laxmi beauty parlour card is on Home
      expect(find.text('Laxmi beauty parlour'), findsOneWidget);

      // Find the Book action for Laxmi beauty parlour and tap it
      final bookFinder = find.text('Book').first;
      await tester.ensureVisible(bookFinder);
      await tester.tap(bookFinder);
      await tester.pumpAndSettle();

      // Verify route was opened with real Supabase shopId on Customer Shop Detail
      final detailFinder = find.byType(CustomerShopDetailScreen);
      expect(detailFinder, findsOneWidget);

      final detailState = GoRouterState.of(
        tester.element(detailFinder),
      );

      expect(
        detailState.uri.toString(),
        equals('/customer/shop/shop_6885ada9ddab'),
      );
      expect(
        detailState.pathParameters['shopId'],
        equals('shop_6885ada9ddab'),
      );

      // Verify that the detail screen displays Laxmi Beauty Parlour's shop information
      expect(find.text('Laxmi beauty parlour'), findsWidgets);
      expect(find.text('ashok vihar phase 2 gurgaon'), findsOneWidget);
      expect(find.text('Location & Address'), findsOneWidget);

      // Tap the primary "View Services & Book" action
      final viewServicesFinder = find.text('View Services & Book');
      await tester.ensureVisible(viewServicesFinder);
      await tester.tap(viewServicesFinder);
      await tester.pumpAndSettle();

      // Verify ShopServicesModal opened
      expect(find.byType(ShopServicesModal), findsOneWidget);

      // Verify both active services for Laxmi beauty parlour are displayed in modal
      expect(find.text('Fruit Facial & Clean-up'), findsOneWidget);
      expect(find.text('Eyebrow Threading & Upper Lip'), findsOneWidget);
      expect(find.text('₹650'), findsOneWidget);
      expect(find.text('₹100'), findsWidgets);
      expect(find.text('45 mins'), findsOneWidget);
      expect(find.text('15 mins'), findsOneWidget);

      // Verify unrelated services from other shops are filtered out
      expect(find.text('Men Haircut Deluxe'), findsNothing);
    });

    testWidgets('Selected shop ID is retained into Customer Cart and booking modal from shop services', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final s1 = ExploreServiceItem.fromSupabase(
        {
          'id': 'srv_08c81f744ff0',
          'shop_id': 'shop_6885ada9ddab',
          'name': 'Fruit Facial & Clean-up',
          'category': 'Beauty Parlour',
          'price_paise': 65000,
          'duration_minutes': 45,
        },
        shopName: 'Laxmi beauty parlour',
      );

      final laxmiShop = ExploreShopItem.fromSupabase(
        {
          'id': 'shop_6885ada9ddab',
          'name': 'Laxmi beauty parlour',
          'address': 'ashok vihar phase 2 gurgaon',
          'rating': '4.8',
        },
        [s1],
      );

      final catalog = CustomerCatalog(
        shops: [laxmiShop],
        services: [s1],
        isMockData: false,
      );

      final repo = _FakeCatalogRepository(() => catalog);
      late ProviderContainer container;

      final router = GoRouter(
        initialLocation: '/customer/explore?shopId=shop_6885ada9ddab',
        routes: [
          GoRoute(
            path: '/customer/explore',
            builder: (context, state) => CustomerExploreScreen(
              initialShopId: state.uri.queryParameters['shopId'],
            ),
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            customerCatalogRepositoryProvider.overrideWithValue(repo),
          ],
          child: Consumer(
            builder: (context, ref, _) {
              container = ProviderScope.containerOf(context);
              return MaterialApp.router(
                theme: AppTheme.lightTheme,
                routerConfig: router,
              );
            },
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Find the service action button and tap it
      final bookAction = find.text('Book Service');
      expect(bookAction, findsOneWidget);
      await tester.tap(bookAction);
      await tester.pumpAndSettle();

      // Verify ShopServicesModal opened
      expect(find.byType(ShopServicesModal), findsOneWidget);

      // Verify cart contains real shop ID and service item
      final cart = container.read(customerCartProvider);
      expect(cart.shopId, equals('shop_6885ada9ddab'));
      expect(cart.shopName, equals('Laxmi beauty parlour'));
      expect(cart.itemCount, equals(1));
      expect(cart.items.first.serviceId, equals('srv_08c81f744ff0'));
      expect(cart.grossServiceValueFormatted, equals('₹650'));
    });

    testWidgets('Shop with no active services displays graceful empty message', (tester) async {
      const emptyShop = ExploreShopItem(
        id: 'shop_empty_123',
        name: 'Empty Boutique',
        address: 'Sector 14, Gurgaon',
        rating: '4.5',
        group: 'Clothing',
        categories: ['Boutique'],
        availability: 'Open',
        queueInfo: 'Available',
      );

      const catalog = CustomerCatalog(
        shops: [emptyShop],
        services: [],
        isMockData: false,
      );

      final repo = _FakeCatalogRepository(() => catalog);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            customerCatalogRepositoryProvider.overrideWithValue(repo),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const CustomerExploreScreen(initialShopId: 'shop_empty_123'),
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('Shop: Empty Boutique'), findsOneWidget);
      expect(find.text('No active services currently available for this shop.'), findsOneWidget);
      expect(find.text('Empty Boutique'), findsWidgets);
    });

    testWidgets('Clearing the shop filter pill on Explore restores full catalogue', (tester) async {
      final s1 = ExploreServiceItem.fromSupabase(
        {
          'id': 'srv_08c81f744ff0',
          'shop_id': 'shop_6885ada9ddab',
          'name': 'Fruit Facial & Clean-up',
          'category': 'Beauty Parlour',
          'price_paise': 65000,
          'duration_minutes': 45,
        },
        shopName: 'Laxmi beauty parlour',
      );

      const sOther = ExploreServiceItem(
        id: 'srv_other_1',
        shopId: 'shop_other',
        name: 'Express Clean',
        shopName: 'Speedy Wash',
        category: 'Car & Bike Washing',
        group: 'Auto Care',
        duration: '15 mins',
        price: '₹150',
        pricePaise: 15000,
        durationMinutes: 15,
        queueState: 'Available',
        serviceMode: ServiceMode.queue,
        icon: Icons.local_car_wash_outlined,
      );

      final laxmiShop = ExploreShopItem.fromSupabase(
        {
          'id': 'shop_6885ada9ddab',
          'name': 'Laxmi beauty parlour',
          'address': 'ashok vihar phase 2 gurgaon',
          'rating': '4.8',
        },
        [s1],
      );

      const otherShop = ExploreShopItem(
        id: 'shop_other',
        name: 'Speedy Wash',
        address: 'Sector 29, Gurgaon',
        rating: '4.6',
        group: 'Auto Care',
        categories: ['Car & Bike Washing'],
        availability: 'Open',
        queueInfo: 'Available',
      );

      final catalog = CustomerCatalog(
        shops: [laxmiShop, otherShop],
        services: [s1, sOther],
        isMockData: false,
      );

      final repo = _FakeCatalogRepository(() => catalog);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            customerCatalogRepositoryProvider.overrideWithValue(repo),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const CustomerExploreScreen(initialShopId: 'shop_6885ada9ddab'),
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('Shop: Laxmi beauty parlour'), findsOneWidget);
      expect(find.text('Speedy Wash'), findsNothing);

      // Tap close icon on shop filter pill
      final closeFinder = find.byIcon(Icons.close);
      expect(closeFinder, findsOneWidget);
      await tester.tap(closeFinder);
      await tester.pumpAndSettle();

      // Full catalogue restored
      expect(find.text('Shop: Laxmi beauty parlour'), findsNothing);
      expect(find.text('Speedy Wash'), findsWidgets);
      expect(find.text('Express Clean'), findsOneWidget);
    });
  });

  group('Customer Catalog Repository Selection Tests', () {
    test('customerCatalogRepositoryProvider returns MockCustomerCatalogRepository when uninitialized', () {
      final container = ProviderContainer(
        overrides: [
          isSupabaseInitializedProvider.overrideWithValue(false),
          supabaseClientProvider.overrideWithValue(null),
        ],
      );
      addTearDown(container.dispose);

      final repo = container.read(customerCatalogRepositoryProvider);
      expect(repo, isA<MockCustomerCatalogRepository>());
    });

    test('customerCatalogRepositoryProvider returns SupabaseCustomerCatalogRepository when initialized with client', () {
      final fakeClient = _FakeSupabaseClient();
      final container = ProviderContainer(
        overrides: [
          isSupabaseInitializedProvider.overrideWithValue(true),
          supabaseClientProvider.overrideWithValue(fakeClient),
        ],
      );
      addTearDown(container.dispose);

      final repo = container.read(customerCatalogRepositoryProvider);
      expect(repo, isA<SupabaseCustomerCatalogRepository>());
    });

    test('SupabaseCustomerCatalogRepository throws ServerFailure on timeout without hanging', () async {
      final hangingClient = _HangingCatalogSupabaseClient();
      final repo = SupabaseCustomerCatalogRepository(
        hangingClient,
        requestTimeout: const Duration(milliseconds: 40),
      );

      expect(
        () => repo.getCatalog(),
        throwsA(
          isA<ServerFailure>().having(
            (f) => f.message,
            'message',
            contains('Connection timed out while loading shop catalog'),
          ),
        ),
      );
    });

    test('SupabaseCustomerCatalogRepository wraps network errors in ServerFailure without swallowing', () async {
      final errorClient = _ErrorCatalogSupabaseClient();
      final repo = SupabaseCustomerCatalogRepository(errorClient);

      expect(
        () => repo.getCatalog(),
        throwsA(
          isA<ServerFailure>().having(
            (f) => f.message,
            'message',
            contains('Failed to load shop catalog from server'),
          ),
        ),
      );
    });

    test('supabaseConnectionStatusProvider resolves unconfigured immediately when uninitialized', () async {
      final container = ProviderContainer(
        overrides: [
          isSupabaseInitializedProvider.overrideWithValue(false),
        ],
      );
      addTearDown(container.dispose);

      final status = await container.read(supabaseConnectionStatusProvider.future);
      expect(status, equals(SupabaseConnectionStatus.unconfigured));
    });

    group('CustomerHomeScreen — Location Header & Address Selector Tests', () {
      testWidgets('Location header renders active default address and never hardcoded Indiranagar', (tester) async {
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
              home: const CustomerHomeScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Default demo customer (Jerry) has Home in Gurugram
        expect(find.text('Home • Gurugram'), findsOneWidget);
        expect(find.text('Indiranagar, Bengaluru'), findsNothing);
        expect(find.text('Find nearby shops and book your turn.'), findsOneWidget);
      });

      testWidgets('Location header renders Select Location when customer has no saved addresses', (tester) async {
        final container = ProviderContainer(
          overrides: [
            isSupabaseInitializedProvider.overrideWithValue(false),
            supabaseClientProvider.overrideWithValue(null),
            customerAddressesProvider.overrideWith(() => _EmptyAddressesNotifier()),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: const CustomerHomeScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Select Location'), findsOneWidget);
        expect(find.text('Indiranagar, Bengaluru'), findsNothing);
      });

      testWidgets('Location header dynamically updates when default address changes', (tester) async {
        final dynamicNotifier = _DynamicAddressesNotifier([
          CustomerAddress(
            id: 'addr-1',
            label: 'Home',
            type: AddressLabelType.home,
            recipientName: 'Jerry',
            recipientPhone: '+91 98765 00001',
            addressLine1: 'Block A, DLF Phase 1',
            city: 'Gurugram',
            state: 'Haryana',
            postalCode: '122002',
            isDefault: true,
            createdAt: DateTime.now(),
          ),
          CustomerAddress(
            id: 'addr-2',
            label: 'Work',
            type: AddressLabelType.work,
            recipientName: 'Jerry',
            recipientPhone: '+91 98765 00001',
            addressLine1: 'Cyber Hub',
            city: 'Delhi',
            state: 'Delhi',
            postalCode: '110001',
            isDefault: false,
            createdAt: DateTime.now(),
          ),
        ]);

        final container = ProviderContainer(
          overrides: [
            isSupabaseInitializedProvider.overrideWithValue(false),
            supabaseClientProvider.overrideWithValue(null),
            customerAddressesProvider.overrideWith(() => dynamicNotifier),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: const CustomerHomeScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Home • Gurugram'), findsOneWidget);
        expect(find.text('Work • Delhi'), findsNothing);

        // Change default to Work
        dynamicNotifier.switchDefault('addr-2');
        await tester.pumpAndSettle();

        expect(find.text('Work • Delhi'), findsOneWidget);
        expect(find.text('Home • Gurugram'), findsNothing);
      });

      testWidgets('Tapping location selector navigates to /customer/profile/addresses', (tester) async {
        final router = GoRouter(
          initialLocation: '/customer/home',
          routes: [
            GoRoute(
              path: '/customer/home',
              builder: (context, state) => const CustomerHomeScreen(),
            ),
            GoRoute(
              path: '/customer/profile/addresses',
              builder: (context, state) => const Scaffold(body: Text('Customer Addresses Screen Mock')),
            ),
          ],
        );

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp.router(
              theme: AppTheme.lightTheme,
              routerConfig: router,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Tap location selector
        await tester.tap(find.text('Home • Gurugram'));
        await tester.pumpAndSettle();

        expect(find.text('Customer Addresses Screen Mock'), findsOneWidget);
      });
    });

    group('CustomerHomeScreen — Location Loading & Error Tests', () {
      testWidgets('Location header renders Loading location... while addresses are loading', (tester) async {
        final container = ProviderContainer(
          overrides: [
            isSupabaseInitializedProvider.overrideWithValue(false),
            supabaseClientProvider.overrideWithValue(null),
            customerAddressesProvider.overrideWith(() => _LoadingAddressesNotifier()),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: const CustomerHomeScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Loading location...'), findsOneWidget);
        expect(find.text('Select Location'), findsNothing);
      });

      testWidgets('Location header renders Location unavailable when address fetch fails with error', (tester) async {
        final container = ProviderContainer(
          overrides: [
            isSupabaseInitializedProvider.overrideWithValue(false),
            supabaseClientProvider.overrideWithValue(null),
            customerAddressesProvider.overrideWith(() => _ErrorAddressesNotifier()),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: const CustomerHomeScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Location unavailable'), findsOneWidget);
        expect(find.text('Select Location'), findsNothing);
      });
    });

    group('CustomerHomeScreen — Active Turn Card Tests', () {
      testWidgets('Cancelled and completed bookings never appear as an Active Turn', (tester) async {
        final now = DateTime.now();
        final cancelledBooking = ShopBooking(
          id: 'bk-cancelled',
          token: '#Q-88',
          shopName: 'Urban Gents Barber',
          customerName: 'Jerry',
          customerPhone: '+91 98765 00001',
          serviceName: 'Haircut',
          serviceDurationMinutes: 30,
          stylistName: 'Rahul',
          scheduledTime: now.add(const Duration(hours: 1)),
          bookingStatus: BookingLifecycleStatus.cancelled,
          queueStatus: QueueLifecycleStatus.waiting,
          originalPricePaise: 35000,
          finalPricePaise: 35000,
        );
        final completedBooking = ShopBooking(
          id: 'bk-completed',
          token: '#Q-89',
          shopName: 'Urban Gents Barber',
          customerName: 'Jerry',
          customerPhone: '+91 98765 00001',
          serviceName: 'Beard Trim',
          serviceDurationMinutes: 15,
          stylistName: 'Rahul',
          scheduledTime: now.subtract(const Duration(hours: 1)),
          bookingStatus: BookingLifecycleStatus.completed,
          queueStatus: QueueLifecycleStatus.inService,
          originalPricePaise: 30000,
          finalPricePaise: 30000,
        );

        final container = ProviderContainer(
          overrides: [
            isSupabaseInitializedProvider.overrideWithValue(false),
            supabaseClientProvider.overrideWithValue(null),
            customerBookingsProvider.overrideWith(() => _TestBookingsNotifier([cancelledBooking, completedBooking])),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: const CustomerHomeScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('ACTIVE TURN'), findsNothing);
        expect(find.text('#Q-88'), findsNothing);
        expect(find.text('#Q-89'), findsNothing);
      });

      testWidgets('An eligible in-service booking displays its actual token and shop name', (tester) async {
        final now = DateTime.now();
        final inServiceBooking = ShopBooking(
          id: 'bk-inservice',
          token: '#Q-42',
          shopId: 'shop_6885ada9ddab',
          shopName: 'Laxmi beauty parlour',
          customerName: 'Jerry',
          customerPhone: '+91 98765 00001',
          serviceName: 'Hair Cut & Styling',
          serviceDurationMinutes: 30,
          stylistName: 'Priya',
          scheduledTime: now,
          bookingStatus: BookingLifecycleStatus.confirmed,
          queueStatus: QueueLifecycleStatus.inService,
          originalPricePaise: 40000,
          finalPricePaise: 40000,
        );

        final container = ProviderContainer(
          overrides: [
            isSupabaseInitializedProvider.overrideWithValue(false),
            supabaseClientProvider.overrideWithValue(null),
            customerBookingsProvider.overrideWith(() => _TestBookingsNotifier([inServiceBooking])),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: const CustomerHomeScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('ACTIVE TURN'), findsOneWidget);
        expect(find.text('#Q-42'), findsOneWidget);
        expect(find.text('Laxmi beauty parlour'), findsWidgets);
        expect(find.text('Serving Now'), findsOneWidget);
        expect(find.text('In Service'), findsOneWidget);
        expect(find.text('Hair Cut & Styling'), findsOneWidget);
        expect(find.text('~30 mins'), findsOneWidget);
      });

      testWidgets('An unauthenticated customer does not see the Active Turn card', (tester) async {
        final now = DateTime.now();
        final activeBooking = ShopBooking(
          id: 'bk-guest-active',
          token: '#Q-10',
          shopName: 'Urban Gents Barber',
          customerName: 'Guest',
          customerPhone: '+91 98765 00000',
          serviceName: 'Haircut',
          serviceDurationMinutes: 25,
          stylistName: 'Rahul',
          scheduledTime: now,
          bookingStatus: BookingLifecycleStatus.confirmed,
          queueStatus: QueueLifecycleStatus.inService,
          originalPricePaise: 35000,
          finalPricePaise: 35000,
        );

        const guestAuth = AuthState(
          role: UserRole.customer,
          userName: 'Guest',
          shopName: '',
          isAuthenticated: false,
        );

        final container = ProviderContainer(
          overrides: [
            isSupabaseInitializedProvider.overrideWithValue(false),
            supabaseClientProvider.overrideWithValue(null),
            authControllerProvider.overrideWith(() => _TestAuthController(guestAuth)),
            customerBookingsProvider.overrideWith(() => _TestBookingsNotifier([activeBooking])),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: const CustomerHomeScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('ACTIVE TURN'), findsNothing);
        expect(find.text('#Q-10'), findsNothing);
      });

      testWidgets('A real authenticated session does not display mock booking data', (tester) async {
        final now = DateTime.now();
        final mockBooking = ShopBooking(
          id: 'conf-1',
          token: '#Q-14',
          shopName: 'Urban Gents Barber',
          customerName: 'Jerry',
          customerPhone: '+91 98765 00001',
          serviceName: 'Haircut',
          serviceDurationMinutes: 30,
          stylistName: 'Rahul',
          scheduledTime: now,
          bookingStatus: BookingLifecycleStatus.confirmed,
          queueStatus: QueueLifecycleStatus.inService,
          originalPricePaise: 35000,
          finalPricePaise: 35000,
          isMockData: true,
        );

        const realAuth = AuthState(
          role: UserRole.customer,
          userName: 'Rajan',
          shopName: '',
          isAuthenticated: true,
          userId: 'real-user-uuid-9988',
          email: 'rajan@example.com',
          phone: '+91 98765 43210',
        );

        final container = ProviderContainer(
          overrides: [
            isSupabaseInitializedProvider.overrideWithValue(false),
            supabaseClientProvider.overrideWithValue(null),
            authControllerProvider.overrideWith(() => _TestAuthController(realAuth)),
            customerBookingsProvider.overrideWith(() => _TestBookingsNotifier([mockBooking])),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: const CustomerHomeScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('ACTIVE TURN'), findsNothing);
        expect(find.text('#Q-14'), findsNothing);
      });

      testWidgets('An in-service booking takes priority over a waiting booking', (tester) async {
        final now = DateTime.now();
        final waitingBooking = ShopBooking(
          id: 'bk-waiting',
          token: '#Q-15',
          shopName: 'Urban Gents Barber',
          customerName: 'Jerry',
          customerPhone: '+91 98765 00001',
          serviceName: 'Waiting Cut',
          serviceDurationMinutes: 20,
          stylistName: 'Amit',
          scheduledTime: now.subtract(const Duration(minutes: 10)),
          checkInTime: now.subtract(const Duration(minutes: 10)),
          bookingStatus: BookingLifecycleStatus.confirmed,
          queueStatus: QueueLifecycleStatus.waiting,
          originalPricePaise: 30000,
          finalPricePaise: 30000,
        );
        final inServiceBooking = ShopBooking(
          id: 'bk-serving',
          token: '#Q-77',
          shopName: 'Laxmi beauty parlour',
          customerName: 'Jerry',
          customerPhone: '+91 98765 00001',
          serviceName: 'Serving Style',
          serviceDurationMinutes: 45,
          stylistName: 'Priya',
          scheduledTime: now.add(const Duration(minutes: 10)),
          bookingStatus: BookingLifecycleStatus.confirmed,
          queueStatus: QueueLifecycleStatus.inService,
          originalPricePaise: 55000,
          finalPricePaise: 55000,
        );

        final container = ProviderContainer(
          overrides: [
            isSupabaseInitializedProvider.overrideWithValue(false),
            supabaseClientProvider.overrideWithValue(null),
            customerBookingsProvider.overrideWith(() => _TestBookingsNotifier([waitingBooking, inServiceBooking])),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: const CustomerHomeScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('ACTIVE TURN'), findsOneWidget);
        expect(find.text('#Q-77'), findsOneWidget);
        expect(find.text('Serving Now'), findsOneWidget);
        expect(find.text('#Q-15'), findsNothing);
      });
    });

    group('GlamBrandHeader — Compact Brand & Tagline Tests', () {
      testWidgets('Compact brand header renders GlamQ and approved tagline when showTagline is true', (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: Scaffold(
              appBar: PreferredSize(
                preferredSize: const Size.fromHeight(kToolbarHeight),
                child: AppBar(
                  title: const GlamBrandHeader(isCompact: true, showTagline: true),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(GlamBrandHeader), findsOneWidget);
        expect(find.text('—'), findsOneWidget);
        expect(find.text(AppConstants.appTagline), findsOneWidget);
      });

      testWidgets('Compact brand header renders only GlamQ when showTagline is false', (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: Scaffold(
              appBar: PreferredSize(
                preferredSize: const Size.fromHeight(kToolbarHeight),
                child: AppBar(
                  title: const GlamBrandHeader(isCompact: true, showTagline: false),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(GlamBrandHeader), findsOneWidget);
        expect(find.text('—'), findsNothing);
        expect(find.text(AppConstants.appTagline), findsNothing);
      });
    });
  });
}

class _EmptyAddressesNotifier extends CustomerAddressesNotifier {
  @override
  List<CustomerAddress> build() => const [];
}

class _DynamicAddressesNotifier extends CustomerAddressesNotifier {
  final List<CustomerAddress> initial;
  _DynamicAddressesNotifier(this.initial);

  @override
  List<CustomerAddress> build() => initial;

  void switchDefault(String id) {
    state = state.map((a) => a.copyWith(isDefault: a.id == id)).toList();
  }
}

class _FakeSupabaseClient extends Fake implements SupabaseClient {}

class _HangingTransformBuilder<T> extends Fake implements PostgrestTransformBuilder<T>, Future<T> {
  final Completer<T> _completer = Completer<T>();

  @override
  PostgrestTransformBuilder<T> order(String column, {bool ascending = false, bool nullsFirst = false, String? referencedTable}) {
    return this;
  }

  @override
  Future<R> then<R>(FutureOr<R> Function(T value) onValue, {Function? onError}) {
    return _completer.future.then(onValue, onError: onError);
  }

  @override
  Future<T> timeout(Duration timeLimit, {FutureOr<T> Function()? onTimeout}) {
    return _completer.future.timeout(timeLimit, onTimeout: onTimeout);
  }
}

class _HangingFilterBuilder<T> extends Fake implements PostgrestFilterBuilder<T>, Future<T> {
  final _HangingTransformBuilder<T> _transform = _HangingTransformBuilder<T>();

  @override
  PostgrestFilterBuilder<T> eq(String column, Object value) => this;

  @override
  PostgrestTransformBuilder<T> order(String column, {bool ascending = false, bool nullsFirst = false, String? referencedTable}) {
    return _transform;
  }

  @override
  Future<R> then<R>(FutureOr<R> Function(T value) onValue, {Function? onError}) {
    return _transform.then(onValue, onError: onError);
  }

  @override
  Future<T> timeout(Duration timeLimit, {FutureOr<T> Function()? onTimeout}) {
    return _transform.timeout(timeLimit, onTimeout: onTimeout);
  }
}

class _HangingQueryBuilder extends Fake implements SupabaseQueryBuilder {
  @override
  PostgrestFilterBuilder<List<Map<String, dynamic>>> select([String columns = '*']) {
    return _HangingFilterBuilder<List<Map<String, dynamic>>>();
  }
}

class _HangingCatalogSupabaseClient extends Fake implements SupabaseClient {
  @override
  SupabaseQueryBuilder from(String table) {
    return _HangingQueryBuilder();
  }
}

class _ErrorFilterBuilder<T> extends Fake implements PostgrestFilterBuilder<T>, Future<T> {
  @override
  PostgrestFilterBuilder<T> eq(String column, Object value) => this;

  @override
  PostgrestTransformBuilder<T> order(String column, {bool ascending = false, bool nullsFirst = false, String? referencedTable}) {
    throw Exception('SocketException: Connection refused to 127.0.0.1:54321');
  }

  @override
  Future<R> then<R>(FutureOr<R> Function(T value) onValue, {Function? onError}) {
    throw Exception('SocketException: Connection refused to 127.0.0.1:54321');
  }
}

class _ErrorQueryBuilder extends Fake implements SupabaseQueryBuilder {
  @override
  PostgrestFilterBuilder<List<Map<String, dynamic>>> select([String columns = '*']) {
    return _ErrorFilterBuilder<List<Map<String, dynamic>>>();
  }
}

class _ErrorCatalogSupabaseClient extends Fake implements SupabaseClient {
  @override
  SupabaseQueryBuilder from(String table) {
    return _ErrorQueryBuilder();
  }
}

class _LoadingAddressesNotifier extends CustomerAddressesNotifier {
  @override
  List<CustomerAddress> build() => const [];

  @override
  bool get isLoading => true;
}

class _ErrorAddressesNotifier extends CustomerAddressesNotifier {
  @override
  List<CustomerAddress> build() => const [];

  @override
  String? get errorMessage => 'Failed to reach address service';
}

class _TestAuthController extends AuthController {
  final AuthState _state;
  _TestAuthController(this._state);

  @override
  AuthState build() => _state;
}

class _TestBookingsNotifier extends CustomerBookingsNotifier {
  final List<ShopBooking> _bookings;
  _TestBookingsNotifier(this._bookings);

  @override
  Future<List<ShopBooking>> build() async => _bookings;
}

