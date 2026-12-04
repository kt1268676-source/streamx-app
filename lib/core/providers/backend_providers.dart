import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../repositories/auth_repository.dart';
import '../../repositories/content_repository.dart';
import '../../repositories/profile_repository.dart';
import '../../repositories/watch_history_repository.dart';
import '../../features/community/application/community_repository.dart';
import '../../services/supabase_service.dart';
import '../config/app_env.dart';

/// Result of the Supabase bootstrap performed in `main.dart`.
/// `false` while no Supabase project is linked (empty .env).
final Provider<bool> backendReadyProvider = Provider<bool>((ref) => false);

/// The loaded Phase 16 runtime configuration (Supabase + provider
/// endpoints). `main.dart` overrides it with the actually-loaded env; in
/// tests it falls back to the class defaults so no `.env` asset is needed.
final Provider<AppEnv> appEnvProvider = Provider<AppEnv>(
  (ref) => const AppEnv(supabaseUrl: '', supabaseAnonKey: ''),
);

/// The shared anon-key Supabase client. Reading this before a successful
/// bootstrap is a programming error and fails fast with a clear message.
final Provider<SupabaseClient> supabaseClientProvider =
    Provider<SupabaseClient>((ref) {
  final bool ready = ref.watch(backendReadyProvider);
  if (!ready || !SupabaseService.isInitialized) {
    throw StateError(
      'Supabase is not configured. Set SUPABASE_URL / SUPABASE_ANON_KEY '
      'in .env before using backend features.',
    );
  }
  return SupabaseService.client;
});

/// Auth foundation: session + credentials access for the auth feature.
final Provider<AuthRepository> authRepositoryProvider =
    Provider<AuthRepository>((ref) {
  return AuthRepository(ref.watch(supabaseClientProvider));
});

/// Profile data access (basic account structure).
final Provider<ProfileRepository> profileRepositoryProvider =
    Provider<ProfileRepository>((ref) {
  return ProfileRepository(client: ref.watch(supabaseClientProvider));
});

/// Catalog read access (anime + movies; admin writes live in Phase 7).
final Provider<ContentRepository> contentRepositoryProvider =
    Provider<ContentRepository>((ref) {
  return ContentRepository(ref.watch(supabaseClientProvider));
});

/// Watch progress / continue-watching access (Phase 8). RLS enforces
/// row ownership server-side; the save RPC derives user + completion.
final Provider<WatchHistoryRepository> watchHistoryRepositoryProvider =
    Provider<WatchHistoryRepository>((ref) {
  return WatchHistoryRepository(ref.watch(supabaseClientProvider));
});

final Provider<CommunityRepository> communityRepositoryProvider =
    Provider<CommunityRepository>((ref) {
  return CommunityRepository(ref.watch(supabaseClientProvider));
});
