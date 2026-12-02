import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'app/app.dart';
import 'app/theme/theme_mode_provider.dart';
import 'core/services/supabase_service.dart';

/// Main entry point for the GlamQ application.
///
/// We initialize core platform services before launching [GlamQApp].
/// [GlamQApp] is wrapped inside a [ProviderScope] for Riverpod state management.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Initialize Supabase safely (fault-tolerant, will not crash if unconfigured)
  await SupabaseService.initialize();

  // Pre-load saved theme mode to prevent visible theme flicker on app launch
  final initialThemeMode = await ThemeModeNotifier.loadInitialThemeMode();

  runApp(
    ProviderScope(
      overrides: [
        themeModeProvider.overrideWith(() => ThemeModeNotifier(initialThemeMode)),
      ],
      child: const GlamQApp(),
    ),
  );
}
