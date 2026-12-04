import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../services/video/anime_resolver_video_provider.dart';
import '../../services/video/dev_video_provider.dart';
import '../../services/video/four_movie_video_provider.dart';
import '../../services/video/kisskh_video_provider.dart';
import '../../services/video/html_video_provider.dart';
import '../../services/video/regional_anime_video_provider.dart';
import '../../services/video/video_provider.dart';
import '../../services/video/video_resolution_service.dart';
import '../../services/video/vidsrc_video_provider.dart';
import '../config/app_env.dart';
import 'backend_providers.dart';

/// Stand-in adapter exposing the dev/demo resolution path. Overridable in
/// tests and replaceable wholesale when hosting phases land.
final Provider<VideoProvider> devVideoAdapterProvider =
    Provider<VideoProvider>((ref) => const DevVideoProvider());

/// Phase 16 movie/TV adapter: routes references to the VidSrc embed base
/// configured in `.env` (`VIDSRC_BASE_URL`). Env values arrive through
/// [appEnvProvider] (overridden in main.dart with the loaded env).
final Provider<VidsrcVideoProvider> vidsrcVideoAdapterProvider =
    Provider<VidsrcVideoProvider>((ref) {
  return VidsrcVideoProvider(
    vidscrBaseUrl: ref.watch(appEnvProvider).vidscrBaseUrl,
  );
});

/// Phase 16 anime adapter: resolves through the consumet-style HLS resolver
/// (`ANIME_RESOLVER_URL` + `ANIME_RESOLVER_FALLBACK_URLS` mirrors).
final Provider<AnimeResolverVideoProvider> animeResolverVideoAdapterProvider =
    Provider<AnimeResolverVideoProvider>((ref) {
  final AppEnv env = ref.watch(appEnvProvider);
  return AnimeResolverVideoProvider(
    resolverUrls: AnimeResolverVideoProvider.resolverUrlsFrom(
      primary: env.animeResolverUrl,
      fallbacks: env.animeResolverFallbackUrls,
    ),
  );
});

/// Phase 19 REGIONAL anime adapter (Hindi/Tamil/Telugu dubbed anime):
/// ONE composite instance serves BOTH regional provider ids. Its route
/// order encodes the product fallback contract — Provider 1 (Anime Salt,
/// `ANIME_SALT_BASE_URL`) is tried first; missing episode, inactive row,
/// failed request or unscannable body automatically falls through to
/// Provider 2 (Anime World India, `ANIME_WORLD_BASE_URL`).
final Provider<RegionalAnimeVideoProvider> regionalAnimeVideoAdapterProvider =
    Provider<RegionalAnimeVideoProvider>((ref) {
  final AppEnv env = ref.watch(appEnvProvider);
  return RegionalAnimeVideoProvider(
    routes: RegionalAnimeVideoProvider.routesFrom(
      saltBaseUrl: env.animeSaltBaseUrl,
      worldBaseUrl: env.animeWorldBaseUrl,
    ),
  );
});

/// Step 1 external-content adapter: resolves the `4movie` provider reference
/// (`movie:<tmdbId>` / `tv:<tmdbId>:s<N>:e<N>`) through 4movie's castle API
/// and returns its HLS stream. Endpoints come from `.env`
/// (`FOUR_MOVIE_BASE_URL`, `FOUR_MOVIE_STREAM_KEY`).
final Provider<FourMovieVideoProvider> fourMovieVideoAdapterProvider =
    Provider<FourMovieVideoProvider>((ref) {
  final AppEnv env = ref.watch(appEnvProvider);
  return FourMovieVideoProvider(
    baseUrl: env.fourMovieBaseUrl,
    streamKey: env.fourMovieStreamKey,
  );
});

/// Step 1 external-content adapter: resolves the `kisskh` provider reference
/// (`drama:<id>`) — best-effort via 4movie castle + dev-demo fallback.
final Provider<KissKHVideoProvider> kisskhVideoAdapterProvider =
    Provider<KissKHVideoProvider>((ref) {
  return KissKHVideoProvider();
});

/// Step 1 HTML playback adapter: MovieBoxOnline watch pages. The source id
/// (`movieboxonline`) keys the resolution service so the provider-neutral
/// `VideoSource.provider` produced for external cards routes here.
final Provider<HtmlVideoProvider> movieBoxOnlineVideoAdapterProvider =
    Provider<HtmlVideoProvider>((ref) {
  final AppEnv env = ref.watch(appEnvProvider);
  return HtmlVideoProvider(
    sourceId: 'movieboxonline',
    baseUrl: env.movieBoxOnlineBaseUrl,
  );
});

/// Step 1 HTML playback adapter: 7movies watch pages (same contract).
final Provider<HtmlVideoProvider> sevenMoviesVideoAdapterProvider =
    Provider<HtmlVideoProvider>((ref) {
  final AppEnv env = ref.watch(appEnvProvider);
  return HtmlVideoProvider(
    sourceId: '7movies',
    baseUrl: env.sevenMoviesBaseUrl,
  );
});

/// The one and ONLY registry of real video host adapters, keyed by the
/// `video_sources.provider` column value.
///
/// Hosting integrations (master plan rule) register here and NOWHERE else —
/// UI, models, watch history, rewards and VIP logic are never touched
/// during provider migration. The dev adapter stays wired as the fallback
/// for unknown providers so demo/test runs keep working.
final Provider<VideoResolutionService> videoResolutionServiceProvider =
    Provider<VideoResolutionService>((ref) {
  return VideoResolutionService(
    adapters: <String, VideoProvider>{
      // Phase 16 production adapters:
      // Phase 19 CONFIG: VidSrc is DISABLED in the active resolver chain —
      // anime requests route DIRECTLY to the regional providers below.
      // The adapter class + vidsrcVideoAdapterProvider stay available for
      // a one-line re-enable if a working embed mirror returns.
      // 'vidsrc': ref.watch(vidsrcVideoAdapterProvider),
      'anime_hls': ref.watch(animeResolverVideoAdapterProvider),
      // Phase 19 regional anime (Hindi/Tamil/Telugu dubbed). BOTH base
      // source ids share the ONE composite adapter — it resolves
      // provider-neutrally: Anime Salt first, then Anime World India.
      'animesalt': ref.watch(regionalAnimeVideoAdapterProvider),
      'animeworldindia': ref.watch(regionalAnimeVideoAdapterProvider),
      // Step 1 external catalog playback.
      '4movie': ref.watch(fourMovieVideoAdapterProvider),
      'kisskh': ref.watch(kisskhVideoAdapterProvider),
      // Step 1 HTML-hosted sources (MovieBoxOnline / 7movies watch pages).
      'movieboxonline': ref.watch(movieBoxOnlineVideoAdapterProvider),
      '7movies': ref.watch(sevenMoviesVideoAdapterProvider),
      // Future adapters register here:
      // 'r2':  CloudflareR2VideoProvider(...),
      // 'mux': MuxVideoProvider(...),
    },
    fallbackAdapter: ref.watch(devVideoAdapterProvider),
  );
});
