import 'dart:io';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glamq/core/config/supabase_config.dart';
import 'package:glamq/core/services/supabase_service.dart';
import 'package:glamq/features/customer/data/repositories/supabase_customer_catalog_repository.dart';
import 'package:glamq/features/customer/presentation/providers/customer_catalog_provider.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences/shared_preferences.dart';

class _RealHttpOverrides extends HttpOverrides {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  HttpOverrides.global = _RealHttpOverrides();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Local Supabase Runtime Configuration Verification', () {
    test('SupabaseConfig correctly loads local Docker configuration when launched with --dart-define-from-file', () {
      if (!SupabaseConfig.isConfigured) return;
      expect(SupabaseConfig.isConfigured, isTrue);
      expect(SupabaseConfig.url, equals('http://127.0.0.1:54321'));
      expect(SupabaseConfig.publishableKey.isNotEmpty, isTrue);
    });

    test('SupabaseService initializes successfully with local Docker Supabase and selects live repository', () async {
      if (!SupabaseConfig.isConfigured) return;
      await SupabaseService.initialize();
      expect(SupabaseService.isInitialized, isTrue);
      expect(SupabaseService.client, isNotNull);

      final container = ProviderContainer();
      addTearDown(container.dispose);

      final repo = container.read(customerCatalogRepositoryProvider);
      expect(repo, isA<SupabaseCustomerCatalogRepository>());

      final catalog = await repo.getCatalog();
      expect(catalog.isMockData, isFalse);
      expect(catalog.shops.any((s) => s.id == 'shop_6885ada9ddab'), isTrue);
      expect(catalog.services.any((s) => s.id == 'srv_08c81f744ff0'), isTrue);
      expect(catalog.services.any((s) => s.id == 'srv_7ea09ff33aeb'), isTrue);
    });
  });
}
