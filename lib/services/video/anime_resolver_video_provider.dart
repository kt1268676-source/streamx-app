import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../models/resolved_video_source.dart';
import '../../models/video_source.dart';
import 'video_provider.dart';

/// Function-shape indirection so tests can inject a fake resolver without
/// any real network I/O.
typedef AnimeResolverFetcher =
    Future<String> Function(Uri url, Map<String, String> headers);

/// Phase 16 anime stream adapter — resolves catalog references through an
/// active HLS (consumet-style) resolver and returns a real `.m3u8` target.
///
/// Catalog route (provider-neutral): anime `provider_reference` is an
/// opaque key for this adapter, typically `anime:<episodeId>` or the raw
/// episode id; anything non-empty is treated as the upstream episode key.
///
/// FALLBACK CONTRACT (env-driven, never breaks runtime):
///  1. Primary base `ANIME_RESOLVER_URL` is tried first;
///  2. every `ANIME_RESOLVER_FALLBACK_URLS` mirror/fork is tried in order;
///  3. if every base fails, a typed [SourceUnavailableException] is thrown
///     (the player shows its retry state — nothing crashes).
///
/// The JSON response shape is deliberately tolerated: the adapter walks the
/// whole decoded JSON tree and picks the first `.m3u8` string it finds, so
/// minor upstream schema shifts (sources/sourcesList/headers wrappers,
/// renamed fields) cannot break resolution.
final class AnimeResolverVideoProvider extends VideoProvider {
  AnimeResolverVideoProvider({required this.resolverUrls});

  /// Default consumet base when no env value is supplied.
  static const String kDefaultAnimeResolverUrl = 'https://api.consumet.org';

  /// Trimmed bases (primary first, then mirrors) — from env config.
  final List<String> resolverUrls;

  /// Test seam: overridable fetcher (defaults to real HTTP).
  AnimeResolverFetcher fetcher = _defaultFetcher;

  static Future<String> _defaultFetcher(
    Uri url,
    Map<String, String> headers,
  ) async {
    final http.Response response = await http.get(url, headers: headers);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw FormatException('HTTP ${response.statusCode} from $url');
    }
    // Guard against non-JSON bodies — decode failing is handled as
    // unavailable upstream, never as a crash.
    return response.body;
  }

  @override
  String get id => 'anime_hls';

  @override
  Future<ResolvedVideoSource> resolve({required VideoSource source}) async {
    final String reference = source.providerReference.trim();
    if (reference.isEmpty) {
      throw const MalformedSourceException(
        'anime_hls reference is empty — expected the episode resolver key',
      );
    }
    if (resolverUrls.isEmpty) {
      throw const SourceUnavailableException(
        'No anime resolver base configured',
      );
    }

    // The exact upstream path can evolve; keep the resolver contract on
    // `/anime/<key>` of the consumet-style API.
    final String episodeKey = Uri.encodeComponent(reference);
    final Map<String, String> headers = const <String, String>{
      'Accept': 'application/json',
    };

    Object? lastError;
    for (final String base in resolverUrls) {
      final Uri url = Uri.parse('$base/anime/$episodeKey');
      try {
        final String body = await fetcher(url, headers);
        final String? m3u8 = findFirstM3u8(_decode(body));
        if (m3u8 == null) {
          throw const FormatException('resolver response has no .m3u8 link');
        }
        return ResolvedVideoSource(
          sourceId: source.id,
          playbackUrl: m3u8,
          streamType: StreamType.hls,
          quality: source.quality,
          language: source.language,
        );
      } on Object catch (error) {
        lastError = error; // mirror/fork fallback continues.
      }
    }

    throw SourceUnavailableException(
      'All anime resolver bases failed (${lastError ?? 'unknown error'})',
    );
  }

  Object? _decode(String body) {
    try {
      return jsonDecode(body);
    } on FormatException {
      return null;
    }
  }

  /// Depth-first search through any JSON shape for the first `.m3u8`
  /// string. Accepts maps, lists, and relative fragments by passing them
  /// through untouched — the player engine handles absolute/relative HUDs.
  ///
  /// Public so the regional multi-provider adapter (Phase 19) reuses the
  /// exact same tolerant walker instead of duplicating the logic.
  static String? findFirstM3u8(Object? node) {
    if (node is String) {
      return node.contains('.m3u8') ? node : null;
    }
    if (node is Map) {
      for (final Object? value in node.values) {
        final String? found = findFirstM3u8(value);
        if (found != null) return found;
      }
    }
    if (node is List) {
      for (final Object? value in node) {
        final String? found = findFirstM3u8(value);
        if (found != null) return found;
      }
    }
    return null;
  }

  /// Convenience factory building the resolver list from env-loaded config:
  /// primary plus mirrors, trimming slashes and dropping blank entries.
  static List<String> resolverUrlsFrom({
    required String primary,
    List<String> fallbacks = const <String>[],
  }) {
    return <String>[primary, ...fallbacks]
        .map((String url) => url.trim())
        .where((String url) => url.isNotEmpty)
        .map((String url) =>
            url.endsWith('/') ? url.substring(0, url.length - 1) : url)
        .toList();
  }
}
