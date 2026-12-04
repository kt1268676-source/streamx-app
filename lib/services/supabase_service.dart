import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/config/app_env.dart';
import 'secure_auth_storage.dart';

/// One-shot Supabase bootstrap, isolated from all UI and business logic.
///
/// SECURITY (master rules):
/// - Initialization uses ONLY the public anon key from the `.env` asset.
/// - The service-role key is never referenced anywhere in Flutter — it
///   belongs exclusively on the server side (Supabase / edge functions).
/// - Client-side protection is delegated to Row Level Security (RLS).
class SupabaseService {
  SupabaseService._();

  static bool _initialized = false;

  /// Initializes Supabase with the env-provided public values.
  ///
  /// Returns `true` when the client is ready, `false` when the project is
  /// not linked yet (empty `.env`) or initialization failed. Never throws —
  /// callers use the result to degrade gracefully.
  static Future<bool> initialize(AppEnv env) async {
    if (_initialized) return true;

    if (!env.isSupabaseConfigured) {
      debugPrint(
        '[StreamX] Supabase is not configured yet. '
        'Fill SUPABASE_URL and SUPABASE_ANON_KEY in .env '
        '(see .env.example) before enabling auth and data features.',
      );
      return false;
    }

    try {
      await Supabase.initialize(
        url: env.supabaseUrl,
        // Supabase renamed the public anon key parameter to
        // `publishableKey` — same public client key, safe to ship.
        publishableKey: env.supabaseAnonKey,
        authOptions: FlutterAuthClientOptions(
          localStorage: SecureAuthStorage(
            persistSessionKey:
                'sb-${Uri.parse(env.supabaseUrl).host.split('.').first}-auth-token',
          ),
        ),
      );
      _initialized = true;
      debugPrint('[StreamX] Supabase initialized.');
      return true;
    } on Object catch (error, stackTrace) {
      debugPrint(
        '[StreamX] Supabase failed to initialize: $error\n$stackTrace',
      );
      return false;
    }
  }

  /// Whether a live Supabase client is available.
  static bool get isInitialized => _initialized;

  /// The shared anon-key client. Throws only if used before a successful
  /// [initialize] — feature code must be behind the ready providers.
  static SupabaseClient get client {
    assert(_initialized, 'SupabaseService.initialize() must succeed first.');
    return Supabase.instance.client;
  }
}
