import '../../core/constants/language_codes.dart';
import '../../models/resolved_video_source.dart';
import '../../models/video_source.dart';
import '../content/content_http_client.dart';
import '../content/content_source.dart';
import 'video_provider.dart';

/// Playback adapter for 4movie.in.
///
/// Catalog rows store a provider-neutral reference (`movie:<tmdbId>` or
/// `tv:<tmdbId>[:s<N>][:e<N>]`). This adapter turns it into the site's
/// `/api/castle` JSON call and returns the first matching HLS stream:
///
/// ```json
/// {"ok":true,"streams":[{"language":"hi","languageName":"Hindi",
///   "quality":"720p","url":"https://.../hls-proxy?...",
///   "rawUrl":"https://.../index.m3u8?Expires=..."}]}
/// ```
///
/// The `rawUrl` signature is short-lived; [ResolvedVideoSource.expiresAt]
/// carries its `Expires` timestamp so the service never feeds a stale link
/// to the player.
final class FourMovieVideoProvider extends VideoProvider {
  FourMovieVideoProvider({
    required this.baseUrl,
    required this.streamKey,
    ContentHttpClient? httpClient,
  }) : _http = httpClient ?? ContentHttpClient();

  static const String kDefaultBaseUrl = 'https://4movie.in';
  /// No credential-shaped fallback is shipped in the public client.
  static const String kDefaultStreamKey = '';

  /// API origin, e.g. `https://4movie.in`.
  final String baseUrl;

  /// Castle API key from `.env` (`FOUR_MOVIE_STREAM_KEY`).
  final String streamKey;

  final ContentHttpClient _http;

  @override
  String get id => '4movie';

  @override
  Future<ResolvedVideoSource> resolve({required VideoSource source}) async {
    final _CastleRef ref = _parseReference(source.providerReference);

    final Uri url = Uri.parse(baseUrl).replace(
      path: '/api/castle',
      queryParameters: <String, String>{
        'tmdb': ref.id,
        'type': ref.tv ? 'tv' : 'movie',
        'season': '${ref.season}',
        'episode': '${ref.episode}',
        'key': streamKey,
      },
    );

    final Object? json;
    try {
      json = await _http.getJson(url);
    } on ContentSourceNotFoundException catch (error) {
      throw SourceUnavailableException(error.message);
    } on ContentSourceUnavailableException catch (error) {
      throw SourceUnavailableException(error.message);
    } on ContentSourceParseException catch (error) {
      throw MalformedSourceException(error.message);
    }

    if (json is! Map<String, dynamic>) {
      throw const MalformedSourceException(
        '4movie returned a non-object castle payload',
      );
    }
    if (json['ok'] != true) {
      throw SourceUnavailableException(
        '4movie rejected the request for ${source.providerReference}: '
        '${json['error'] ?? 'unknown error'}',
      );
    }

    final Object? rawStreams = json['streams'];
    if (rawStreams is! List) {
      throw const MalformedSourceException(
        '4movie castle payload has no streams list',
      );
    }

    final List<Map<String, dynamic>> streams = rawStreams
        .whereType<Map<String, dynamic>>()
        .where((Map<String, dynamic> stream) {
          final Object? playUrl = stream['url'];
          return playUrl is String && playUrl.trim().isNotEmpty;
        })
        .toList(growable: false);

    if (streams.isEmpty) {
      throw SourceUnavailableException(
        '4movie returned no playable streams for ${source.providerReference}',
      );
    }

    final Map<String, dynamic> selected = _select(streams, source.language);
    final String proxyUrl = selected['url'] as String;
    final String? rawCandidate = selected['rawUrl'] as String?;
    // The castle rawUrl is the upstream CDN manifest and is verified to
    // return 200; the worker proxy is frequently rate-limited (Cloudflare
    // 429 / 1027) which used to leave movies and donghua stuck buffering.
    // Castle returns the same signed rawUrl for every audio language (the
    // file itself carries one audio track), so there is nothing to gain by
    // routing playback through the proxy. Prefer raw and fall back to the
    // proxy only when no raw URL was advertised.
    final String playbackUrl =
        (rawCandidate != null && rawCandidate.trim().isNotEmpty)
            ? rawCandidate
            : proxyUrl;

    return ResolvedVideoSource(
      sourceId: source.id,
      playbackUrl: playbackUrl,
      streamType: _streamType(selected, playbackUrl),
      quality: (selected['quality'] as String?) ?? source.quality,
      language:
          ((selected['languageName'] as String?) ?? source.language)
              .toLowerCase(),
      expiresAt: _expiryFrom(playbackUrl),
      audioTracks: _audioTracks(streams),
      subtitleTracks: _subtitleTracks(selected),
    );
  }

  /// Every distinct audio language castle offers for this title. The player
  /// renders these as language chips and re-resolves with the chosen tag.
  List<AudioTrackOption> _audioTracks(List<Map<String, dynamic>> streams) {
    final List<AudioTrackOption> tracks = <AudioTrackOption>[];
    final Set<String> seen = <String>{};
    for (final Map<String, dynamic> stream in streams) {
      final String tag = (stream['language'] as String?)?.trim() ?? '';
      if (tag.isEmpty || !seen.add(tag)) continue;
      final String label = (stream['languageName'] as String?)?.trim() ?? '';
      tracks.add(
        AudioTrackOption(
          language: tag,
          label: label.isEmpty ? tag.toUpperCase() : label,
        ),
      );
    }
    return tracks;
  }

  /// Castle subtitle entries (`{lang, label, url}`) for the selected stream.
  /// URLs may be origin-relative (`/api/hls-proxy?...`) — resolve them
  /// against [baseUrl] so the player can fetch them directly.
  List<SubtitleTrackOption> _subtitleTracks(Map<String, dynamic> stream) {
    final Object? raw = stream['subtitles'];
    if (raw is! List) return const <SubtitleTrackOption>[];

    final List<SubtitleTrackOption> tracks = <SubtitleTrackOption>[];
    final Set<String> seen = <String>{};
    for (final Object? item in raw) {
      if (item is! Map) continue;
      final String rawUrl = ((item['url'] as String?) ?? '').trim();
      if (rawUrl.isEmpty) continue;
      final String absolute = _absoluteUrl(rawUrl);
      if (!seen.add(absolute)) continue;
      final String language =
          ((item['lang'] as String?) ?? '').trim().toLowerCase();
      final String label = ((item['label'] as String?) ?? '').trim();
      tracks.add(
        SubtitleTrackOption(
          language: language,
          label: label.isNotEmpty
              ? label
              : (language.isEmpty ? 'Subtitles' : language.toUpperCase()),
          url: absolute,
        ),
      );
    }
    return tracks;
  }

  String _absoluteUrl(String url) {
    final Uri? parsed = Uri.tryParse(url);
    if (parsed != null && parsed.hasScheme) return url;
    return Uri.parse(baseUrl).resolve(url).toString();
  }

  _CastleRef _parseReference(String raw) {
    final String trimmed = raw.trim();
    if (trimmed.isEmpty) {
      throw const MalformedSourceException(
        '4movie reference is empty — expected movie:<id> or tv:<id>',
      );
    }

    final List<String> parts = trimmed.split(':');
    int index = 0;
    bool tv = false;
    if (parts.first == 'movie' || parts.first == 'tv') {
      tv = parts.first == 'tv';
      index = 1;
    }
    if (parts.length <= index) {
      throw MalformedSourceException('4movie reference has no id: $trimmed');
    }

    final String id = parts[index];
    if (int.tryParse(id) == null) {
      throw MalformedSourceException(
        '4movie reference id is not numeric: $trimmed',
      );
    }

    int season = 1;
    int episode = 1;
    for (final String token in parts.skip(index + 1)) {
      final String lower = token.toLowerCase();
      if (lower.startsWith('s')) {
        season = int.tryParse(lower.substring(1)) ?? season;
      } else if (lower.startsWith('e')) {
        episode = int.tryParse(lower.substring(1)) ?? episode;
      }
    }

    return _CastleRef(id: id, tv: tv, season: season, episode: episode);
  }

  Map<String, dynamic> _select(
    List<Map<String, dynamic>> streams,
    String language,
  ) {
    final String wanted = language.trim().toLowerCase();
    if (wanted.isEmpty) return streams.first;

    final String wantedTag = standardizeLanguageTag(wanted, fallbackTag: wanted);
    for (final Map<String, dynamic> stream in streams) {
      final String? name =
          (stream['languageName'] as String?)?.toLowerCase().trim();
      final String tag =
          ((stream['language'] as String?) ?? '').trim().toLowerCase();
      final String tagNorm = standardizeLanguageTag(tag, fallbackTag: tag);
      if (name == wanted ||
          tag == wanted ||
          (wantedTag.isNotEmpty && tagNorm == wantedTag) ||
          (wantedTag.isNotEmpty && tag == wantedTag)) {
        return stream;
      }
    }
    return streams.first;
  }

  /// Castle's proxy URL carries the manifest in its `url` query parameter,
  /// so extension sniffing alone classifies it as an embed. Prefer the
  /// upstream's own `type` field, then fall back to URL sniffing.
  StreamType _streamType(Map<String, dynamic> stream, String url) {
    switch ((stream['type'] as String?)?.toLowerCase()) {
      case 'hls':
        return StreamType.hls;
      case 'mp4':
        return StreamType.mp4;
      case 'embed':
        return StreamType.embed;
      default:
        return StreamType.ofUrl(url);
    }
  }

  DateTime? _expiryFrom(String url) {
    try {
      final String? expires = Uri.parse(url).queryParameters['Expires'];
      if (expires == null) return null;
      final int? seconds = int.tryParse(expires);
      if (seconds == null) return null;
      return DateTime.fromMillisecondsSinceEpoch(seconds * 1000);
    } on FormatException {
      return null;
    }
  }
}

final class _CastleRef {
  const _CastleRef({
    required this.id,
    required this.tv,
    required this.season,
    required this.episode,
  });

  final String id;
  final bool tv;
  final int season;
  final int episode;
}
