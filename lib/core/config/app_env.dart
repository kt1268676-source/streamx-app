import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';

/// Loads StreamX runtime configuration from the `.env` asset.
///
/// Kept completely separate from UI and business logic (master rule 39).
/// Only PUBLIC values are ever expected here — Supabase URL + anon key and
/// the Phase 16 provider endpoints. Nothing in this file is a secret.
///
/// ROBUSTNESS CONTRACT (Phase 16): every provider endpoint carries a
/// built-in safe default, so a missing `.env` key or a renamed variable can
/// never break runtime execution — adapters simply fall back to the default.
class AppEnv {
  const AppEnv({
    required this.supabaseUrl,
    required this.supabaseAnonKey,
    this.tmdbBaseUrl = defaultTmdbBaseUrl,
    this.vidscrBaseUrl = defaultVidsrcBaseUrl,
    this.animeResolverUrl = defaultAnimeResolverUrl,
    this.animeResolverFallbackUrls = const <String>[],
    this.animeSaltBaseUrl = defaultAnimeSaltBaseUrl,
    this.animeWorldBaseUrl = defaultAnimeWorldBaseUrl,
    this.tmdbImageBaseUrl = defaultTmdbImageBaseUrl,
    this.fourMovieBaseUrl = defaultFourMovieBaseUrl,
    this.fourMovieStreamKey = defaultFourMovieStreamKey,
    this.movieBoxOnlineBaseUrl = defaultMovieBoxOnlineBaseUrl,
    this.sevenMoviesBaseUrl = defaultSevenMoviesBaseUrl,
    this.defaultLanguages = kDefaultLanguages,
  });

  static const String fileName = '.env';

  // ---------------------------------------------------------------------
  // Phase 16 provider endpoints — built-in defaults so the runtime NEVER
  // breaks when a key is missing or the .env asset fails to load.
  // ---------------------------------------------------------------------

  /// Movie + TV metadata provider base (read-only public API).
  static const String defaultTmdbBaseUrl = 'https://api.themoviedb.org/3';

  /// Movie/TV stream resolver base (embed-page routing, Phase 16 update to
  /// vidsrc.mov).
  static const String defaultVidsrcBaseUrl = 'https://vidsrc.mov/embed';

  /// Anime HLS resolver base (consumet-compatible API).
  static const String defaultAnimeResolverUrl = 'https://api.consumet.org';

  /// Regional Provider 1 — Anime Salt (Hindi/Tamil/Telugu dubbed anime).
  static const String defaultAnimeSaltBaseUrl = 'https://animesalt.cx';

  /// Regional Provider 2 — Anime World India (Hindi/Tamil/Telugu dubbed
  /// anime; automatic Provider-1 fallback target).
  static const String defaultAnimeWorldBaseUrl = 'https://watchanimeworld.one';

  /// Language tags standardized inside resolved video sources for the
  /// player language selector ('en' English / 'hi' Hindi).
  static const List<String> kDefaultLanguages = <String>['en', 'hi'];

  /// TMDB image CDN base (`TMDB_IMAGE_BASE_URL`), posters are appended as
  /// `<base>/w780/<poster_path>`.
  static const String defaultTmdbImageBaseUrl = 'https://image.tmdb.org/t/p';

  /// 4movie.in API origin (`FOUR_MOVIE_BASE_URL`).
  static const String defaultFourMovieBaseUrl = 'https://4movie.in';

  /// 4movie castle stream key (`FOUR_MOVIE_STREAM_KEY`).
  ///
  /// No credential-shaped fallback is published in the open-source client.
  /// Configure this value through a local ignored `.env`/CI secret only.
  static const String defaultFourMovieStreamKey = '';

  /// MovieBoxOnline origin (`MOVIEBOX_ONLINE_BASE_URL`).
  static const String defaultMovieBoxOnlineBaseUrl =
      'https://movieboxonline.net';

  /// 7movies origin (`SEVEN_MOVIES_BASE_URL`).
  static const String defaultSevenMoviesBaseUrl = 'https://7movies.ac';

  final String supabaseUrl;
  final String supabaseAnonKey;

  /// TMDb API base, e.g. `https://api.themoviedb.org/3`.
  final String tmdbBaseUrl;

  /// VidSrc embed base, e.g. `https://vidsrc.mov/embed`.
  final String vidscrBaseUrl;

  /// Anime HLS resolver base (consumet-style), e.g.
  /// `https://api.consumet.org`.
  final String animeResolverUrl;

  /// Mirror/fork fallbacks tried in order when the primary resolver is
  /// unreachable (comma-separated in .env: `ANIME_RESOLVER_FALLBACK_URLS`).
  final List<String> animeResolverFallbackUrls;

  /// Regional Provider 1 base — Anime Salt (`ANIME_SALT_BASE_URL`).
  final String animeSaltBaseUrl;

  /// Regional Provider 2 base — Anime World India
  /// (`ANIME_WORLD_BASE_URL`); automatic Provider-1 fallback target.
  final String animeWorldBaseUrl;

  /// TMDB image CDN base, e.g. `https://image.tmdb.org/t/p`.
  final String tmdbImageBaseUrl;

  /// 4movie.in API origin (`FOUR_MOVIE_BASE_URL`).
  final String fourMovieBaseUrl;

  /// 4movie castle stream key (`FOUR_MOVIE_STREAM_KEY`).
  final String fourMovieStreamKey;

  /// MovieBoxOnline origin (`MOVIEBOX_ONLINE_BASE_URL`).
  final String movieBoxOnlineBaseUrl;

  /// 7movies origin (`SEVEN_MOVIES_BASE_URL`).
  final String sevenMoviesBaseUrl;

  /// Standardized language tags ('en', 'hi') for the player selector.
  final List<String> defaultLanguages;

  bool get isSupabaseConfigured =>
      supabaseUrl.isNotEmpty && supabaseAnonKey.isNotEmpty;

  bool get isVidsrcConfigured => vidscrBaseUrl.isNotEmpty;

  bool get isAnimeResolverConfigured => animeResolverUrl.isNotEmpty;

  /// Loads `.env` from the Flutter asset bundle.
  ///
  /// Never throws: if the file is missing or blank, the returned config
  /// keeps the Supabase keys empty (unconfigured → graceful degradation)
  /// while provider endpoints retain their built-in defaults.
  static Future<AppEnv> load() async {
    try {
      await dotenv.load(fileName: fileName);
    } on Object catch (error) {
      debugPrint('[StreamX] Could not load $fileName: $error');
      return const AppEnv(supabaseUrl: '', supabaseAnonKey: '');
    }

    final String? url = dotenv.maybeGet('SUPABASE_URL')?.trim();
    final String? anonKey = dotenv.maybeGet('SUPABASE_ANON_KEY')?.trim();

    return AppEnv(
      supabaseUrl: (url == null || url.isEmpty) ? '' : url,
      supabaseAnonKey: (anonKey == null || anonKey.isEmpty) ? '' : anonKey,
      tmdbBaseUrl: _cleanUrl(dotenv.maybeGet('TMDB_BASE_URL')) ??
          defaultTmdbBaseUrl,
      vidscrBaseUrl: _cleanUrl(dotenv.maybeGet('VIDSRC_BASE_URL')) ??
          defaultVidsrcBaseUrl,
      animeResolverUrl: _cleanUrl(dotenv.maybeGet('ANIME_RESOLVER_URL')) ??
          defaultAnimeResolverUrl,
      animeResolverFallbackUrls: _splitList(
        dotenv.maybeGet('ANIME_RESOLVER_FALLBACK_URLS'),
      ),
      animeSaltBaseUrl: _cleanUrl(dotenv.maybeGet('ANIME_SALT_BASE_URL')) ??
          defaultAnimeSaltBaseUrl,
      animeWorldBaseUrl: _cleanUrl(dotenv.maybeGet('ANIME_WORLD_BASE_URL')) ??
          defaultAnimeWorldBaseUrl,
      tmdbImageBaseUrl: _cleanUrl(dotenv.maybeGet('TMDB_IMAGE_BASE_URL')) ??
          defaultTmdbImageBaseUrl,
      fourMovieBaseUrl: _cleanUrl(dotenv.maybeGet('FOUR_MOVIE_BASE_URL')) ??
          defaultFourMovieBaseUrl,
      fourMovieStreamKey:
          _cleanText(dotenv.maybeGet('FOUR_MOVIE_STREAM_KEY')) ??
              defaultFourMovieStreamKey,
      movieBoxOnlineBaseUrl:
          _cleanUrl(dotenv.maybeGet('MOVIEBOX_ONLINE_BASE_URL')) ??
              defaultMovieBoxOnlineBaseUrl,
      sevenMoviesBaseUrl: _cleanUrl(dotenv.maybeGet('SEVEN_MOVIES_BASE_URL')) ??
          defaultSevenMoviesBaseUrl,
      defaultLanguages: () {
        final List<String> languages =
            _splitList(dotenv.maybeGet('DEFAULT_LANGUAGES'));
        return languages.isEmpty ? kDefaultLanguages : languages;
      }(),
    );
  }

  /// Trims a plain (non-URL) value; blank/null → null (caller applies its
  /// default).
  static String? _cleanText(String? raw) {
    if (raw == null) return null;
    final String trimmed = raw.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  /// Trims and strips a trailing slash; blank/null → null (caller applies
  /// its default).
  static String? _cleanUrl(String? raw) {
    if (raw == null) return null;
    final String trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    return trimmed.endsWith('/')
        ? trimmed.substring(0, trimmed.length - 1)
        : trimmed;
  }

  /// Splits a comma-separated env value into trimmed, non-empty entries.
  static List<String> _splitList(String? raw) {
    if (raw == null || raw.trim().isEmpty) return const <String>[];
    return raw
        .split(',')
        .map((String entry) => entry.trim())
        .where((String entry) => entry.isNotEmpty)
        .toList();
  }
}
