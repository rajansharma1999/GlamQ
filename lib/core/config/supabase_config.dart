import '../utils/logger.dart';

/// Configuration for Supabase backend connection.
///
/// Reads environment variables passed at compile-time via `--dart-define`
/// or local CI/CD pipelines.
///
/// SECURITY RULES:
/// - NEVER hardcode credentials in source code.
/// - NEVER commit real credentials to Git.
/// - NEVER use or expose the Supabase `service_role` key in Flutter client code.
/// - Only the public `anon` key is permitted in client applications.
class SupabaseConfig {
  SupabaseConfig._();

  /// Supabase Project URL.
  ///
  /// Pass via `--dart-define=SUPABASE_URL=https://your-project.supabase.co`
  static const String url = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: '',
  );

  /// Client-safe Supabase Publishable / Anon Key.
  ///
  /// Pass via `--dart-define=SUPABASE_PUBLISHABLE_KEY=eyJ...`
  /// or `--dart-define=SUPABASE_ANON_KEY=eyJ...`
  static const String publishableKey = String.fromEnvironment(
    'SUPABASE_PUBLISHABLE_KEY',
    defaultValue: String.fromEnvironment(
      'SUPABASE_ANON_KEY',
      defaultValue: '',
    ),
  );

  /// Backward-compatible alias for [publishableKey].
  static String get anonKey => publishableKey;

  /// Whether valid Supabase credentials have been provided.
  static bool get isConfigured => url.isNotEmpty && publishableKey.isNotEmpty;

  /// Debug helper to log configuration status safely without leaking keys.
  static void logStatus() {
    if (isConfigured) {
      AppLogger.info('Supabase configured for project URL: $url', 'SupabaseConfig');
    } else {
      AppLogger.warning(
        'Supabase credentials not found in environment. '
        'Running in mock/local mode. '
        'Provide keys via: --dart-define-from-file=.env.local '
        'or --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=...',
        'SupabaseConfig',
      );
    }
  }
}
