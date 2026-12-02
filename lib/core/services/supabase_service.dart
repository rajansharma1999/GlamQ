import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/supabase_config.dart';
import '../utils/logger.dart';

/// Represents verified reachability status of the backend connection.
enum SupabaseConnectionStatus {
  /// No credentials provided at compile time; running in offline mock mode.
  unconfigured,

  /// Credentials configured; actively checking backend reachability.
  checking,

  /// Credentials configured and backend confirmed reachable.
  connected,

  /// Credentials configured, but backend ping failed or timed out.
  unreachable,
}

/// Core application service for Supabase integration.
///
/// Encapsulates initialization, status checking, and client access.
class SupabaseService {
  static bool _isInitialized = false;

  /// Whether Supabase has been successfully initialized in the current session.
  static bool get isInitialized => _isInitialized;

  /// Safely initializes Supabase client during application startup.
  ///
  /// - In production release builds (`kReleaseMode`), fails fast with a [StateError]
  ///   if required `--dart-define` configuration is missing.
  /// - In development and test environments, falls back to offline mock mode gracefully.
  static Future<void> initialize() async {
    if (kReleaseMode && !SupabaseConfig.isConfigured) {
      throw StateError(
        'Release configuration error: SUPABASE_URL and SUPABASE_ANON_KEY must be provided via --dart-define in production builds.',
      );
    }

    if (!SupabaseConfig.isConfigured) {
      SupabaseConfig.logStatus();
      return;
    }

    try {
      await Supabase.initialize(
        url: SupabaseConfig.url,
        publishableKey: SupabaseConfig.publishableKey,
        debug: false,
      );
      _isInitialized = true;
      AppLogger.info('Supabase initialized successfully.', 'SupabaseService');
    } catch (error, stackTrace) {
      _isInitialized = false;
      AppLogger.error(
        'Failed to initialize Supabase: $error',
        error,
        stackTrace,
        'SupabaseService',
      );
      if (kReleaseMode) {
        throw StateError('Release initialization error: Failed to connect to Supabase: $error');
      }
    }
  }

  /// Returns the global [SupabaseClient] instance if initialized, or null.
  static SupabaseClient? get client {
    if (!_isInitialized) return null;
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  /// Verifies whether the configured Supabase backend is actively reachable.
  ///
  /// Performs a lightweight query with a strict timeout (default 3 seconds).
  /// Returns `false` if unconfigured or if the network ping times out or errors.
  static Future<bool> checkReachability({
    Duration timeout = const Duration(seconds: 3),
  }) async {
    if (!_isInitialized) return false;
    final c = client;
    if (c == null) return false;

    try {
      await c.from('shops').select('id').limit(1).timeout(timeout);
      return true;
    } catch (error) {
      AppLogger.warning(
        'Supabase reachability check failed: $error',
        'SupabaseService',
      );
      return false;
    }
  }
}

/// Riverpod provider for the global [SupabaseClient].
///
/// Returns null if running in development mode without Supabase credentials.
/// Feature repositories can inject this provider to query the backend cleanly.
final supabaseClientProvider = Provider<SupabaseClient?>((ref) {
  return SupabaseService.client;
});

/// Riverpod provider indicating whether Supabase is configured and initialized.
final isSupabaseInitializedProvider = Provider<bool>((ref) {
  return SupabaseService.isInitialized;
});

/// Riverpod FutureProvider providing verified reachability status of the Supabase backend.
///
/// Distinguishes between unconfigured (offline mock mode), verified connected, and unreachable.
final supabaseConnectionStatusProvider = FutureProvider<SupabaseConnectionStatus>((ref) async {
  final isInitialized = ref.watch(isSupabaseInitializedProvider);
  if (!isInitialized) {
    return SupabaseConnectionStatus.unconfigured;
  }

  final isReachable = await SupabaseService.checkReachability();
  return isReachable
      ? SupabaseConnectionStatus.connected
      : SupabaseConnectionStatus.unreachable;
});
