import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glamq/app/router.dart';
import 'package:glamq/app/theme/app_theme.dart';
import 'package:glamq/features/customer/domain/models/customer_catalog.dart';
import 'package:glamq/features/customer/domain/repositories/customer_catalog_repository.dart';
import 'package:glamq/features/customer/presentation/providers/customer_catalog_provider.dart';
import 'package:glamq/features/customer/presentation/screens/customer_explore_screen.dart';
import 'package:glamq/features/customer/presentation/screens/customer_home_screen.dart';
import 'package:glamq/features/customer/presentation/screens/customer_shop_detail_screen.dart';
import 'package:glamq/features/customer/presentation/widgets/shop_services_modal.dart';
import 'package:go_router/go_router.dart';

class _MockCatalogRepo extends CustomerCatalogRepository {
  final CustomerCatalog catalog;

  _MockCatalogRepo(this.catalog);

  @override
  Future<CustomerCatalog> getCatalog() async => catalog;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final sampleShop = ExploreShopItem(
    id: 'shop-real-01',
    name: 'Crown Salon & Barber',
    address: '124, 100ft Road, Indiranagar, Bengaluru',
    rating: '4.9',
    group: 'Hair & Skin',
    categories: const ['Salon', 'Barber'],
    availability: 'Open • Accepting Appointments',
    queueInfo: '2 in queue · ~15 min',
    servicesOffered: const ['Haircut', 'Beard Trim'],
    startingPrice: '₹200',
    duration: '30 mins',
    serves: 'Women & Men',
    hasRealRating: true,
    description: 'Premier grooming lounge offering haircuts, styling, and beard treatments.',
    amenities: const ['Air Conditioned', 'High-Speed WiFi', 'Instant Queue'],
    operatingHours: '09:00 AM – 08:30 PM (Daily)',
  );

  final sampleServices = [
    const ExploreServiceItem(
      id: 'srv-1',
      shopId: 'shop-real-01',
      name: 'Executive Haircut',
      shopName: 'Crown Salon & Barber',
      category: 'Salon',
      group: 'Hair & Skin',
      duration: '30 mins',
      price: '₹350',
      pricePaise: 35000,
      durationMinutes: 30,
      queueState: 'Available',
      serviceMode: ServiceMode.service,
      icon: Icons.content_cut,
      description: 'Precision haircut with wash and styling.',
    ),
  ];

  Widget buildTestApp({
    required Widget child,
    CustomerCatalog? catalog,
  }) {
    final effectiveCatalog = catalog ??
        CustomerCatalog(
          shops: [sampleShop],
          services: sampleServices,
          isMockData: false,
        );

    return ProviderScope(
      overrides: [
        customerCatalogRepositoryProvider
            .overrideWithValue(_MockCatalogRepo(effectiveCatalog)),
        customerCatalogProvider
            .overrideWith((ref) => Future.value(effectiveCatalog)),
      ],
      child: MaterialApp(
        theme: AppTheme.lightTheme,
        home: child,
      ),
    );
  }

  group('Customer Shop Detail Screen — Widget & Flow Tests', () {
    testWidgets('1. Displays correct shop identity, categories, and clientele', (tester) async {
      await tester.pumpWidget(
        buildTestApp(
          child: CustomerShopDetailScreen(
            shopId: sampleShop.effectiveId,
            initialShop: sampleShop,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Crown Salon & Barber'), findsWidgets);
      expect(find.text('Salon • Barber'), findsOneWidget);
      expect(find.text('Open • Accepting Appointments'), findsOneWidget);
      expect(find.text('Serves: Women & Men'), findsOneWidget);
      expect(find.text('4.9'), findsOneWidget);
    });

    testWidgets('2. Displays full address, copy button, and open in maps button', (tester) async {
      Uri? capturedMapUri;
      String? capturedClipboardText;

      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (MethodCall methodCall) async {
          if (methodCall.method == 'Clipboard.setData') {
            final args = methodCall.arguments as Map?;
            capturedClipboardText = args?['text'] as String?;
            return null;
          }
          return null;
        },
      );
      addTearDown(() {
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        );
      });

      await tester.pumpWidget(
        buildTestApp(
          child: CustomerShopDetailScreen(
            shopId: sampleShop.effectiveId,
            initialShop: sampleShop,
            launchUrlHandler: (uri) async {
              capturedMapUri = uri;
              return true;
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('124, 100ft Road, Indiranagar, Bengaluru'), findsOneWidget);
      expect(find.text('Copy Address'), findsOneWidget);
      expect(find.text('Open in Maps'), findsOneWidget);

      // Tap Copy Address
      final copyAddressFinder = find.text('Copy Address');
      await tester.ensureVisible(copyAddressFinder);
      await tester.pumpAndSettle();
      await tester.tap(copyAddressFinder);
      await tester.pumpAndSettle();

      expect(capturedClipboardText, equals(sampleShop.address));
      expect(find.text('Address copied to clipboard!'), findsOneWidget);

      // Dismiss clipboard snackbar and ensure Open in Maps is visible
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();

      // Tap Open in Maps
      final openInMapsFinder = find.text('Open in Maps');
      await tester.ensureVisible(openInMapsFinder);
      await tester.pumpAndSettle();
      await tester.tap(openInMapsFinder);
      await tester.pumpAndSettle();

      expect(capturedMapUri, isNotNull);
      expect(
        capturedMapUri.toString(),
        equals(
          'https://www.google.com/maps/search/?api=1&query=124%2C%20100ft%20Road%2C%20Indiranagar%2C%20Bengaluru',
        ),
      );
    });

    testWidgets('3. Handles map launch failure gracefully and copies address instead', (tester) async {
      await tester.pumpWidget(
        buildTestApp(
          child: CustomerShopDetailScreen(
            shopId: sampleShop.effectiveId,
            initialShop: sampleShop,
            launchUrlHandler: (uri) async => false, // Fails to launch external app
          ),
        ),
      );
      await tester.pumpAndSettle();

      final openInMapsFinder = find.text('Open in Maps');
      await tester.ensureVisible(openInMapsFinder);
      await tester.pumpAndSettle();
      await tester.tap(openInMapsFinder);
      await tester.pumpAndSettle();

      expect(
        find.text('Could not open map application. Address copied to clipboard instead.'),
        findsOneWidget,
      );
    });

    testWidgets('4. Empty address shows concise empty state and does not show Open in Maps', (tester) async {
      final noAddressShop = ExploreShopItem(
        id: 'shop-no-addr',
        name: 'Digital Salon',
        address: '', // Empty address
        rating: '4.8',
        group: 'Hair & Skin',
        categories: const ['Salon'],
        availability: 'Open',
        queueInfo: 'Available',
      );

      await tester.pumpWidget(
        buildTestApp(
          catalog: CustomerCatalog(
            shops: [noAddressShop],
            services: const [],
            isMockData: false,
          ),
          child: CustomerShopDetailScreen(
            shopId: noAddressShop.effectiveId,
            initialShop: noAddressShop,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('No physical address currently provided for this shop.'),
        findsOneWidget,
      );
      expect(find.text('Open in Maps'), findsNothing);
      expect(find.text('Copy Address'), findsNothing);
    });

    testWidgets('5. Live unrated shop does not display fake 4.8 rating badge', (tester) async {
      final unratedShop = ExploreShopItem(
        id: 'shop-unrated',
        name: 'New Modern Salon',
        address: 'MG Road, Bangalore',
        rating: '4.8', // Fallback value from database row
        hasRealRating: false, // Not verified in DB
        group: 'Hair & Skin',
        categories: const ['Salon'],
        availability: 'Open',
        queueInfo: 'Available',
      );

      await tester.pumpWidget(
        buildTestApp(
          catalog: CustomerCatalog(
            shops: [unratedShop],
            services: const [],
            isMockData: false, // Live session
          ),
          child: CustomerShopDetailScreen(
            shopId: unratedShop.effectiveId,
            initialShop: unratedShop,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verified 4.8 must NOT be shown as verified rating
      expect(find.text('New on GlamQ'), findsOneWidget);
    });

    testWidgets('6. Verified reviews section displays authentic empty state', (tester) async {
      await tester.pumpWidget(
        buildTestApp(
          child: CustomerShopDetailScreen(
            shopId: sampleShop.effectiveId,
            initialShop: sampleShop,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Customer Reviews'), findsOneWidget);
      expect(find.text('No Verified Customer Reviews Yet'), findsOneWidget);
      expect(
        find.text(
          'Customer reviews and ratings will appear here once completed appointments are verified for this business. GlamQ only publishes authentic feedback from verified customer visits.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('7. Hides fabricated about text, amenities, photos, and hours in live mode when unsupplied', (tester) async {
      final bareShop = ExploreShopItem(
        id: 'shop-bare',
        name: 'Minimal Salon',
        address: 'Indiranagar, Bangalore',
        rating: '4.8',
        group: 'Hair & Skin',
        categories: const ['Salon'],
        availability: 'Open',
        queueInfo: 'Available',
        description: null,
        amenities: null,
        operatingHours: null,
        photos: null,
      );

      await tester.pumpWidget(
        buildTestApp(
          catalog: CustomerCatalog(
            shops: [bareShop],
            services: const [],
            isMockData: false,
          ),
          child: CustomerShopDetailScreen(
            shopId: bareShop.effectiveId,
            initialShop: bareShop,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Does not synthesize fake bio
      expect(
        find.text('No storefront bio has been provided by this partner salon yet.'),
        findsOneWidget,
      );

      // Does not display fake amenities
      expect(find.text('Air Conditioned'), findsNothing);
      expect(find.text('High-Speed WiFi'), findsNothing);
      expect(find.text('Complimentary Coffee'), findsNothing);

      // Does not display fake photo placeholders
      expect(find.text('Store Front'), findsNothing);
      expect(find.text('Styling Stations'), findsNothing);

      // Displays brand identity
      expect(find.text('Your Time. Your Turn.'), findsOneWidget);
    });

    testWidgets('8. Displays real about text, amenities, and hours when provided', (tester) async {
      await tester.pumpWidget(
        buildTestApp(
          child: CustomerShopDetailScreen(
            shopId: sampleShop.effectiveId,
            initialShop: sampleShop,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Premier grooming lounge offering haircuts, styling, and beard treatments.'),
        findsOneWidget,
      );
      expect(find.text('Air Conditioned'), findsOneWidget);
      expect(find.text('High-Speed WiFi'), findsOneWidget);
      expect(find.text('Instant Queue'), findsOneWidget);
      expect(find.text('Weekly Operating Hours'), findsOneWidget);
      expect(
        find.text('09:00 AM – 08:30 PM (Daily)'),
        findsOneWidget,
      );
    });

    testWidgets('9. "View Services & Book" opens the existing ShopServicesModal for the correct shop', (tester) async {
      await tester.pumpWidget(
        buildTestApp(
          child: CustomerShopDetailScreen(
            shopId: sampleShop.effectiveId,
            initialShop: sampleShop,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final bookButton = find.text('View Services & Book');
      expect(bookButton, findsOneWidget);

      await tester.tap(bookButton);
      await tester.pumpAndSettle();

      // Confirms existing ShopServicesModal is mounted
      expect(find.byType(ShopServicesModal), findsOneWidget);
      expect(find.text('Executive Haircut'), findsOneWidget);
    });

    testWidgets('10. Safe handling of invalid / missing shop ID', (tester) async {
      await tester.pumpWidget(
        buildTestApp(
          child: const CustomerShopDetailScreen(
            shopId: 'non-existent-shop-id',
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Shop Not Found'), findsOneWidget);
      expect(find.text('Back to Explore'), findsOneWidget);
    });

    testWidgets('11. Responsive layout adapts cleanly on mobile and desktop without overflow', (tester) async {
      // Mobile screen size
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        buildTestApp(
          child: CustomerShopDetailScreen(
            shopId: sampleShop.effectiveId,
            initialShop: sampleShop,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Crown Salon & Barber'), findsWidgets);

      // Desktop/tablet screen size
      tester.view.physicalSize = const Size(1200, 900);
      await tester.pumpWidget(
        buildTestApp(
          child: CustomerShopDetailScreen(
            shopId: sampleShop.effectiveId,
            initialShop: sampleShop,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Crown Salon & Barber'), findsWidgets);
    });

    testWidgets('12. ExploreScreen "View Shop" navigates to CustomerShopDetailScreen', (tester) async {
      final router = GoRouter(
        initialLocation: '/explore',
        routes: [
          GoRoute(
            path: '/explore',
            builder: (context, state) => const CustomerExploreScreen(),
          ),
          GoRoute(
            path: AppRoutes.customerShopDetail,
            builder: (context, state) {
              final sId = state.pathParameters['shopId'] ?? '';
              final sExtra = state.extra as ExploreShopItem?;
              return CustomerShopDetailScreen(
                shopId: sId,
                initialShop: sExtra,
              );
            },
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            customerCatalogRepositoryProvider
                .overrideWithValue(_MockCatalogRepo(CustomerCatalog(
              shops: [sampleShop],
              services: sampleServices,
              isMockData: false,
            ))),
            customerCatalogProvider.overrideWith((ref) => Future.value(CustomerCatalog(
              shops: [sampleShop],
              services: sampleServices,
              isMockData: false,
            ))),
          ],
          child: MaterialApp.router(
            routerConfig: router,
            theme: AppTheme.lightTheme,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final viewShopButton = find.text('View Shop');
      expect(viewShopButton, findsOneWidget);

      await tester.ensureVisible(viewShopButton);
      await tester.pumpAndSettle();
      await tester.tap(viewShopButton);
      await tester.pumpAndSettle();

      // Navigated to CustomerShopDetailScreen
      expect(find.byType(CustomerShopDetailScreen), findsOneWidget);
      expect(find.text('Location & Address'), findsOneWidget);
    });
  });
}

