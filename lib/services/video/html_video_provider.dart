import '../../models/resolved_video_source.dart';
import '../../models/video_source.dart';
import '../content/content_http_client.dart';
import '../content/content_source.dart';
import '../content/html_listing_parser.dart';
import 'video_provider.dart';

/// Playback adapter for the HTML-hosted catalog sources (MovieBoxOnline,
/// 7movies).
///
/// Unlike [FourMovieVideoProvider] (JSON castle API), these hosts serve a
/// watch page whose playable candidates (HLS / MP4 / embed iframes) must be
/// extracted at resolve time via the shared [HtmlListingParser]. The parsed
/// candidate (HLS first) becomes the [ResolvedVideoSource] handed to the
/// player — no raw URL ever leaves the provider layer.
///
/// Failures stay typed ([SourceUnavailableException] / [MalformedSourceException]).
final class HtmlVideoProvider extends VideoProvider {
  HtmlVideoProvider({
    required this.sourceId,
    required this.baseUrl,
    ContentHttpClient? httpClient,
    HtmlListingParser? parser,
  })  : _http = httpClient ?? ContentHttpClient(),
        _parser = parser ?? const HtmlListingParser();

  /// Catalog source id this provider serves, e.g. `'movieboxonline'`.
  final String sourceId;

  /// Env-configured site origin, e.g. `https://movieboxonline.net`.
  final String baseUrl;

  final ContentHttpClient _http;
  final HtmlListingParser _parser;

  @override
  String get id => sourceId;

  @override
  Future<ResolvedVideoSource> resolve({required VideoSource source}) async {
    final String mediaId = _mediaId(source.providerReference);
    final Uri uri = Uri.tryParse(mediaId) ?? Uri.parse(baseUrl).resolve(mediaId);

    final String html;
    try {
      html = await _http.getText(uri);
    } on ContentSourceException catch (error) {
      throw switch (error) {
        ContentSourceNotFoundException() =>
          const SourceUnavailableException('Watch page not found.'),
        ContentSourceUnavailableException() =>
          SourceUnavailableException(error.message),
        ContentSourceParseException() =>
          const MalformedSourceException('Watch page is not parseable.'),
        _ => SourceUnavailableException(error.message),
      };
    }

    final List<HtmlStreamCandidate> candidates = _parser
        .extractStreams(html, baseUri: uri);
    if (candidates.isEmpty) {
      throw SourceUnavailableException(
        'No playable stream found on $uri',
      );
    }

    final HtmlStreamCandidate candidate = candidates.first;
    return ResolvedVideoSource(
      sourceId: source.id,
      playbackUrl: candidate.url,
      streamType: candidate.streamType,
      quality: source.quality,
      language: source.language,
    );
  }

  /// Provider references look like `movie:<id>` / `tv:<id>`; HTML sources
  /// carry the full watch-page URL as the media id
  /// (`movie:https://host/movie/1`). Strip the kind prefix.
  String _mediaId(String raw) {
    final int firstColon = raw.indexOf(':');
    if (firstColon < 0) return raw;
    final String kind = raw.substring(0, firstColon);
    if (kind != 'movie' && kind != 'tv') return raw;
    return raw.substring(firstColon + 1);
  }
}
