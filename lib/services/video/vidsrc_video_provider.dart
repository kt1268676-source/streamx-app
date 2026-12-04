import '../../models/resolved_video_source.dart';
import '../../models/video_source.dart';
import 'video_provider.dart';

/// Phase 16 movie/TV stream adapter — routes to the VidSrc embed base.
///
/// Catalog `provider_reference` syntax (provider-neutral, decided at admin
/// entry time):
///
///   * movie:  `movie:<tmdbId>`            → `{base}/movie/{tmdbId}`
///   * tv:     `tv:<tmdbId>:<s>:<e>`       → `{base}/tv/{tmdbId}/{s}/{e}`
///   * slash-form aliases are accepted too: `movie/{id}`, `tv/{id}/{s}/{e}`
///
/// The base URL comes from env config ([VidsrcVideoProvider.vidscrBaseUrl],
/// default `https://vidsrc.mov/embed`) — never hardcoded at call sites, so
/// a domain shift is a one-line `.env` change.
///
/// Output is an [StreamType.embed] target: the player already renders embed
/// stream platforms gracefully (see player_screen `_embedOnly` panel), and
/// the resolver chain stays provider-neutral — no raw URL ever touches the
/// catalog tables or this adapter's inputs.
final class VidsrcVideoProvider extends VideoProvider {
  const VidsrcVideoProvider({this.vidscrBaseUrl = kDefaultVidsrcEmbedBase});

  /// Default base when no env value is supplied; overridable for tests and
  /// future domain shifts.
  static const String kDefaultVidsrcEmbedBase = 'https://vidsrc.mov/embed';

  /// Trimmed, slash-stripped base, e.g. `https://vidsrc.mov/embed`.
  final String vidscrBaseUrl;

  @override
  String get id => 'vidsrc';

  @override
  Future<ResolvedVideoSource> resolve({required VideoSource source}) async {
    final String reference = source.providerReference.trim();
    if (reference.isEmpty) {
      throw const MalformedSourceException(
        'VidSrc reference is empty (expected movie:<tmdbId> or tv:<tmdbId>:<s>:<e>)',
      );
    }

    final String path = _buildEmbedPath(reference);
    final String url = '$vidscrBaseUrl$path';

    return ResolvedVideoSource(
      sourceId: source.id,
      playbackUrl: url,
      streamType: StreamType.embed,
      quality: source.quality,
      language: source.language,
    );
  }

  /// Turns a normalized reference into the embed path (`/movie/{id}` or
  /// `/tv/{id}/{s}/{e}`). Throws [MalformedSourceException] for anything
  /// unparseable so upstream failures stay typed and uniform.
  String _buildEmbedPath(String reference) {
    // Accept both ':'-separated ('tv:123:1:4') and '/'-separated
    // ('tv/123/1/4') catalog references.
    final String normalized = reference.replaceAll('/', ':');

    final RegExp moviePattern = RegExp(r'^movie:(\d+)$', caseSensitive: false);
    final RegExp tvPattern = RegExp(
      r'^tv:(\d+):(\d+):(\d+)$',
      caseSensitive: false,
    );

    final RegExpMatch? movieMatch = moviePattern.firstMatch(normalized);
    if (movieMatch != null) {
      return '/movie/${movieMatch.group(1)}';
    }

    final RegExpMatch? tvMatch = tvPattern.firstMatch(normalized);
    if (tvMatch != null) {
      return '/tv/${tvMatch.group(1)}/${tvMatch.group(2)}/${tvMatch.group(3)}';
    }

    throw MalformedSourceException(
      'VidSrc reference "$reference" is not a movie:<tmdbId> or '
      'tv:<tmdbId>:<s>:<e> reference',
    );
  }
}
