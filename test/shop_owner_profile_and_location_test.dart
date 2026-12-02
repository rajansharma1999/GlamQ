import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glamq/app/theme/app_theme.dart';
import 'package:glamq/features/auth/presentation/controllers/auth_controller.dart';
import 'package:glamq/features/shop_owner/presentation/providers/shop_owner_provider.dart';
import 'package:glamq/features/shop_owner/presentation/screens/shop_owner_profile_screen.dart';

class _MockShopOwnerNotifier extends ShopOwnerNotifier {
  final ShopOwnerState _initial;
  _MockShopOwnerNotifier(this._initial);
  @override
  ShopOwnerState build() => _initial;
}

void main() {
  group('Part B — Shop Owner Profile, Location, Amenities & Reviews Suite', () {
    testWidgets('1. Displays storefront identity, about section, and representative amenities in demo mode', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final container = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(() => AuthController()),
        ],
      );
      addTearDown(container.dispose);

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

      // Storefront identity
      expect(find.text('Urban Gents Barber'), findsOneWidget);
      expect(find.text('Demo Storefront (Mock)'), findsOneWidget);
      expect(find.text('4.8 (142 Demo)'), findsOneWidget);

      // About salon narrative with demo preview label
      expect(find.text('About the Salon & Amenities (Demo Preview)'), findsOneWidget);
      expect(
        find.textContaining("Urban Gents Barber is Indiranagar's premier grooming lounge"),
        findsOneWidget,
      );

      // Representative Amenities chips
      expect(find.text('Representative Amenities (Demo Preview)'), findsOneWidget);
      expect(find.text('Air Conditioned'), findsOneWidget);
      expect(find.text('High-Speed WiFi'), findsOneWidget);
      expect(find.text('Card & UPI Accepted'), findsOneWidget);
      expect(find.text('Sanitized Stations'), findsOneWidget);
      expect(find.text('Complimentary Coffee'), findsOneWidget);
      expect(find.text('Instant Online Queue'), findsOneWidget);
    });

    testWidgets('2. Displays location, landmark, and handles copy address and view directions in demo mode', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final container = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(() => AuthController()),
        ],
      );
      addTearDown(container.dispose);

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

      // Location section labeled as demo preview
      expect(find.text('Location & Map Directions (Demo Preview)'), findsOneWidget);
      expect(find.textContaining('124, 100ft Road, Indiranagar'), findsWidgets);
      expect(find.textContaining('Landmark: Near Metro Pillar 84, Opposite Coffee House, 100ft Road (Demo Preview)'), findsOneWidget);
      expect(find.textContaining('Representative Coordinates (Demo Preview)'), findsOneWidget);

      // Copy Address button
      final copyBtn = find.text('Copy Address');
      expect(copyBtn, findsOneWidget);
      await tester.tap(copyBtn);
      await tester.pump();
      expect(find.text('Address copied to clipboard!'), findsOneWidget);

      // View Directions modal
      final directionsBtn = find.text('View Directions');
      expect(directionsBtn, findsOneWidget);
      await tester.tap(directionsBtn);
      await tester.pumpAndSettle();

      expect(find.text('Storefront Location & Directions (Demo Preview)'), findsOneWidget);
      expect(find.text('Metro Access (Demo Preview)'), findsOneWidget);
      expect(find.textContaining('Indiranagar Metro Station'), findsOneWidget);
      expect(find.text('Parking Facility (Demo Preview)'), findsOneWidget);

      // Close directions modal
      final closeBtn = find.text('Close Directions');
      expect(closeBtn, findsOneWidget);
      await tester.tap(closeBtn);
      await tester.pumpAndSettle();
      expect(find.text('Storefront Location & Directions (Demo Preview)'), findsNothing);
    });

    testWidgets('3. Displays reputation score, rating breakdown, and customer reviews modal with demo labels', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final container = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(() => AuthController()),
        ],
      );
      addTearDown(container.dispose);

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

      // Ratings section with demo badge
      expect(find.text('Ratings & Customer Reviews (Demo Preview)'), findsOneWidget);
      expect(find.text('142 Reviews (Demo)'), findsOneWidget);
      expect(find.text('Cleanliness & Hygiene'), findsOneWidget);
      expect(find.text('Stylist Skill'), findsOneWidget);
      expect(find.text('Punctuality & Queue'), findsOneWidget);
      expect(find.text('Value for Money'), findsOneWidget);

      // Open reviews modal
      final reviewsBtn = find.text('Read Customer Reviews (142 Demo)');
      expect(reviewsBtn, findsOneWidget);
      await tester.tap(reviewsBtn);
      await tester.pumpAndSettle();

      // Check reviews in bottom sheet with demo preview indicator
      expect(find.text('Customer Reviews (142 Demo Preview)'), findsOneWidget);
      expect(find.text('4.8 / 5.0 (Demo)'), findsOneWidget);
      expect(find.text('Priya Sharma [Demo]'), findsOneWidget);
      expect(find.text('Arjun Das [Demo]'), findsOneWidget);
      expect(find.text('Vikram Mehta [Demo]'), findsOneWidget);
      expect(find.text('Sneha Reddy [Demo]'), findsOneWidget);
      expect(find.textContaining('Ramesh and Rahul are true artists!'), findsOneWidget);
    });

    testWidgets('4. Displays live storefront details truthfully when connected to live shop', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final liveState = ShopOwnerState(
        bookings: const [],
        staffMembers: const [],
        serviceConfigs: const [],
        blockedSlots: const [],
        platformFeePaise: 800,
        isMockData: false,
        activeShopId: 'shop-live-101',
        activeShopName: 'Luxe Grooming Studio',
        activeShopAddress: 'Plot 45, Koramangala 5th Block, Bengaluru',
        activeShopRating: '4.9',
        timezone: 'Asia/Kolkata',
        timezoneConfirmed: true,
      );

      final container = ProviderContainer(
        overrides: [
          shopOwnerProvider.overrideWith(() => _MockShopOwnerNotifier(liveState)),
          authControllerProvider.overrideWith(() => AuthController()),
        ],
      );
      addTearDown(container.dispose);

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

      // Verified database-backed identity
      expect(find.text('Luxe Grooming Studio'), findsWidgets);
      expect(find.text('Live Storefront'), findsOneWidget);
      expect(find.text('4.9'), findsWidgets);
      expect(find.text('142 Reviews (Demo)'), findsNothing);
      expect(find.textContaining('Plot 45, Koramangala 5th Block'), findsWidgets);
      expect(find.textContaining('Luxe Grooming Studio is a verified GlamQ partner salon'), findsOneWidget);

      // Honest directions: no fake landmark or coordinates
      expect(find.textContaining('Near Metro Pillar 84'), findsNothing);
      expect(find.textContaining('12.9784° N'), findsNothing);
      expect(find.text('Verified database-backed address for this salon.'), findsOneWidget);

      // Honest reviews: coming soon state, no fake sub-rating breakdown
      expect(find.text('Verified Reviews Coming Soon'), findsOneWidget);
      expect(find.text('Cleanliness & Hygiene'), findsNothing);
      expect(find.text('Stylist Skill'), findsNothing);
      expect(find.text('Customer Reviews (0 Verified)'), findsOneWidget);

      // Open reviews modal in live mode: shows empty state, NO fictional named testimonials!
      await tester.tap(find.text('Customer Reviews (0 Verified)'));
      await tester.pumpAndSettle();

      expect(find.text('No Verified Customer Reviews Yet'), findsOneWidget);
      expect(find.text('Priya Sharma [Demo]'), findsNothing);
      expect(find.text('Priya Sharma'), findsNothing);
      expect(find.text('Arjun Das'), findsNothing);
      expect(find.text('Vikram Mehta'), findsNothing);
      expect(find.text('Sneha Reddy'), findsNothing);
    });
  });
}
