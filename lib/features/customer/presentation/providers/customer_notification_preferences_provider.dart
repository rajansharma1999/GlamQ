import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/errors/failure.dart';
import '../../../../core/services/supabase_service.dart';
import '../../../../core/utils/logger.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';
import '../../data/repositories/supabase_customer_notification_preferences_repository.dart';
import '../../domain/models/customer_notification_preferences.dart';
import '../../domain/repositories/customer_notification_preferences_repository.dart';

/// Provider for [CustomerNotificationPreferencesRepository].
final customerNotificationPreferencesRepositoryProvider =
    Provider<CustomerNotificationPreferencesRepository?>((ref) {
  final isInitialized = ref.watch(isSupabaseInitializedProvider);
  final client = ref.watch(supabaseClientProvider);

  if (isInitialized && client != null) {
    return SupabaseCustomerNotificationPreferencesRepository(client);
  }
  return null;
});

/// StateNotifier managing notification preferences for the customer.
///
/// Supports real Supabase cloud persistence when connected as well as
/// zero-dependency offline mock mode for demo testing.
class CustomerNotificationPreferencesNotifier
    extends Notifier<CustomerNotificationPreferences> {
  bool _isLoading = false;
  String? _errorMessage;
  int _requestId = 0;
  String? _loadingCustomerId;
  Future<void>? _loadingFuture;

  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;

  @override
  CustomerNotificationPreferences build() {
    _requestId++;
    _loadingCustomerId = null;
    _loadingFuture = null;
    _isLoading = false;
    _errorMessage = null;

    final auth = ref.watch(authControllerProvider);
    final repo = ref.watch(customerNotificationPreferencesRepositoryProvider);

    // When logged in with real Supabase session, load from database asynchronously
    if (auth.isAuthenticated && auth.userId != null && repo != null && !auth.isMockSession) {
      final targetUserId = auth.userId!;
      Future.microtask(() {
        if (ref.read(authControllerProvider).userId == targetUserId) {
          loadPreferences(targetUserId);
        }
      });
    }

    return const CustomerNotificationPreferences();
  }

  /// Loads notification preferences from database.
  Future<void> loadPreferences(String customerId) {
    if (_loadingCustomerId == customerId && _loadingFuture != null) {
      return _loadingFuture!;
    }
    _loadingCustomerId = customerId;
    final future = _performLoadPreferences(customerId);
    _loadingFuture = future;
    return future;
  }

  Future<void> _performLoadPreferences(String customerId) async {
    final currentReqId = ++_requestId;
    final repo = ref.read(customerNotificationPreferencesRepositoryProvider);
    if (repo == null) {
      _loadingCustomerId = null;
      _loadingFuture = null;
      return;
    }

    _isLoading = true;
    _errorMessage = null;

    try {
      final prefs = await repo.getPreferences(customerId);
      final currentAuth = ref.read(authControllerProvider);
      if (_requestId != currentReqId || currentAuth.userId != customerId) {
        return;
      }
      state = prefs;
    } catch (e) {
      final currentAuth = ref.read(authControllerProvider);
      if (_requestId != currentReqId || currentAuth.userId != customerId) {
        return;
      }
      AppLogger.warning('Failed to load notification preferences from Supabase: $e', 'CustomerNotificationPreferencesNotifier');
      _errorMessage = e is Failure ? e.message : e.toString();
    } finally {
      if (_requestId == currentReqId) {
        _isLoading = false;
        _loadingCustomerId = null;
        _loadingFuture = null;
      }
    }
  }

  /// Internal helper to update preferences with optimistic state and failure rollback.
  Future<bool> _updatePreference(CustomerNotificationPreferences newState) async {
    final auth = ref.read(authControllerProvider);
    final repo = ref.read(customerNotificationPreferencesRepositoryProvider);

    final previousState = state;
    state = newState;

    if (auth.isAuthenticated && auth.userId != null && repo != null && !auth.isMockSession) {
      try {
        await repo.savePreferences(
          customerId: auth.userId!,
          preferences: newState,
        );
        return true;
      } catch (e) {
        state = previousState;
        _errorMessage = e is Failure ? e.message : 'Failed to save notification preferences.';
        AppLogger.error('Rollback notification preferences: $e', e, null, 'CustomerNotificationPreferencesNotifier');
        return false;
      }
    }
    return true;
  }

  Future<bool> toggleBookingConfirmations(bool value) async {
    return _updatePreference(state.copyWith(bookingConfirmations: value));
  }

  Future<bool> toggleAppointmentReminders(bool value) async {
    return _updatePreference(state.copyWith(appointmentReminders: value));
  }

  Future<bool> toggleTurnApproachingAlerts(bool value) async {
    return _updatePreference(state.copyWith(turnApproachingAlerts: value));
  }

  Future<bool> togglePromotionalUpdates(bool value) async {
    return _updatePreference(state.copyWith(promotionalUpdates: value));
  }

  Future<bool> toggleEmailReceipts(bool value) async {
    return _updatePreference(state.copyWith(emailReceipts: value));
  }

  /// Resets preferences to defaults (e.g. on sign out).
  void reset() {
    _requestId++;
    state = const CustomerNotificationPreferences();
    _errorMessage = null;
    _isLoading = false;
  }
}

/// Provider for customer notification preferences.
final customerNotificationPreferencesProvider = NotifierProvider<
    CustomerNotificationPreferencesNotifier,
    CustomerNotificationPreferences>(
  CustomerNotificationPreferencesNotifier.new,
);
