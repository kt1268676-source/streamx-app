import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../models/resolved_video_source.dart';
import '../../models/video_source.dart';
import 'anime_resolver_video_provider.dart';
import 'video_provider.dart';

/// Phase 19 — multi-provider REGIONAL anime adapter for Hindi, Tamil and
/// Telugu dubbed anime content.
///
/// Catalog registration (provider `video_sources.provider` values):
///   * `'animesalt'`        — Anime Salt base ⟨https://animesalt.cx/⟩
///   * `'animeworldindia'`  — Anime World India base ⟨https://watchanimeworld.one/⟩
///
/// BOTH ids share this ONE composite adapter instance (registered in the
/// adapter registry under both keys), keeping the `video_sources` rows
/// provider-labeled while the resolution itself stays provider-NEUTRAL.
///
/// FALLBACK CONTRACT (product requirement): an episode resolution walks
/// the configured routes in order — Provider 1 (ANIME_SALT_BASE_URL)
/// first; if the episode is missing (no stream link on the page), the
/// row is inactive upstream, the HTTP call fails or the shape cannot be
/// scanned, Provider 2 (ANIME_WORLD_BASE_URL) takes over automatically.
/// Only when EVERY configured route fails is a typed
/// [SourceUnavailableException] raised — the player renders its retry
/// panel, nothing ever crashes.
///
/// Reference key format (provider-neutral, DB rows carry this):
///   `anime:<slug>-s<SS>e<EE>`  e.g. `anime:frieren-s01e01`
/// The adapter parses slug + season + episode and maps them onto each
/// provider's URL convention (Anime Salt: `/episode/<slug>-<S>x<E>/`,
/// Anime World India: `/series/<slug>-season-<S>-episode-<E>/` and the
/// verifier page fallbacks).
///
/// Shape tolerance mirrors Phase 16: the fetched JSON/HTML body is walked
/// depth-first (via `AnimeResolverVideoProvider.findFirstM3u8`) so upstream
/// schema shifts, iframe players or renamed fields cannot break
/// resolution. When only a page-embedded player is found (no direct
/// `.m3u8`), the iframe URL is surfaced as [StreamType.embed] — the
/// player already has an embed panel for that contract.
final class RegionalAnimeVideoProvider extends VideoProvider {
  RegionalAnimeVideoProvider({required this.routes})
    : assert(routes.isNotEmpty, 'at least one regional route is required');

  /// Ordered regional routes — index 0 is Provider 1 (Anime Salt),
  /// index 1 is Provider 2 (Anime World India), then any future mirrors.
  final List<RegionalAnimeRoute> routes;

  /// Test seam: overridable fetcher (defaults to real HTTP). Same shape
  /// as the Phase 16 resolver seam so both adapters share fakes.
  AnimeResolverFetcher fetcher = _defaultFetcher;

  static Future<String> _defaultFetcher(
    Uri url,
    Map<String, String> headers,
  ) async {
    final http.Response response = await http.get(url, headers: headers);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw FormatException('HTTP ${response.statusCode} from $url');
    }
    return response.body;
  }

  /// Adapter identity for diagnostics — the RESOLUTION itself is neutral
  /// and routes across both providers regardless of which row id entered.
  static const List<String> supportedProviderIds = <String>[
    'animesalt',
    'animeworldindia',
  ];

  @override
  String get id => 'anime_regional';

  @override
  Future<ResolvedVideoSource> resolve({required VideoSource source}) async {
    final String reference = source.providerReference.trim();
    final EpisodeKey? key = EpisodeKey.tryParse(reference);
    if (reference.isEmpty || key == null) {
      throw const MalformedSourceException(
        'regional anime reference is empty — expected anime:<slug>-s<SS>e<EE>',
      );
    }

    final Map<String, String> headers = const <String, String>{
      'Accept': 'application/json, text/html',
    };

    Object? lastError;
    for (final RegionalAnimeRoute route in routes) {
      for (final Uri url in route.candidateUrls(key)) {
        try {
          final String body = await fetcher(url, headers);
          final String? m3u8 =
              AnimeResolverVideoProvider.findFirstM3u8(_decode(body)) ??
              RegionalAnimeVideoProvider.findFirstM3u8InHtml(body);
          if (m3u8 != null) {
            return ResolvedVideoSource(
              sourceId: source.id,
              playbackUrl: m3u8,
              streamType: StreamType.hls,
              quality: source.quality,
              language: source.language,
            );
          }
          // No direct manifest: surface the page's embedded player (if
          // any) as an embed-type result — the player has that panel.
          final String? embed = findFirstEmbedUrl(body);
          if (embed != null) {
            return ResolvedVideoSource(
              sourceId: source.id,
              playbackUrl: embed,
              streamType: StreamType.embed,
              quality: source.quality,
              language: source.language,
            );
          }
          // Page loaded but the episode is simply absent (no manifest and
          // no player) — treat as missing and fall through to Provider 2.
          lastError = const FormatException('episode missing on page');
        } on Object catch (error) {
          lastError = error; // Provider-2 fallback continues.
        }
      }
    }

    throw SourceUnavailableException(
      'All regional anime providers failed '
      '(${lastError ?? 'unknown error'})',
    );
  }

  Object? _decode(String body) {
    try {
      return jsonDecode(body);
    } on FormatException {
      return null;
    }
  }

  /// Scans raw HTML/text for the first direct `.m3u8` manifest string.
  /// Complements the JSON walker for episode pages that inline their
  /// player payload in script text.
  static String? findFirstM3u8InHtml(String body) {
    final RegExpMatch? match = RegExp(
      r'''[A-Za-z0-9_./:%?&=~-]{10,300}\.m3u8[^"\\']{0,120}''',
    ).firstMatch(body);
    if (match == null) return null;
    final String url = match.group(0)!;
    // Re-anchor to the scheme start when the greedy match ate a prefix.
    final int anchor = url.lastIndexOf('http');
    return anchor > 0 ? url.substring(anchor) : url;
  }

  /// Finds the first `<iframe src="…">`-embedded player URL (https or
  /// http) for pages that host third-party video players instead of
  /// direct manifests. Anchored to actual iframe tags — random page
  /// links (logos, socials) are never mistaken for players.
  static String? findFirstEmbedUrl(String body) {
    final RegExpMatch? match = RegExp(
      r'''<iframe[^>]*\bsrc=["']?(https?://[^"' >\s]+)''',
      caseSensitive: false,
    ).firstMatch(body);
    if (match == null) return null;
    final String url = match.group(1)!;
    return Uri.tryParse(url) == null ? null : url;
  }

  /// Builds the ordered route list from env config — Provider 1 (Anime
  /// Salt) first, Provider 2 (Anime World India) second; blank bases are
  /// dropped and every base is trimmed + slash-stripped so a misconfigured
  /// key can never kill the chain or produce double-slash URLs.
  static List<RegionalAnimeRoute> routesFrom({
    required String saltBaseUrl,
    required String worldBaseUrl,
  }) {
    String clean(String raw) {
      final String trimmed = raw.trim();
      return trimmed.endsWith('/')
          ? trimmed.substring(0, trimmed.length - 1)
          : trimmed;
    }

    return <RegionalAnimeRoute>[
      RegionalAnimeRoute.animeSalt(baseUrl: clean(saltBaseUrl)),
      RegionalAnimeRoute.animeWorldIndia(baseUrl: clean(worldBaseUrl)),
    ].where(
      (RegionalAnimeRoute route) => route.baseUrl.isNotEmpty,
    ).toList();
  }
}

/// One regional provider's identity + episode-URL convention.
final class RegionalAnimeRoute {
  const RegionalAnimeRoute({
    required this.id,
    required this.label,
    required this.baseUrl,
    required this.candidatePaths,
  });

  /// `video_sources.provider` value this route was registered for.
  final String id;

  /// Human label for diagnostics (never surfaces in the player UI).
  final String label;

  /// Trimmed base without trailing slash (e.g. `https://animesalt.cx`).
  final String baseUrl;

  /// Path templates relative to [baseUrl]; `{slug}`, `{s}` and `{e}` are
  /// substituted from the parsed episode key. Most specific first.
  final List<String> candidatePaths;

  /// Anime Salt — Hindi/Tamil/Telugu dubbed anime (Provider 1).
  /// Episode pages follow `/episode/<slug>-<S>x<E>/`.
  factory RegionalAnimeRoute.animeSalt({required String baseUrl}) {
    return RegionalAnimeRoute(
      id: 'animesalt',
      label: 'Anime Salt',
      baseUrl: baseUrl,
      candidatePaths: const <String>[
        '/episode/{slug}-{s}x{e}/',
        '/series/{slug}/',
      ],
    );
  }

  /// Anime World India — Hindi/Tamil/Telugu dubbed anime (Provider 2).
  /// WordPress-style season/episode URLs with tolerant aliases.
  factory RegionalAnimeRoute.animeWorldIndia({required String baseUrl}) {
    return RegionalAnimeRoute(
      id: 'animeworldindia',
      label: 'Anime World India',
      baseUrl: baseUrl,
      candidatePaths: const <String>[
        '/series/{slug}-season-{s}-episode-{e}/',
        '/series/{slug}-season-{s}-ep-{e}/',
        '/episode/{slug}-{s}x{e}/',
        '/series/{slug}/',
      ],
    );
  }

  /// Concrete candidate URLs, most specific first.
  List<Uri> candidateUrls(EpisodeKey key) {
    final String slug = Uri.encodeComponent(key.slug);
    return candidatePaths
        .map(
          (String path) => path
              .replaceAll('{slug}', slug)
              .replaceAll('{s}', key.season.toString())
              .replaceAll('{e}', key.episode.toString()),
        )
        .map((String path) => Uri.parse('$baseUrl$path'))
        .toList();
  }
}

/// Parsed provider-neutral episode key: `anime:<slug>-s<SS>e<EE>`.
final class EpisodeKey {
  const EpisodeKey({
    required this.slug,
    required this.season,
    required this.episode,
  });

  final String slug;
  final int season;
  final int episode;

  /// Parses `anime:<slug>-s01e01` (and the alias form without the `anime:`
  /// namespace). Returns null for anything that does not carry a full
  /// S/E key — regional playback is always episode-scoped.
  static EpisodeKey? tryParse(String raw) {
    final String value = raw.trim();
    if (value.isEmpty) return null;
    final RegExpMatch? match = RegExp(
      r'^(?:anime:)?(.+?)-s(\d{1,2})e(\d{1,3})$',
      caseSensitive: false,
    ).firstMatch(value);
    if (match == null) return null;
    final int? season = int.tryParse(match.group(2)!);
    final int? episode = int.tryParse(match.group(3)!);
    if (season == null || episode == null) return null;
    return EpisodeKey(
      slug: match.group(1)!,
      season: season,
      episode: episode,
    );
  }
}
