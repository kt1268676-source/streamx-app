import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/streamx_app.dart';
import 'app/theme/streamx_colors.dart';
import 'core/audio/sfx_service.dart';
import 'core/config/app_env.dart';
import 'core/providers/backend_providers.dart';
import 'services/supabase_service.dart';

/// StreamX entry point.
///
/// Phase 2 (Supabase foundation): loads the public `.env` config, then
/// initializes the Supabase anon-key client. The result is published
/// through [backendReadyProvider] so features degrade gracefully while no
/// Supabase project is linked. No other backend calls happen at startup.
///
/// v5.7: the Motion+SFX layer boots here too — reading
/// [sfxServiceProvider] once creates the low-latency players and starts
/// the non-blocking sound preload.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Edge-to-edge cinematic canvas per the Stitch design.
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: StreamXColors.canvas,
      systemNavigationBarIconBrightness: Brightness.light,
      systemNavigationBarDividerColor: Colors.transparent,
    ),
  );

  // Config and backend init are isolated from UI / business logic.
  final AppEnv env = await AppEnv.load();
  final bool backendReady = await SupabaseService.initialize(env);

  // One container for the whole app so main() can boot app-scope
  // services (SFX preload) before the first frame.
  final ProviderContainer container = ProviderContainer(
    overrides: [
      backendReadyProvider.overrideWithValue(backendReady),
      appEnvProvider.overrideWithValue(env),
    ],
  );
  // Fire-and-forget: creates players + starts preloading assets/sfx/
  container.read(sfxServiceProvider);

  runApp(
    UncontrolledProviderScope(
      container: container,
      child: const StreamXApp(),
    ),
  );
}
