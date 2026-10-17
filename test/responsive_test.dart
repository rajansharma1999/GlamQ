import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glamq/app/app.dart';
import 'package:glamq/app/router.dart';

void main() {
  const viewports = [
    Size(360, 640),
    Size(390, 844),
    Size(430, 932),
    Size(768, 1024),
    Size(1440, 900),
  ];

  for (final size in viewports) {
    testWidgets('Verify GlamQ Customer UI renders without overflow at ${size.width.toInt()}x${size.height.toInt()}', (WidgetTester tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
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
      await tester.pump(const Duration(milliseconds: 300));

      // 1. Verify Home Screen at this viewport
      expect(tester.takeException(), isNull);
      expect(find.text('Find nearby shops and book your turn.'), findsOneWidget);
      expect(find.text('Urban Gents Barber'), findsWidgets);
      expect(find.text('#Q-14'), findsOneWidget);

      // 2. Navigate to Explore Screen
      final container = ProviderScope.containerOf(appContext);
      container.read(routerProvider).go('/customer/explore');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Explore Services & Shops'), findsOneWidget);

      // 3. Navigate to Bookings Screen
      container.read(routerProvider).go('/customer/bookings');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('My Bookings'), findsOneWidget);
      expect(find.text('Active Turn'), findsOneWidget);

      // 4. Navigate to Profile Screen
      container.read(routerProvider).go('/customer/profile');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Profile'), findsWidgets);
      expect(find.text('Saved Shops'), findsOneWidget);

      // 5. Navigate to Reusable Category Group Screen (Hair & Skin)
      container.read(routerProvider).go('/customer/category-group/hair-skin');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Hair & Skin'), findsWidgets);
      expect(find.text('Select Category'), findsOneWidget);

      // 6. Navigate to Reusable Category Group Screen (Auto Care)
      container.read(routerProvider).go('/customer/category-group/auto-care');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Auto Care'), findsWidgets);
      expect(find.text('Car & Bike Washing'), findsOneWidget);

      // 7. Navigate to Reusable Service Selection Screen (Car & Bike Servicing)
      container.read(routerProvider).go('/customer/category-group/auto-care/category/car-bike-servicing');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Car & Bike Servicing'), findsWidgets);
      expect(find.text('Choose a service'), findsOneWidget);
      expect(find.text('Oil Change'), findsOneWidget);

      // 8. Navigate to SPA Service Selection Screen
      container.read(routerProvider).go('/customer/category-group/spa');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('SPA'), findsWidgets);
      expect(find.text('Choose a SPA Service'), findsOneWidget);
      expect(find.text('Full Body Massage'), findsOneWidget);

      // 9. Navigate to Clothing Service Selection Screen
      container.read(routerProvider).go('/customer/category-group/clothing/category/boutique');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Boutique'), findsWidgets);
      expect(find.text('Alterations'), findsOneWidget);
    });
  }
}
