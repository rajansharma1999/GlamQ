import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/services/supabase_service.dart';
import '../../data/repositories/mock_customer_catalog_repository.dart';
import '../../data/repositories/supabase_customer_catalog_repository.dart';
import '../../domain/models/customer_catalog.dart';
import '../../domain/repositories/customer_catalog_repository.dart';

/// Riverpod provider for [CustomerCatalogRepository].
///
/// Seamlessly supplies [SupabaseCustomerCatalogRepository] when Supabase credentials are valid
/// and active, and falls back gracefully to [MockCustomerCatalogRepository] in offline and test environments.
final customerCatalogRepositoryProvider = Provider<CustomerCatalogRepository>((ref) {
  final isInitialized = ref.watch(isSupabaseInitializedProvider);
  final client = ref.watch(supabaseClientProvider);

  if (isInitialized && client != null) {
    return SupabaseCustomerCatalogRepository(client);
  }

  return const MockCustomerCatalogRepository();
});

/// Riverpod FutureProvider for loading and caching the [CustomerCatalog].
///
/// Shared across Customer Home and Explore screens to eliminate duplicate network queries.
final customerCatalogProvider = FutureProvider<CustomerCatalog>((ref) async {
  final repository = ref.watch(customerCatalogRepositoryProvider);
  return repository.getCatalog();
});
