import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glamq/app/app.dart';
import 'package:glamq/app/router.dart';
import 'package:glamq/core/config/supabase_config.dart';
import 'package:glamq/core/services/supabase_service.dart';
import 'package:glamq/features/auth/presentation/controllers/auth_controller.dart';
import 'package:glamq/shared/widgets/glam_button.dart';
import 'package:glamq/shared/widgets/glam_card.dart';
import 'package:glamq/shared/widgets/glam_status_chip.dart';

void main() {
  testWidgets('GlamQ customer home displays exact category order: Hair & Skin, SPA, Clothing, Auto Care', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const ProviderScope(
        child: GlamQApp(),
      ),
    );

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    // Verify Customer Shell bottom navigation destinations
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Explore'), findsOneWidget);
    expect(find.text('Bookings'), findsOneWidget);
    expect(find.text('Profile'), findsOneWidget);

    // Verify supporting phrase, search field, & 4 prominent category group cards on Home screen
    expect(find.text('Find nearby shops and book your turn.'), findsOneWidget);
    expect(find.text('Search shops, services, or areas'), findsOneWidget);
    expect(find.text('What do you need today?'), findsOneWidget);

    // 1. Verify existence of all 4 active category group cards
    expect(find.text('Hair & Skin'), findsOneWidget);
    expect(find.text('SPA'), findsOneWidget);
    expect(find.text('Clothing'), findsOneWidget);
    expect(find.text('Auto Care'), findsOneWidget);

    // 2. Verify exact vertical order on homepage:
    // Hair & Skin -> SPA -> Clothing -> Auto Care
    final hairSkinPos = tester.getTopLeft(find.text('Hair & Skin')).dy;
    final spaPos = tester.getTopLeft(find.text('SPA')).dy;
    final clothingPos = tester.getTopLeft(find.text('Clothing')).dy;
    final autoCarePos = tester.getTopLeft(find.text('Auto Care')).dy;

    expect(hairSkinPos < spaPos, isTrue, reason: 'Hair & Skin must appear above SPA');
    expect(spaPos < clothingPos, isTrue, reason: 'SPA must appear directly below Hair & Skin and above Clothing');
    expect(clothingPos < autoCarePos, isTrue, reason: 'Clothing must appear above Auto Care');

    // 3. Verify category subtitles
    expect(find.text('Salon • Barber • Beauty Parlour'), findsOneWidget);
    expect(find.text('Massage, relaxation & wellness'), findsOneWidget);
    expect(find.text('Boutique • Dry Cleaner'), findsOneWidget);
    expect(find.text('Wash • Service • Repair • Modify'), findsOneWidget);

    // 4. Verify inactive categories are completely absent
    expect(find.text('Grocery'), findsNothing);
    expect(find.text('Daily Needs'), findsNothing);
    expect(find.text('Mobile Repair'), findsNothing);
    expect(find.text('Showroom'), findsNothing);

    // Verify active turn tracking card
    expect(find.text('#Q-14'), findsOneWidget);
    expect(find.text('Urban Gents Barber'), findsWidgets);
  });

  testWidgets('Customer journey: Home -> SPA -> Service Selection -> Full Body Massage -> Explore with Back Navigation', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const ProviderScope(
        child: GlamQApp(),
      ),
    );

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    // 1. Home -> Tap 'SPA' category card
    expect(find.text('SPA'), findsOneWidget);
    expect(find.text('Massage, relaxation & wellness'), findsOneWidget);
    await tester.tap(find.text('SPA'));
    await tester.pumpAndSettle();

    // 2. Verify SPA Service Selection screen heading, subtitle, explanation and Starting from labels
    expect(find.text('Choose a SPA Service'), findsOneWidget);
    expect(find.text('Find nearby spas offering the treatment you need'), findsWidgets);
    expect(
      find.text('Select a treatment below to view nearby spas offering it with pricing and available appointment slots.'),
      findsOneWidget,
    );
    expect(find.text('Starting from'), findsWidgets);

    // 3. Verify all eight SPA service definitions render correctly
    expect(find.text('Full Body Massage'), findsOneWidget);
    expect(find.text('Deep Tissue Massage'), findsOneWidget);
    expect(find.text('Aromatherapy Massage'), findsOneWidget);
    expect(find.text('Ayurvedic Massage'), findsOneWidget);
    expect(find.text('Hot Stone Massage'), findsOneWidget);
    expect(find.text('Head & Neck Massage'), findsOneWidget);
    expect(find.text('Foot Massage'), findsOneWidget);
    expect(find.text('Couple Massage'), findsOneWidget);

    // 4. Tap 'Full Body Massage' to navigate to filtered Explore
    await tester.tap(find.text('Full Body Massage'));
    await tester.pumpAndSettle();

    // 5. Explore screen displays filtered context
    expect(find.text('Explore Services & Shops'), findsOneWidget);
    expect(find.text('Service: Full Body Massage'), findsOneWidget);
    expect(find.text('Lotus Wellness Spa'), findsWidgets);
    expect(find.text('Book Appointment'), findsWidgets);

    // Verify provider card displays provider-configured clientele and therapist preference
    expect(find.text('Serves: Women & Men'), findsWidgets);
    expect(find.text('Therapist preference available (male/female)'), findsWidgets);

    // Verify non-offering SPA providers are excluded when Full Body Massage is selected
    expect(find.text('The Urban Oasis Spa'), findsNothing);
    expect(find.text('Serenity Ayurvedic Spa'), findsNothing);

    // 6. Verify SPA filters do NOT display Auto Care services or shops
    expect(find.text('Oil Change'), findsNothing);
    expect(find.text('Speedy Auto Care'), findsNothing);
    expect(find.text('Washing'), findsNothing);
    expect(find.text('Modification'), findsNothing);
    expect(find.text('Grocery'), findsNothing);

    // 7. Verify back navigation: Explore -> SPA Service Selection -> Home
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.text('Choose a SPA Service'), findsOneWidget);

    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.text('What do you need today?'), findsOneWidget);
    expect(find.text('SPA'), findsOneWidget);
  });

  testWidgets('Direct SPA Explore deep link and query state preservation without Auto Care contamination', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    late BuildContext appContext;

    await tester.pumpWidget(
      ProviderScope(
        child: Builder(
          builder: (context) {
            appContext = context;
            return const GlamQApp();
          },
        ),
      ),
    );

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    final container = ProviderScope.containerOf(appContext);

    // Deep link to /customer/explore with SPA category and service query
    container.read(routerProvider).go('/customer/explore?category=SPA&service=Aromatherapy%20Massage');
    await tester.pumpAndSettle();

    // Verify service filter pill is preserved
    expect(find.text('Service: Aromatherapy Massage'), findsOneWidget);
    expect(find.text('The Urban Oasis Spa'), findsWidgets);
    expect(find.text('Book Appointment'), findsWidgets);

    // Verify Lotus and Serenity are not shown when Aromatherapy Massage is selected
    expect(find.text('Lotus Wellness Spa'), findsNothing);
    expect(find.text('Serenity Ayurvedic Spa'), findsNothing);

    // Verify SPA sub-chips are displayed and Auto Care chips are absent
    expect(find.text('All SPA'), findsOneWidget);
    expect(find.text('Aromatherapy'), findsOneWidget);
    expect(find.text('Deep Tissue'), findsOneWidget);
    expect(find.text('All Auto Care'), findsNothing);
    expect(find.text('Washing'), findsNothing);
    expect(find.text('Servicing'), findsNothing);

    // Tap 'All SPA' filter chip to clear selected treatment
    await tester.tap(find.widgetWithText(FilterChip, 'All SPA'));
    await tester.pumpAndSettle();

    // Verify service pill is cleared and all 3 SPA providers are restored
    expect(find.text('Service: Aromatherapy Massage'), findsNothing);
    expect(find.text('The Urban Oasis Spa'), findsWidgets);
    expect(find.text('Lotus Wellness Spa'), findsWidgets);
    expect(find.text('Serenity Ayurvedic Spa'), findsWidgets);
  });

  testWidgets('Customer taps category group card to open reusable category screen and navigates to service selection', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const ProviderScope(
        child: GlamQApp(),
      ),
    );

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    // Tap 'Hair & Skin' group card
    await tester.tap(find.text('Hair & Skin'));
    await tester.pumpAndSettle();

    // Verify reusable category screen displays child categories
    expect(find.text('Select Category'), findsOneWidget);
    expect(find.text('Choose what you need to find nearby shops'), findsOneWidget);
    expect(find.text('Salon'), findsOneWidget);
    expect(find.text('Barber'), findsOneWidget);
    expect(find.text('Beauty Parlour'), findsOneWidget);

    // Tap child category 'Barber' to open Service Selection screen
    await tester.tap(find.text('Barber'));
    await tester.pumpAndSettle();

    // Verify Service Selection screen displays services
    expect(find.text('Choose a service'), findsOneWidget);
    expect(find.text('Select what you need'), findsOneWidget);
    expect(find.text('Men\'s Haircut'), findsOneWidget);
    expect(find.text('Beard Trim'), findsOneWidget);
    expect(find.text('Haircut & Beard'), findsOneWidget);
    expect(find.text('Shaving'), findsOneWidget);
    expect(find.text('Hair Styling'), findsOneWidget);

    // Tap 'Beard Trim' to navigate to filtered Explore
    await tester.tap(find.text('Beard Trim'));
    await tester.pumpAndSettle();

    // Verify Explore screen opened with filtered service
    expect(find.text('Explore Services & Shops'), findsOneWidget);
    expect(find.text('Service: Beard Trim'), findsOneWidget);
    expect(find.text('Grocery'), findsNothing);
  });

  testWidgets('Customer journey: Home -> Auto Care -> Car & Bike Servicing -> Service Selection -> Oil Change -> Explore', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const ProviderScope(
        child: GlamQApp(),
      ),
    );

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    // 1. Home -> Tap 'Auto Care' group card
    await tester.tap(find.text('Auto Care'));
    await tester.pumpAndSettle();

    // 2. Auto Care displays 4 categories
    expect(find.text('Auto Care'), findsWidgets);
    expect(find.text('Wash • Service • Repair • Modify'), findsOneWidget);
    expect(find.text('Select Category'), findsOneWidget);
    expect(find.text('Choose what you need to find nearby shops'), findsOneWidget);
    expect(find.text('Car & Bike Washing'), findsOneWidget);
    expect(find.text('Car & Bike Servicing'), findsOneWidget);
    expect(find.text('Car & Bike Repairing'), findsOneWidget);
    expect(find.text('Car & Bike Modification'), findsOneWidget);

    // 3. Tap 'Car & Bike Servicing' to open Service Selection screen
    await tester.tap(find.text('Car & Bike Servicing'));
    await tester.pumpAndSettle();

    // 4. Car & Bike Servicing displays services
    expect(find.text('Choose a service'), findsOneWidget);
    expect(find.text('Select what you need'), findsOneWidget);
    expect(find.text('Oil Change'), findsOneWidget);
    expect(find.text('Full Vehicle Service'), findsOneWidget);
    expect(find.text('AC Service'), findsOneWidget);
    expect(find.text('Brake Inspection'), findsOneWidget);
    expect(find.text('General Inspection'), findsOneWidget);

    // 5. Tap 'Oil Change' to explore
    await tester.tap(find.text('Oil Change'));
    await tester.pumpAndSettle();

    // 6. Explore screen displays filtered context and service card
    expect(find.text('Explore Services & Shops'), findsOneWidget);
    expect(find.text('Service: Oil Change'), findsOneWidget);
    expect(find.text('Speedy Auto Care'), findsWidgets);
    expect(find.text('Next bay slot: 4:30 PM today'), findsOneWidget);
    expect(find.text('Book Service'), findsOneWidget);

    // Verify top-level filters are rendered in correct order (All, Hair & Skin, SPA, Clothing, Auto Care)
    expect(find.text('All'), findsOneWidget);
    expect(find.text('Hair & Skin'), findsOneWidget);
    expect(find.text('SPA'), findsWidgets);
    expect(find.text('Clothing'), findsOneWidget);
    expect(find.text('Auto Care'), findsWidgets);

    // Verify child filter chips with short labels
    expect(find.text('All Auto Care'), findsOneWidget);
    expect(find.text('Washing'), findsOneWidget);
    expect(find.text('Servicing'), findsOneWidget);
    expect(find.text('Repairing'), findsOneWidget);
    expect(find.text('Modification'), findsOneWidget);
  });

  testWidgets('Service selection screen renders all services for all child categories', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    late BuildContext appContext;

    await tester.pumpWidget(
      ProviderScope(
        child: Builder(
          builder: (context) {
            appContext = context;
            return const GlamQApp();
          },
        ),
      ),
    );

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    final container = ProviderScope.containerOf(appContext);

    // Test 1: Car & Bike Washing
    container.read(routerProvider).go('/customer/category-group/auto-care/category/car-bike-washing');
    await tester.pumpAndSettle();
    expect(find.text('Car & Bike Washing'), findsWidgets);
    expect(find.text('Exterior Wash'), findsOneWidget);
    expect(find.text('Foam Wash'), findsOneWidget);
    expect(find.text('Wash & Vacuum'), findsOneWidget);
    expect(find.text('Interior Cleaning'), findsOneWidget);
    expect(find.text('Full Detailing'), findsOneWidget);

    // Test 2: Car & Bike Repairing
    container.read(routerProvider).go('/customer/category-group/auto-care/category/car-bike-repairing');
    await tester.pumpAndSettle();
    expect(find.text('Car & Bike Repairing'), findsWidgets);
    expect(find.text('Engine Diagnostics'), findsOneWidget);
    expect(find.text('Brake Repair'), findsOneWidget);
    expect(find.text('Battery & Electrical Check'), findsOneWidget);
    expect(find.text('Puncture Repair'), findsOneWidget);
    expect(find.text('General Repair Inspection'), findsOneWidget);

    // Test 3: Car & Bike Modification
    container.read(routerProvider).go('/customer/category-group/auto-care/category/car-bike-modification');
    await tester.pumpAndSettle();
    expect(find.text('Car & Bike Modification'), findsWidgets);
    expect(find.text('Custom Wrap'), findsOneWidget);
    expect(find.text('Styling Consultation'), findsOneWidget);
    expect(find.text('Accessories Installation'), findsOneWidget);
    expect(find.text('Performance Upgrade Consultation'), findsOneWidget);
    expect(find.text('Custom Modification Consultation'), findsOneWidget);

    // Test 4: Salon
    container.read(routerProvider).go('/customer/category-group/hair-skin/category/salon');
    await tester.pumpAndSettle();
    expect(find.text('Salon'), findsWidgets);
    expect(find.text('Haircut & Styling'), findsOneWidget);
    expect(find.text('Hair Wash'), findsOneWidget);
    expect(find.text('Hair Colour'), findsOneWidget);
    expect(find.text('Hair Spa'), findsOneWidget);
    expect(find.text('Facial'), findsOneWidget);
    expect(find.text('Hair Treatment'), findsOneWidget);

    // Test 5: Beauty Parlour
    container.read(routerProvider).go('/customer/category-group/hair-skin/category/beauty-parlour');
    await tester.pumpAndSettle();
    expect(find.text('Beauty Parlour'), findsWidgets);
    expect(find.text('Threading'), findsOneWidget);
    expect(find.text('Waxing'), findsOneWidget);
    expect(find.text('Manicure'), findsOneWidget);
    expect(find.text('Pedicure'), findsOneWidget);
    expect(find.text('Makeup'), findsOneWidget);

    // Test 6: Boutique
    container.read(routerProvider).go('/customer/category-group/clothing/category/boutique');
    await tester.pumpAndSettle();
    expect(find.text('Boutique'), findsWidgets);
    expect(find.text('Alterations'), findsOneWidget);
    expect(find.text('Custom Stitching'), findsOneWidget);
    expect(find.text('Blouse Stitching'), findsOneWidget);
    expect(find.text('Fitting Appointment'), findsOneWidget);
    expect(find.text('Consultation'), findsOneWidget);

    // Test 7: Dry Cleaner
    container.read(routerProvider).go('/customer/category-group/clothing/category/dry-cleaner');
    await tester.pumpAndSettle();
    expect(find.text('Dry Cleaner'), findsWidgets);
    expect(find.text('Dry Cleaning'), findsOneWidget);
    expect(find.text('Wash & Iron'), findsOneWidget);
    expect(find.text('Steam Ironing'), findsOneWidget);
    expect(find.text('Express Cleaning'), findsOneWidget);
    expect(find.text('Delicate Garment Care'), findsOneWidget);
  });

  testWidgets('Explore URL states and child category selection preserve filter rows with short labels', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    late BuildContext appContext;

    await tester.pumpWidget(
      ProviderScope(
        child: Builder(
          builder: (context) {
            appContext = context;
            return const GlamQApp();
          },
        ),
      ),
    );

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    final container = ProviderScope.containerOf(appContext);

    // 1. Test /customer/explore (All selected, no child filters row)
    container.read(routerProvider).go('/customer/explore');
    await tester.pumpAndSettle();
    expect(find.text('All'), findsOneWidget);
    expect(find.widgetWithText(FilterChip, 'SPA'), findsOneWidget);
    expect(find.widgetWithText(FilterChip, 'Auto Care'), findsOneWidget);
    expect(find.text('All Auto Care'), findsNothing);

    // 2. Test /customer/explore?category=Auto%20Care (Auto Care selected, All Auto Care active)
    container.read(routerProvider).go('/customer/explore?category=Auto%20Care');
    await tester.pumpAndSettle();
    expect(find.text('All Auto Care'), findsOneWidget);
    expect(find.text('Washing'), findsOneWidget);
    expect(find.text('Modification'), findsOneWidget);

    // 3. Test /customer/explore?category=Car%20%26%20Bike%20Modification
    container.read(routerProvider).go('/customer/explore?category=Car%20%26%20Bike%20Modification');
    await tester.pumpAndSettle();

    // Verify filter rows are NOT hidden: Top row present
    expect(find.text('All'), findsOneWidget);
    expect(find.text('Hair & Skin'), findsOneWidget);
    expect(find.text('SPA'), findsWidgets);
    expect(find.text('Clothing'), findsOneWidget);
    expect(find.text('Auto Care'), findsWidgets);

    // Second row present with short labels
    expect(find.text('All Auto Care'), findsOneWidget);
    expect(find.text('Washing'), findsOneWidget);
    expect(find.text('Servicing'), findsOneWidget);
    expect(find.text('Repairing'), findsOneWidget);
    expect(find.text('Modification'), findsOneWidget);

    // Verify service card for modification is rendered
    expect(find.text('Custom Wrap'), findsOneWidget);
    expect(find.text('Book Consultation'), findsWidgets);

    // 4. Tap 'All Auto Care' to switch filter without hiding rows
    await tester.tap(find.text('All Auto Care'));
    await tester.pumpAndSettle();
    expect(find.text('All Auto Care'), findsOneWidget);
    expect(find.text('Modification'), findsOneWidget);
    expect(find.text('Foam Wash'), findsOneWidget);
  });

  testWidgets('Customer shell navigates across bottom navigation tabs', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const ProviderScope(
        child: GlamQApp(),
      ),
    );

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    // Navigate to Explore
    await tester.tap(find.text('Explore'));
    await tester.pumpAndSettle();
    expect(find.text('Explore Services & Shops'), findsOneWidget);

    // Navigate to Bookings
    await tester.tap(find.text('Bookings'));
    await tester.pumpAndSettle();
    expect(find.text('My Bookings'), findsOneWidget);

    // Navigate to Profile (Jerry)
    await tester.tap(find.text('Profile'));
    await tester.pumpAndSettle();
    expect(find.text('Jerry'), findsOneWidget);
    expect(find.text('Saved Shops'), findsOneWidget);
  });

  testWidgets('Shop Owner shell renders dashboard and navigation destinations', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    late BuildContext appContext;

    await tester.pumpWidget(
      ProviderScope(
        child: Builder(
          builder: (context) {
            appContext = context;
            return const GlamQApp();
          },
        ),
      ),
    );

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    // Authenticate as Shop Owner and navigate to Shop Owner Dashboard route
    final container = ProviderScope.containerOf(appContext);
    await container.read(authControllerProvider.notifier).loginAsShopOwner();
    container.read(routerProvider).go('/shop-owner/dashboard');
    await tester.pumpAndSettle();

    // Verify Shop Owner 5 navigation tabs
    expect(find.text('Dashboard'), findsOneWidget);
    expect(find.text('Slots'), findsOneWidget);
    expect(find.text('Earnings'), findsOneWidget);
    expect(find.text('Shop'), findsOneWidget);

    // Verify shop dashboard metrics & next customer
    expect(find.text('Next in Queue'), findsOneWidget);
    expect(find.text('Jerry'), findsOneWidget);
  });

  testWidgets('Admin shell renders overview and navigation destinations', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    late BuildContext appContext;

    await tester.pumpWidget(
      ProviderScope(
        child: Builder(
          builder: (context) {
            appContext = context;
            return const GlamQApp();
          },
        ),
      ),
    );

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    // Authenticate as Admin and navigate to Admin Dashboard route
    final container = ProviderScope.containerOf(appContext);
    await container.read(authControllerProvider.notifier).loginAsAdmin();
    container.read(routerProvider).go('/admin/dashboard');
    await tester.pumpAndSettle();

    // Verify Admin navigation destinations
    expect(find.text('Overview'), findsOneWidget);
    expect(find.text('Approvals'), findsOneWidget);
    expect(find.text('Users'), findsOneWidget);
    expect(find.text('Analytics'), findsOneWidget);

    // Verify admin metrics
    expect(find.text('Platform Overview'), findsOneWidget);
    expect(find.text('Active Shops'), findsOneWidget);
  });

  testWidgets('GlamPrimaryButton renders and triggers callback', (WidgetTester tester) async {
    bool wasTapped = false;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: GlamPrimaryButton(
            label: 'Book a Service',
            onPressed: () {
              wasTapped = true;
            },
          ),
        ),
      ),
    );

    expect(find.text('Book a Service'), findsOneWidget);
    await tester.tap(find.byType(GlamPrimaryButton));
    expect(wasTapped, isTrue);
  });

  testWidgets('GlamStatusChip renders label and icon correctly', (WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: GlamStatusChip(
            label: 'In Queue',
            variant: GlamStatusVariant.warning,
            icon: Icons.hourglass_top,
          ),
        ),
      ),
    );

    expect(find.text('In Queue'), findsOneWidget);
    expect(find.byIcon(Icons.hourglass_top), findsOneWidget);
  });

  testWidgets('Full width layout validation: category and service cards fill available width', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1200, 1800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const ProviderScope(
        child: GlamQApp(),
      ),
    );

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    // Category cards on home screen should fill container width
    final hairSkinCardFinder = find.ancestor(
      of: find.text('Hair & Skin'),
      matching: find.byType(GlamCard),
    );
    expect(hairSkinCardFinder, findsOneWidget);

    final cardSize = tester.getSize(hairSkinCardFinder);
    // Container maxWidth is 1040, horizontal padding is 16 on each side = 1040 - 32 = 1008
    expect(cardSize.width, equals(1008.0));
  });

  test('SupabaseConfig defaults to unconfigured safely in test environment', () {
    expect(SupabaseConfig.isConfigured, isFalse);
    expect(SupabaseService.isInitialized, isFalse);
    expect(SupabaseService.client, isNull);
  });

  test('SupabaseService.initialize completes gracefully without throwing when unconfigured', () async {
    await expectLater(SupabaseService.initialize(), completes);
  });
}
