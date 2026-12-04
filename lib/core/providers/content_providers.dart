import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../services/content/content_source.dart';
import '../../services/content/content_source_registry.dart';
import '../../services/content/four_movie_content_adapter.dart';
import '../../services/content/kisskh_content_adapter.dart';
import '../../services/content/moviebox_online_content_adapter.dart';
import '../../services/content/seven_movies_content_adapter.dart';
import '../config/app_env.dart';
import 'backend_providers.dart';

/// 4movie.in catalog adapter (verified live — TMDB JSON proxy).
final Provider<FourMovieContentAdapter> fourMovieContentAdapterProvider =
    Provider<FourMovieContentAdapter>((ref) {
  final AppEnv env = ref.watch(appEnvProvider);
  return FourMovieContentAdapter(
    baseUrl: env.fourMovieBaseUrl,
    imageBaseUrl: env.tmdbImageBaseUrl,
  );
});

/// MovieBoxOnline catalog adapter (best-effort; upstream currently
/// unreachable, base URL env-configurable).
final Provider<MovieBoxOnlineContentAdapter>
    movieBoxOnlineContentAdapterProvider =
    Provider<MovieBoxOnlineContentAdapter>((ref) {
  return MovieBoxOnlineContentAdapter(
    baseUrl: ref.watch(appEnvProvider).movieBoxOnlineBaseUrl,
  );
});

/// 7movies catalog adapter (best-effort; upstream currently unreachable,
/// base URL env-configurable).
final Provider<SevenMoviesContentAdapter> sevenMoviesContentAdapterProvider =
    Provider<SevenMoviesContentAdapter>((ref) {
  return SevenMoviesContentAdapter(
    baseUrl: ref.watch(appEnvProvider).sevenMoviesBaseUrl,
  );
});

/// KissKH catalog adapter (Asian dramas, best-effort scraping).
final Provider<KissKHContentAdapter> kissKHContentAdapterProvider =
    Provider<KissKHContentAdapter>((ref) {
  return KissKHContentAdapter();
});

/// The one and ONLY registry of external catalog adapters. Order encodes
/// preference: sources with verified, native playback come first so search
/// and merged rails lead with cards that actually play (KissKH resolves its
/// own HLS/MP4 endpoint); the TMDB proxy follows, then unverified HTML
/// mirrors. UI and repositories read through this provider, never by
/// constructing adapters directly.
final Provider<ContentSourceRegistry> contentSourceRegistryProvider =
    Provider<ContentSourceRegistry>((ref) {
  return ContentSourceRegistry(
    adapters: <ContentSourceAdapter>[
      ref.watch(kissKHContentAdapterProvider),
      ref.watch(fourMovieContentAdapterProvider),
      ref.watch(movieBoxOnlineContentAdapterProvider),
      ref.watch(sevenMoviesContentAdapterProvider),
    ],
  );
});
