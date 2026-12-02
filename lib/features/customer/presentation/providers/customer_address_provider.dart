import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/errors/failure.dart';
import '../../../../core/services/supabase_service.dart';
import '../../../../core/utils/logger.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';
import '../../data/repositories/supabase_customer_address_repository.dart';
import '../../domain/models/customer_address.dart';
import '../../domain/repositories/customer_address_repository.dart';

/// Provider for [CustomerAddressRepository].
final customerAddressRepositoryProvider = Provider<CustomerAddressRepository?>((ref) {
  final isInitialized = ref.watch(isSupabaseInitializedProvider);
  final client = ref.watch(supabaseClientProvider);

  if (isInitialized && client != null) {
    return SupabaseCustomerAddressRepository(client);
  }
  return null;
});

/// StateNotifier managing saved addresses for the customer.
///
/// Supports real Supabase cloud persistence when connected as well as
/// zero-dependency offline mock mode for demo testing.
class CustomerAddressesNotifier extends Notifier<List<CustomerAddress>> {
  bool _isLoading = false;
  String? _errorMessage;
  int _activeWrites = 0;
  int _tempCounter = 0;
  int _requestId = 0;
  String? _loadingCustomerId;
  Future<void>? _loadingFuture;

  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;

  @override
  List<CustomerAddress> build() {
    _requestId++;
    _loadingCustomerId = null;
    _loadingFuture = null;
    _isLoading = false;
    _errorMessage = null;
    _activeWrites = 0;

    final auth = ref.watch(authControllerProvider);
    final repo = ref.watch(customerAddressRepositoryProvider);

    // In default mock demo session, prepopulate with Jerry's default address
    if (auth.isDefaultCustomerDemo) {
      return [
        CustomerAddress(
          id: 'addr-mock-1',
          label: 'Home',
          type: AddressLabelType.home,
          recipientName: 'Jerry',
          recipientPhone: '+91 98765 00001',
          addressLine1: 'Flat 402, Block B, Palm Heights',
          addressLine2: 'Golf Course Road, Sector 54',
          city: 'Gurugram',
          state: 'Haryana',
          postalCode: '122002',
          landmark: 'Opposite DLF Horizon',
          isDefault: true,
          createdAt: DateTime.now().subtract(const Duration(days: 30)),
        ),
      ];
    }

    // When logged in with real Supabase session, load from database asynchronously
    if (auth.isAuthenticated && auth.userId != null && repo != null && !auth.isMockSession) {
      final targetUserId = auth.userId!;
      Future.microtask(() {
        if (ref.read(authControllerProvider).userId == targetUserId) {
          loadAddresses(targetUserId);
        }
      });
    }

    return const [];
  }

  /// Loads addresses from the database for the authenticated customer.
  Future<void> loadAddresses(String customerId) {
    if (_loadingCustomerId == customerId && _loadingFuture != null) {
      return _loadingFuture!;
    }
    _loadingCustomerId = customerId;
    final future = _performLoadAddresses(customerId);
    _loadingFuture = future;
    return future;
  }

  Future<void> _performLoadAddresses(String customerId) async {
    final currentReqId = ++_requestId;
    final repo = ref.read(customerAddressRepositoryProvider);
    if (repo == null) {
      _loadingCustomerId = null;
      _loadingFuture = null;
      return;
    }

    _isLoading = true;
    _errorMessage = null;

    try {
      final addresses = await repo.getAddresses(customerId);
      final currentAuth = ref.read(authControllerProvider);
      if (_requestId != currentReqId || currentAuth.userId != customerId) {
        return;
      }
      if (_activeWrites == 0) {
        state = addresses;
      }
    } catch (e) {
      final currentAuth = ref.read(authControllerProvider);
      if (_requestId != currentReqId || currentAuth.userId != customerId) {
        return;
      }
      AppLogger.warning('Failed to load addresses from Supabase: $e', 'CustomerAddressesNotifier');
      _errorMessage = e is Failure ? e.message : e.toString();
    } finally {
      if (_requestId == currentReqId) {
        _isLoading = false;
        _loadingCustomerId = null;
        _loadingFuture = null;
      }
    }
  }

  /// Adds a new address with optimistic update and failure rollback.
  Future<bool> addAddress({
    required String label,
    required AddressLabelType type,
    required String recipientName,
    required String recipientPhone,
    required String addressLine1,
    String? addressLine2,
    required String city,
    required String stateName,
    required String postalCode,
    String? landmark,
    String? deliveryInstructions,
    bool isDefault = false,
  }) async {
    final auth = ref.read(authControllerProvider);
    final repo = ref.read(customerAddressRepositoryProvider);

    final tempId = 'addr-temp-${DateTime.now().microsecondsSinceEpoch}-${_tempCounter++}';
    final shouldBeDefault = isDefault || state.isEmpty;

    List<CustomerAddress> updated = state;
    if (shouldBeDefault) {
      updated = updated.map((a) => a.copyWith(isDefault: false)).toList();
    }

    final newAddress = CustomerAddress(
      id: tempId,
      label: label.trim(),
      type: type,
      recipientName: recipientName.trim(),
      recipientPhone: recipientPhone.trim(),
      addressLine1: addressLine1.trim(),
      addressLine2: addressLine2?.trim(),
      city: city.trim(),
      state: stateName.trim(),
      postalCode: postalCode.trim(),
      landmark: landmark?.trim(),
      deliveryInstructions: deliveryInstructions?.trim(),
      isDefault: shouldBeDefault,
      createdAt: DateTime.now(),
    );

    final previousState = state;
    state = [...updated, newAddress];

    if (auth.isAuthenticated && auth.userId != null && repo != null && !auth.isMockSession) {
      _activeWrites++;
      try {
        final persisted = await repo.saveAddress(
          customerId: auth.userId!,
          address: newAddress,
        );
        // Replace temp instance with persisted instance
        state = state.map((a) => a.id == tempId ? persisted : a).toList();
        return true;
      } catch (e) {
        state = previousState;
        _errorMessage = e is Failure ? e.message : 'Failed to save address.';
        AppLogger.error('Rollback address insertion: $e', e, null, 'CustomerAddressesNotifier');
        return false;
      } finally {
        _activeWrites--;
      }
    }
    return true;
  }

  /// Updates an existing address with optimistic update and failure rollback.
  Future<bool> updateAddress(CustomerAddress address) async {
    final auth = ref.read(authControllerProvider);
    final repo = ref.read(customerAddressRepositoryProvider);

    final previousState = state;
    List<CustomerAddress> updated = state;
    if (address.isDefault) {
      updated = updated.map((a) => a.copyWith(isDefault: false)).toList();
    }

    state = updated.map((a) => a.id == address.id ? address : a).toList();

    if (auth.isAuthenticated && auth.userId != null && repo != null && !auth.isMockSession) {
      _activeWrites++;
      try {
        final persisted = await repo.saveAddress(
          customerId: auth.userId!,
          address: address,
        );
        state = state.map((a) => a.id == address.id ? persisted : a).toList();
        return true;
      } catch (e) {
        state = previousState;
        _errorMessage = e is Failure ? e.message : 'Failed to update address.';
        AppLogger.error('Rollback address update: $e', e, null, 'CustomerAddressesNotifier');
        return false;
      } finally {
        _activeWrites--;
      }
    }
    return true;
  }

  /// Deletes an address by ID with optimistic update and failure rollback.
  Future<bool> deleteAddress(String id) async {
    final auth = ref.read(authControllerProvider);
    final repo = ref.read(customerAddressRepositoryProvider);

    final previousState = state;
    final remaining = state.where((a) => a.id != id).toList();

    state = remaining;

    if (auth.isAuthenticated && auth.userId != null && repo != null && !auth.isMockSession) {
      _activeWrites++;
      try {
        await repo.deleteAddress(customerId: auth.userId!, addressId: id);
        return true;
      } catch (e) {
        state = previousState;
        _errorMessage = e is Failure ? e.message : 'Failed to delete address.';
        AppLogger.error('Rollback address deletion: $e', e, null, 'CustomerAddressesNotifier');
        return false;
      } finally {
        _activeWrites--;
      }
    }
    return true;
  }

  /// Sets an address as default with optimistic update and failure rollback.
  Future<bool> setDefault(String id) async {
    final auth = ref.read(authControllerProvider);
    final repo = ref.read(customerAddressRepositoryProvider);

    final previousState = state;
    state = state.map((a) => a.copyWith(isDefault: a.id == id)).toList();

    if (auth.isAuthenticated && auth.userId != null && repo != null && !auth.isMockSession) {
      _activeWrites++;
      try {
        await repo.setDefaultAddress(customerId: auth.userId!, addressId: id);
        return true;
      } catch (e) {
        state = previousState;
        _errorMessage = e is Failure ? e.message : 'Failed to set default address.';
        AppLogger.error('Rollback default address: $e', e, null, 'CustomerAddressesNotifier');
        return false;
      } finally {
        _activeWrites--;
      }
    }
    return true;
  }

  /// Clears all addresses (e.g. on sign out).
  void clear() {
    _requestId++;
    state = const [];
    _errorMessage = null;
    _isLoading = false;
  }
}

/// Provider for customer saved addresses.
final customerAddressesProvider =
    NotifierProvider<CustomerAddressesNotifier, List<CustomerAddress>>(
  CustomerAddressesNotifier.new,
);
