import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'app/app.dart';
import 'core/services/supabase_service.dart';

/// Main entry point for the GlamQ application.
///
/// We initialize core platform services before launching [GlamQApp].
/// [GlamQApp] is wrapped inside a [ProviderScope] for Riverpod state management.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Initialize Supabase safely (fault-tolerant, will not crash if unconfigured)
  await SupabaseService.initialize();

  runApp(
    const ProviderScope(
      child: GlamQApp(),
    ),
  );
}
