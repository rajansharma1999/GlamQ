import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/errors/failure.dart';
import '../../../../core/services/supabase_service.dart';
import '../../../../core/utils/logger.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';
import '../../data/repositories/mock_customer_catalog_repository.dart';
import '../../data/repositories/supabase_customer_saved_shops_repository.dart';
import '../../domain/models/customer_catalog.dart';
import '../../domain/repositories/customer_saved_shops_repository.dart';

/// Provider for [CustomerSavedShopsRepository].
final customerSavedShopsRepositoryProvider = Provider<CustomerSavedShopsRepository?>((ref) {
  final isInitialized = ref.watch(isSupabaseInitializedProvider);
  final client = ref.watch(supabaseClientProvider);

  if (isInitialized && client != null) {
    return SupabaseCustomerSavedShopsRepository(client);
  }
  return null;
});

/// StateNotifier managing saved / favorite shops for the customer.
///
/// Supports real Supabase cloud persistence when connected as well as
/// zero-dependency offline mock mode for demo testing.
class CustomerSavedShopsNotifier extends Notifier<List<ExploreShopItem>> {
  bool _isLoading = false;
  String? _errorMessage;
  int _requestId = 0;
  String? _loadingCustomerId;
  Future<void>? _loadingFuture;

  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;

  @override
  List<ExploreShopItem> build() {
    _requestId++;
    _loadingCustomerId = null;
    _loadingFuture = null;
    _isLoading = false;
    _errorMessage = null;

    final auth = ref.watch(authControllerProvider);
    final repo = ref.watch(customerSavedShopsRepositoryProvider);

    // In default mock demo session, prepopulate with 2 curated favorites for Jerry
    if (auth.isDefaultCustomerDemo) {
      final defaultShops = MockCustomerCatalogRepository.defaultMockShops;
      return [
        if (defaultShops.length > 2) defaultShops[2], // Urban Gents Barber
        if (defaultShops.length > 3) defaultShops[3], // Glow & Go Salon
      ];
    }

    // When logged in with real Supabase session, load from database asynchronously
    if (auth.isAuthenticated && auth.userId != null && repo != null && !auth.isMockSession) {
      final targetUserId = auth.userId!;
      Future.microtask(() {
        if (ref.read(authControllerProvider).userId == targetUserId) {
          loadSavedShops(targetUserId);
        }
      });
    }

    return const [];
  }

  /// Loads saved shops from the database for the authenticated customer.
  Future<void> loadSavedShops(String customerId) {
    if (_loadingCustomerId == customerId && _loadingFuture != null) {
      return _loadingFuture!;
    }
    _loadingCustomerId = customerId;
    final future = _performLoadSavedShops(customerId);
    _loadingFuture = future;
    return future;
  }

  Future<void> _performLoadSavedShops(String customerId) async {
    final currentReqId = ++_requestId;
    final repo = ref.read(customerSavedShopsRepositoryProvider);
    if (repo == null) {
      _loadingCustomerId = null;
      _loadingFuture = null;
      return;
    }

    _isLoading = true;
    _errorMessage = null;

    try {
      final shops = await repo.getSavedShops(customerId);
      final currentAuth = ref.read(authControllerProvider);
      if (_requestId != currentReqId || currentAuth.userId != customerId) {
        return;
      }
      state = shops;
    } catch (e) {
      final currentAuth = ref.read(authControllerProvider);
      if (_requestId != currentReqId || currentAuth.userId != customerId) {
        return;
      }
      AppLogger.warning('Failed to load saved shops from Supabase: $e', 'CustomerSavedShopsNotifier');
      _errorMessage = e is Failure ? e.message : e.toString();
    } finally {
      if (_requestId == currentReqId) {
        _isLoading = false;
        _loadingCustomerId = null;
        _loadingFuture = null;
      }
    }
  }

  /// Checks if a shop is currently saved.
  bool isShopSaved(String shopId) {
    return state.any((s) => s.effectiveId == shopId || s.id == shopId);
  }

  /// Toggles saved state for a shop with optimistic update and failure rollback.
  Future<bool> toggleSave(ExploreShopItem shop) async {
    final wasSaved = isShopSaved(shop.effectiveId);
    if (wasSaved) {
      return removeShop(shop.effectiveId);
    } else {
      return addShop(shop);
    }
  }

  /// Adds a shop to saved favorites. Reverts state if persistence fails.
  Future<bool> saveShop(ExploreShopItem shop) => addShop(shop);

  /// Adds a shop to saved favorites. Reverts state if persistence fails.
  Future<bool> addShop(ExploreShopItem shop) async {
    if (isShopSaved(shop.effectiveId)) return true;

    final auth = ref.read(authControllerProvider);
    final repo = ref.read(customerSavedShopsRepositoryProvider);

    // Optimistic update
    final previousState = state;
    state = [...state, shop];

    if (auth.isAuthenticated && auth.userId != null && repo != null && !auth.isMockSession) {
      try {
        await repo.saveShop(customerId: auth.userId!, shopId: shop.effectiveId);
        return true;
      } catch (e) {
        // Revert optimistic update on failure
        state = previousState;
        _errorMessage = e is Failure ? e.message : 'Failed to save shop favorite.';
        AppLogger.error('Rollback saved shop: $e', e, null, 'CustomerSavedShopsNotifier');
        return false;
      }
    }
    return true;
  }

  /// Removes a shop from saved favorites. Reverts state if persistence fails.
  Future<bool> removeShop(String shopId) async {
    final auth = ref.read(authControllerProvider);
    final repo = ref.read(customerSavedShopsRepositoryProvider);

    final removedShopIndex = state.indexWhere((s) => s.effectiveId == shopId || s.id == shopId);
    if (removedShopIndex == -1) return true;

    final previousState = state;

    // Optimistic update
    state = state.where((s) => s.effectiveId != shopId && s.id != shopId).toList();

    if (auth.isAuthenticated && auth.userId != null && repo != null && !auth.isMockSession) {
      try {
        await repo.removeShop(customerId: auth.userId!, shopId: shopId);
        return true;
      } catch (e) {
        // Revert optimistic update on failure
        state = previousState;
        _errorMessage = e is Failure ? e.message : 'Failed to remove saved shop.';
        AppLogger.error('Rollback shop removal: $e', e, null, 'CustomerSavedShopsNotifier');
        return false;
      }
    }
    return true;
  }

  /// Clears all saved favorites (e.g. on sign out).
  void clear() {
    _requestId++;
    state = const [];
    _errorMessage = null;
    _isLoading = false;
  }
}

/// Provider for customer saved shops.
final customerSavedShopsProvider =
    NotifierProvider<CustomerSavedShopsNotifier, List<ExploreShopItem>>(
  CustomerSavedShopsNotifier.new,
);
