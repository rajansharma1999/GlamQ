import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../../core/services/supabase_service.dart';
import '../../../../shared/models/user_role.dart';
import '../../../customer/presentation/providers/customer_cart_provider.dart';

/// Authentication and session state.
///
/// Supports real Supabase Auth sessions (JWT, user ID, tokens) as well as
/// zero-dependency offline mock mode for testing and local development.
@immutable
class AuthState {
  final UserRole role;
  final String userName;
  final String shopName;
  final bool isAuthenticated;
  final String? userId;
  final String? email;
  final String? phone;
  final bool isEmailVerified;
  final bool isPhoneVerified;
  final bool isLoading;
  final String? errorMessage;

  const AuthState({
    required this.role,
    required this.userName,
    required this.shopName,
    required this.isAuthenticated,
    this.userId,
    this.email,
    this.phone,
    this.isEmailVerified = false,
    this.isPhoneVerified = false,
    this.isLoading = false,
    this.errorMessage,
  });

  AuthState copyWith({
    UserRole? role,
    String? userName,
    String? shopName,
    bool? isAuthenticated,
    String? userId,
    String? email,
    String? phone,
    bool? isEmailVerified,
    bool? isPhoneVerified,
    bool? isLoading,
    String? errorMessage,
    bool clearError = false,
  }) {
    return AuthState(
      role: role ?? this.role,
      userName: userName ?? this.userName,
      shopName: shopName ?? this.shopName,
      isAuthenticated: isAuthenticated ?? this.isAuthenticated,
      userId: userId ?? this.userId,
      email: email ?? this.email,
      phone: phone ?? this.phone,
      isEmailVerified: isEmailVerified ?? this.isEmailVerified,
      isPhoneVerified: isPhoneVerified ?? this.isPhoneVerified,
      isLoading: isLoading ?? this.isLoading,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }

  /// Whether the current session is an offline mock/demo session.
  bool get isMockSession => userId != null && userId!.startsWith('mock-');

  /// Whether the session is the default offline demo customer ("Jerry").
  bool get isDefaultCustomerDemo => userId == 'mock-customer-1';
}

/// Controller for managing the active session and role.
///
/// Security & Architecture:
/// - Real Supabase sessions default fail-safe to [UserRole.customer].
/// - Client-supplied GoTrue user metadata (`user_metadata.role`) is untrusted and NEVER
///   used to grant elevated permissions. Trusted server-side RBAC (e.g. app_metadata or database roles)
///   is required for privileged roles.
/// - Hardcoded demo credentials and automatic live account provisioning are disabled.
/// - One-tap role launchers are restricted strictly to offline local demo mode.
/// - Clears customer cart and sensitive private caches on sign out or account switching.
class AuthController extends Notifier<AuthState> {
  StreamSubscription? _authSubscription;

  @override
  AuthState build() {
    final client = ref.watch(supabaseClientProvider);
    final isInitialized = ref.watch(isSupabaseInitializedProvider);

    ref.onDispose(() {
      _authSubscription?.cancel();
      _authSubscription = null;
    });

    if (isInitialized && client != null) {
      // Listen to Supabase Auth state changes (sign-in, token refresh, sign-out)
      _authSubscription?.cancel();
      _authSubscription = client.auth.onAuthStateChange.listen((data) {
        _handleAuthChange(data.event, data.session);
      });

      // Restore active session if present from persistent storage
      final currentSession = client.auth.currentSession;
      if (currentSession != null) {
        final user = currentSession.user;
        final name = user.userMetadata?['name']?.toString() ?? 'Customer';

        // SECURITY: Real authenticated users fail-safe default to customer role.
        // Client metadata is untrusted and cannot elevate privileges.
        const role = UserRole.customer;

        // Asynchronously resolve server-authoritative role from database
        Future.microtask(() => _resolveAndApplyRole(client, user.id));

        return AuthState(
          role: role,
          userName: name.isNotEmpty && name != 'Guest' ? name : 'Customer',
          shopName: '',
          isAuthenticated: true,
          userId: user.id,
          email: user.email,
          phone: user.phone ?? user.userMetadata?['phone']?.toString(),
          isEmailVerified: user.emailConfirmedAt != null,
          isPhoneVerified: user.phoneConfirmedAt != null,
          isLoading: false,
        );
      }

      // Live mode without an active session defaults to unauthenticated guest
      return const AuthState(
        role: UserRole.customer,
        userName: 'Guest',
        shopName: '',
        isAuthenticated: false,
        isLoading: false,
      );
    }

    // Default mock mode: Jerry is authenticated by default for offline demos and tests
    return const AuthState(
      role: UserRole.customer,
      userName: 'Jerry',
      shopName: 'Urban Gents Barber',
      isAuthenticated: true,
      userId: 'mock-customer-1',
      email: 'jerry@glamq.in',
      phone: '+91 98765 00001',
      isEmailVerified: true,
      isPhoneVerified: true,
      isLoading: false,
    );
  }

  /// Resolves user role and primary shop identity securely from server-authoritative RPC.
  ///
  /// SECURITY:
  /// - Server derives caller identity exclusively from auth.uid().
  /// - Client-supplied role metadata is untrusted and ignored.
  /// - Fails safe to [UserRole.customer] upon any RPC error or network failure.
  Future<({UserRole role, String? shopId, String? shopName})> _resolveServerRole(
    SupabaseClient client,
  ) async {
    try {
      final res = await client.rpc('get_current_user_role');
      if (res is Map) {
        final roleStr = res['role']?.toString();
        final shopId = res['shop_id']?.toString();
        final shopName = res['shop_name']?.toString();
        if (roleStr == 'shop_owner') {
          return (role: UserRole.shopOwner, shopId: shopId, shopName: shopName);
        } else if (roleStr == 'admin') {
          return (role: UserRole.admin, shopId: null, shopName: null);
        }
      }
      return (role: UserRole.customer, shopId: null, shopName: null);
    } catch (_) {
      // SECURITY: Fail safe to customer on RPC or network failure
      return (role: UserRole.customer, shopId: null, shopName: null);
    }
  }

  Future<void> _resolveAndApplyRole(SupabaseClient client, String targetUserId) async {
    final resolved = await _resolveServerRole(client);
    if (state.isAuthenticated && state.userId == targetUserId) {
      state = state.copyWith(
        role: resolved.role,
        shopName: resolved.role == UserRole.shopOwner ? (resolved.shopName ?? '') : '',
      );
    }
  }

  void _handleAuthChange(AuthChangeEvent event, Session? session) {
    if (event == AuthChangeEvent.signedIn ||
        event == AuthChangeEvent.tokenRefreshed ||
        event == AuthChangeEvent.userUpdated) {
      if (session != null) {
        final user = session.user;
        final name = user.userMetadata?['name']?.toString() ?? state.userName;

        final previousUserId = state.userId;
        final isDifferentUser = previousUserId != null && previousUserId != user.id;

        // Account switching: Clear previous customer cart state
        if (isDifferentUser) {
          ref.read(customerCartProvider.notifier).clearCart();
        }

        // When switching accounts, immediately fail-safe to customer role and clear stale shop identity.
        // If same user, retain current role while re-resolution takes place.
        final roleToPreserve = isDifferentUser ? UserRole.customer : state.role;
        final shopNameToPreserve = isDifferentUser ? '' : state.shopName;

        state = state.copyWith(
          isAuthenticated: true,
          userId: user.id,
          email: user.email,
          phone: user.phone ?? user.userMetadata?['phone']?.toString(),
          userName: name.isNotEmpty && name != 'Guest' ? name : 'Customer',
          role: roleToPreserve,
          shopName: shopNameToPreserve,
          isEmailVerified: user.emailConfirmedAt != null,
          isPhoneVerified: user.phoneConfirmedAt != null,
          isLoading: false,
          clearError: true,
        );

        final client = ref.read(supabaseClientProvider);
        if (client != null) {
          _resolveAndApplyRole(client, user.id);
        }
      }
    } else if (event == AuthChangeEvent.signedOut) {
      state = const AuthState(
        role: UserRole.customer,
        userName: 'Guest',
        shopName: '',
        isAuthenticated: false,
        userId: null,
        email: null,
        phone: null,
        isLoading: false,
      );

      // Invalidate private customer cart state on sign out
      ref.read(customerCartProvider.notifier).clearCart();
    }
  }

  /// Sign in an existing customer using Email and Password.
  ///
  /// Prevents concurrent/duplicate submissions via [state.isLoading] guard.
  Future<bool> signInWithEmail({
    required String email,
    required String password,
  }) async {
    if (state.isLoading) return false;

    final client = ref.read(supabaseClientProvider);
    final isInitialized = ref.read(isSupabaseInitializedProvider);

    if (!isInitialized || client == null) {
      // Mock mode fallback
      state = state.copyWith(
        isAuthenticated: true,
        email: email,
        userName: email.split('@').first,
        userId: 'mock-user-${DateTime.now().millisecondsSinceEpoch}',
        role: UserRole.customer,
        clearError: true,
        isLoading: false,
      );
      return true;
    }

    state = state.copyWith(isLoading: true, clearError: true);

    try {
      final response = await client.auth.signInWithPassword(
        email: email.trim(),
        password: password,
      );
      if (response.user != null) {
        final user = response.user!;
        final resolved = await _resolveServerRole(client);

        state = state.copyWith(
          isAuthenticated: true,
          userId: user.id,
          email: user.email,
          phone: user.phone ?? user.userMetadata?['phone']?.toString(),
          userName: user.userMetadata?['name']?.toString() ?? 'Customer',
          role: resolved.role,
          shopName: resolved.role == UserRole.shopOwner ? (resolved.shopName ?? '') : '',
          isEmailVerified: user.emailConfirmedAt != null,
          isPhoneVerified: user.phoneConfirmedAt != null,
          isLoading: false,
          clearError: true,
        );
        return true;
      }
      state = state.copyWith(isLoading: false, errorMessage: 'Sign-in failed.');
      return false;
    } on AuthException catch (e) {
      state = state.copyWith(isLoading: false, errorMessage: _sanitizeAuthError(e.message));
      return false;
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: _formatNonSensitiveError(e, isSignUp: false),
      );
      return false;
    }
  }

  /// Register a new customer using Email and Password.
  ///
  /// Automatically captures customer name and phone.
  /// SECURITY: All public sign-ups are registered strictly as [UserRole.customer].
  Future<bool> signUpWithEmail({
    required String email,
    required String password,
    String? name,
    String? phone,
  }) async {
    if (state.isLoading) return false;

    final client = ref.read(supabaseClientProvider);
    final isInitialized = ref.read(isSupabaseInitializedProvider);

    if (!isInitialized || client == null) {
      state = state.copyWith(
        isAuthenticated: true,
        email: email,
        userName: name ?? email.split('@').first,
        phone: phone ?? '+91 98765 00001',
        userId: 'mock-user-${DateTime.now().millisecondsSinceEpoch}',
        role: UserRole.customer,
        clearError: true,
        isLoading: false,
      );
      return true;
    }

    state = state.copyWith(isLoading: true, clearError: true);

    try {
      // SECURITY: Client-supplied role metadata is not transmitted.
      final response = await client.auth.signUp(
        email: email.trim(),
        password: password,
        data: {
          'name': name ?? 'Customer',
          'phone': phone ?? '+91 98765 00001',
        },
      );
      if (response.user != null) {
        final user = response.user!;
        final identities = user.identities;

        // If identities is returned and empty, GoTrue signaled an already existing account
        if (identities != null && identities.isEmpty) {
          state = state.copyWith(
            isLoading: false,
            errorMessage: 'An account with this email already exists. Please sign in instead.',
          );
          return false;
        }

        // When GoTrue requires email confirmation before issuing an active JWT session
        if (response.session == null) {
          state = state.copyWith(
            isLoading: false,
            errorMessage: 'Registration received! Please check your email ($email) to confirm your account before logging in.',
          );
          return false;
        }

        state = state.copyWith(
          isAuthenticated: true,
          userId: user.id,
          email: user.email,
          phone: phone,
          userName: name ?? 'Customer',
          role: UserRole.customer,
          isLoading: false,
          clearError: true,
        );
        return true;
      }
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'Sign-up completed. Check your email if verification is required.',
      );
      return false;
    } on AuthException catch (e) {
      state = state.copyWith(isLoading: false, errorMessage: _sanitizeAuthError(e.message));
      return false;
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: _formatNonSensitiveError(e, isSignUp: true),
      );
      return false;
    }
  }

  String _sanitizeAuthError(String message) {
    if (message.contains('http://') ||
        message.contains('https://') ||
        message.contains('apikey') ||
        message.contains('token') ||
        message.contains('grant_type')) {
      return 'Authentication failed. Please check your credentials and try again.';
    }
    return message;
  }

  String _formatNonSensitiveError(Object error, {required bool isSignUp}) {
    final str = error.toString();
    if (str.contains('Failed to fetch') ||
        str.contains('ClientException') ||
        str.contains('SocketException') ||
        str.contains('Connection refused') ||
        str.contains('NetworkError') ||
        str.contains('HandshakeException')) {
      return 'Unable to reach the authentication server. Please check your network connection or verify that the local backend is running.';
    }
    if (str.contains('TimeoutException') || str.contains('timed out')) {
      return 'Authentication request timed out. Please check your connection and retry.';
    }
    final action = isSignUp ? 'sign-up' : 'sign-in';
    return 'An unexpected error occurred during $action. Please try again.';
  }

  /// Updates profile details (name, phone) for the current authenticated user.
  ///
  /// In Supabase mode, persists changes to auth.users user_metadata via GoTrue.
  /// In offline mock mode, updates the local AuthState.
  Future<bool> updateProfile({
    required String name,
    String? phone,
  }) async {
    if (state.isLoading) return false;
    final client = ref.read(supabaseClientProvider);
    final isInitialized = ref.read(isSupabaseInitializedProvider);

    final cleanName = name.trim();
    final cleanPhone = phone?.trim();

    if (!isInitialized || client == null || state.isMockSession) {
      // Mock mode persistence
      state = state.copyWith(
        userName: cleanName.isNotEmpty ? cleanName : state.userName,
        phone: cleanPhone != null && cleanPhone.isNotEmpty ? cleanPhone : state.phone,
        isLoading: false,
        clearError: true,
      );
      return true;
    }

    state = state.copyWith(isLoading: true, clearError: true);

    try {
      final updateData = <String, dynamic>{
        'name': cleanName,
        if (cleanPhone != null && cleanPhone.isNotEmpty) 'phone': cleanPhone,
      };

      final response = await client.auth.updateUser(
        UserAttributes(data: updateData),
      );

      if (response.user != null) {
        state = state.copyWith(
          userName: cleanName,
          phone: cleanPhone ?? state.phone,
          isLoading: false,
          clearError: true,
        );
        return true;
      }

      state = state.copyWith(
        isLoading: false,
        errorMessage: 'Unable to update profile. Please try again.',
      );
      return false;
    } on AuthException catch (e) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: _sanitizeAuthError(e.message),
      );
      return false;
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: _formatNonSensitiveError(e, isSignUp: false),
      );
      return false;
    }
  }

  /// Updates password securely for the currently authenticated user.
  ///
  /// In Supabase mode, updates credentials via GoTrue.
  /// In offline mock mode, completes with success.
  Future<bool> changePassword({
    required String newPassword,
  }) async {
    if (state.isLoading) return false;
    final client = ref.read(supabaseClientProvider);
    final isInitialized = ref.read(isSupabaseInitializedProvider);

    if (!isInitialized || client == null || state.isMockSession) {
      return true;
    }

    state = state.copyWith(isLoading: true, clearError: true);

    try {
      final response = await client.auth.updateUser(
        UserAttributes(password: newPassword),
      );

      if (response.user != null) {
        state = state.copyWith(isLoading: false, clearError: true);
        return true;
      }

      state = state.copyWith(
        isLoading: false,
        errorMessage: 'Unable to update password. Please try again.',
      );
      return false;
    } on AuthException catch (e) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: _sanitizeAuthError(e.message),
      );
      return false;
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: _formatNonSensitiveError(e, isSignUp: false),
      );
      return false;
    }
  }

  /// Quick sign-in as Customer (Jerry) in intentional local offline demo mode only.
  Future<bool> loginAsCustomer() async {
    if (state.isLoading) return false;

    final isInitialized = ref.read(isSupabaseInitializedProvider);
    if (isInitialized || kReleaseMode) {
      state = state.copyWith(
        errorMessage: 'Quick demo login is disabled when Supabase is configured or in release builds. Please sign in with email.',
      );
      return false;
    }

    ref.read(customerCartProvider.notifier).clearCart();

    state = const AuthState(
      role: UserRole.customer,
      userName: 'Jerry',
      shopName: 'Urban Gents Barber',
      isAuthenticated: true,
      userId: 'mock-customer-1',
      email: 'jerry@glamq.in',
      phone: '+91 98765 00001',
      isEmailVerified: true,
      isPhoneVerified: true,
      isLoading: false,
    );
    return true;
  }

  /// Quick sign-in as Shop Owner (Ramesh) in intentional local offline demo mode only.
  Future<bool> loginAsShopOwner() async {
    if (state.isLoading) return false;

    final isInitialized = ref.read(isSupabaseInitializedProvider);
    if (isInitialized || kReleaseMode) {
      state = state.copyWith(
        errorMessage: 'Quick demo login is disabled when Supabase is configured or in release builds. Please sign in with shop credentials.',
      );
      return false;
    }

    ref.read(customerCartProvider.notifier).clearCart();

    state = const AuthState(
      role: UserRole.shopOwner,
      userName: 'Ramesh (Owner)',
      shopName: 'Urban Gents Barber',
      isAuthenticated: true,
      userId: 'mock-owner-1',
      phone: '+91 98765 00123',
      isLoading: false,
    );
    return true;
  }

  /// Quick sign-in as Platform Admin in intentional local offline demo mode only.
  Future<bool> loginAsAdmin() async {
    if (state.isLoading) return false;

    final isInitialized = ref.read(isSupabaseInitializedProvider);
    if (isInitialized || kReleaseMode) {
      state = state.copyWith(
        errorMessage: 'Quick demo login is disabled when Supabase is configured or in release builds. Admin access requires trusted credentials.',
      );
      return false;
    }

    ref.read(customerCartProvider.notifier).clearCart();

    state = const AuthState(
      role: UserRole.admin,
      userName: 'Platform Ops',
      shopName: 'GlamQ Platform',
      isAuthenticated: true,
      userId: 'mock-admin-1',
      isLoading: false,
    );
    return true;
  }

  /// Sign out the current session.
  Future<void> logout() async {
    final client = ref.read(supabaseClientProvider);
    final isInitialized = ref.read(isSupabaseInitializedProvider);

    if (isInitialized && client != null) {
      try {
        await client.auth.signOut();
      } catch (_) {}
    }

    state = const AuthState(
      role: UserRole.customer,
      userName: 'Guest',
      shopName: '',
      isAuthenticated: false,
      userId: null,
      email: null,
      phone: null,
      isLoading: false,
    );

    // Invalidate private customer cart on sign out
    ref.read(customerCartProvider.notifier).clearCart();
  }
}

/// Central Riverpod provider for authentication state.
final authControllerProvider = NotifierProvider<AuthController, AuthState>(
  AuthController.new,
);
