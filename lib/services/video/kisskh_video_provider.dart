import '../../models/resolved_video_source.dart';
import '../../models/video_source.dart';
import '../content/content_http_client.dart';
import 'kisskh_signature.dart';
import 'video_provider.dart';

/// Playback adapter for KissKH catalog titles.
///
/// KissKH exposes a real, playable HLS/MP4 manifest once the request carries
/// the site's `kkey` signature (`/api/DramaList/Episode/<id>.png`). This
/// adapter resolves that endpoint directly:
///
///  1. fetch the drama detail to map episode position → upstream episode id;
///  2. sign the episode request with [KissKhSignature.videoKey];
///  3. read `Video` (playback URL) and `/api/Sub/<id>` (subtitles).
///
/// Episode references are positional (`tv:<dramaId>:s1:e<N>`), matching
/// `KissKHContentAdapter.fetchEpisodes`, so fractional upstream labels such
/// as `25.5` still resolve to the correct stream.
///
/// There is NO fallback to a different catalog: if the upstream has no
/// stream the adapter fails explicitly instead of serving unrelated
/// content.
final class KissKHVideoProvider extends VideoProvider {
  KissKHVideoProvider({
    this.baseUrl = kDefaultBaseUrl,
    ContentHttpClient? httpClient,
  }) : _http = httpClient ?? ContentHttpClient();

  static const String kDefaultBaseUrl = 'https://kisskh.is';

  final String baseUrl;
  final ContentHttpClient _http;

  @override
  String get id => 'kisskh';

  Map<String, String> get _headers => <String, String>{
        'Referer': '$baseUrl/',
        'Origin': baseUrl,
      };

  @override
  Future<ResolvedVideoSource> resolve({required VideoSource source}) async {
    final _KissKhRef ref = _parseReference(source.providerReference);

    final _KissKhDetail? detail = await _fetchDetail(ref.dramaId);
    if (detail == null) {
      throw SourceUnavailableException(
        'KissKH title ${ref.dramaId} is not available.',
      );
    }

    final int? episodeId = detail.episodeIdAt(ref.episode);
    if (episodeId == null) {
      throw SourceUnavailableException(
        'KissKH episode ${ref.episode} is not listed for title '
        '${ref.dramaId}.',
      );
    }

    final Object? json = await _http.getJson(
      Uri.parse(baseUrl).replace(
        path: '/api/DramaList/Episode/$episodeId.png',
        queryParameters: <String, String>{
          'err': 'false',
          'ts': 'null',
          'time': 'null',
          'kkey': KissKhSignature.videoKey(episodeId),
        },
      ),
      headers: _headers,
    );
    if (json is! Map<String, dynamic>) {
      throw const SourceUnavailableException(
        'KissKH returned an invalid episode payload.',
      );
    }

    final String? video = (json['Video'] as String?)?.trim();
    if (video == null || video.isEmpty) {
      throw const SourceUnavailableException(
        'KissKH episode has no playable stream.',
      );
    }

    final String playbackUrl = _absoluteUrl(video);
    final List<SubtitleTrackOption> subtitles =
        await _fetchSubtitles(episodeId);

    return ResolvedVideoSource(
      sourceId: source.id,
      playbackUrl: playbackUrl,
      streamType: _streamType(json['Type'], playbackUrl),
      quality: _qualityFrom(playbackUrl, source.quality),
      language: _languageFrom(detail.country, source.language),
      audioTracks: const <AudioTrackOption>[],
      subtitleTracks: subtitles,
      expiresAt: _expiryFrom(playbackUrl),
    );
  }

  Future<_KissKhDetail?> _fetchDetail(int dramaId) async {
    final Object? json = await _http.getJson(
      Uri.parse(baseUrl).replace(
        path: '/api/DramaList/Drama/$dramaId',
        queryParameters: <String, String>{'isq': 'true'},
      ),
      headers: _headers,
    );
    if (json is! Map<String, dynamic>) return null;

    final Object? rawEpisodes = json['episodes'];
    if (rawEpisodes is! List) return null;

    final List<Map<Object?, Object?>> ordered =
        rawEpisodes.whereType<Map<Object?, Object?>>().toList()
          ..sort((Map<Object?, Object?> a, Map<Object?, Object?> b) {
            final double left =
                (a['number'] as num?)?.toDouble() ?? double.infinity;
            final double right =
                (b['number'] as num?)?.toDouble() ?? double.infinity;
            return left.compareTo(right);
          });

    final List<int> episodeIds = <int>[];
    for (final Map<Object?, Object?> raw in ordered) {
      final int? id = (raw['id'] as num?)?.toInt();
      if (id != null) episodeIds.add(id);
    }

    return _KissKhDetail(
      title: (json['title'] as String?)?.trim() ?? '',
      country: (json['country'] as String?)?.trim() ?? '',
      episodeIds: episodeIds,
    );
  }

  Future<List<SubtitleTrackOption>> _fetchSubtitles(int episodeId) async {
    try {
      final Object? json = await _http.getJson(
        Uri.parse(baseUrl).replace(
          path: '/api/Sub/$episodeId',
          queryParameters: <String, String>{
            'kkey': KissKhSignature.subtitleKey(episodeId),
          },
        ),
        headers: _headers,
      );
      if (json is! List) return const <SubtitleTrackOption>[];

      final List<SubtitleTrackOption> tracks = <SubtitleTrackOption>[];
      final Set<String> seen = <String>{};
      for (final Object? item in json) {
        if (item is! Map) continue;
        final String source = ((item['src'] as String?) ?? '').trim();
        if (source.isEmpty || !seen.add(source)) continue;
        final String language =
            ((item['land'] as String?) ?? '').trim().toLowerCase();
        final String label = ((item['label'] as String?) ?? '').trim();
        tracks.add(
          SubtitleTrackOption(
            language: language,
            label: label.isNotEmpty
                ? label
                : (language.isEmpty ? 'Subtitles' : language.toUpperCase()),
            url: _absoluteUrl(source),
          ),
        );
      }
      return tracks;
    } on Object {
      return const <SubtitleTrackOption>[];
    }
  }

  _KissKhRef _parseReference(String raw) {
    final String trimmed = raw.trim();
    if (trimmed.isEmpty) {
      throw const MalformedSourceException(
        'KissKH reference is empty — expected tv:<id>[:s<N>][:e<N>]',
      );
    }

    final List<String> parts = trimmed.split(':');
    int index = 0;
    if (parts.first == 'movie' ||
        parts.first == 'tv' ||
        parts.first == 'drama') {
      index = 1;
    }
    if (parts.length <= index) {
      throw MalformedSourceException('KissKH reference has no id: $trimmed');
    }

    final int? dramaId = int.tryParse(parts[index]);
    if (dramaId == null) {
      throw MalformedSourceException(
        'KissKH reference id is not numeric: $trimmed',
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

    return _KissKhRef(
      dramaId: dramaId,
      season: season,
      episode: episode,
    );
  }

  String _absoluteUrl(String url) {
    final Uri? parsed = Uri.tryParse(url);
    if (parsed != null && parsed.hasScheme) return url;
    return Uri.parse(baseUrl).resolve(url).toString();
  }

  StreamType _streamType(Object? rawType, String url) {
    final StreamType sniffed = StreamType.ofUrl(url);
    if (sniffed != StreamType.embed) return sniffed;

    final int? type =
        rawType is num ? rawType.toInt() : int.tryParse('$rawType');
    if (type == 1) return StreamType.hls;
    // Type 0 from KissKH is a progressive file even when the extension is
    // hidden behind a query string.
    if (type == 0) return StreamType.mp4;
    return sniffed;
  }

  String _qualityFrom(String url, String fallback) {
    final RegExpMatch? match =
        RegExp(r'(\d{3,4})p', caseSensitive: false).firstMatch(url);
    if (match != null) return '${match.group(1)}p';
    final String cleaned = fallback.trim();
    if (cleaned.isEmpty || cleaned.toLowerCase() == 'auto') return 'Auto';
    return cleaned;
  }

  String _languageFrom(String country, String fallback) {
    final String value = country.toLowerCase();
    if (value.contains('korea')) return 'korean';
    if (value.contains('japan')) return 'japanese';
    if (value.contains('thai')) return 'thai';
    if (value.contains('philipp')) return 'filipino';
    if (value.contains('china') ||
        value.contains('taiwan') ||
        value.contains('hong')) {
      return 'chinese';
    }
    return fallback;
  }

  /// KissKH's progressive URLs carry a short-lived `verify=<epoch>` token;
  /// HLS manifests do not. Expose the deadline so the service re-resolves
  /// instead of feeding an expired link to the engine.
  DateTime? _expiryFrom(String url) {
    final Uri? uri = Uri.tryParse(url);
    final String? raw = uri?.queryParameters['verify'];
    if (raw == null) return null;
    final int? epoch = int.tryParse(raw.split('-').first);
    if (epoch == null || epoch <= 0) return null;
    return DateTime.fromMillisecondsSinceEpoch(epoch * 1000, isUtc: true);
  }
}

final class _KissKhRef {
  const _KissKhRef({
    required this.dramaId,
    required this.season,
    required this.episode,
  });

  final int dramaId;
  final int season;
  final int episode;
}

final class _KissKhDetail {
  const _KissKhDetail({
    required this.title,
    required this.country,
    required this.episodeIds,
  });

  final String title;
  final String country;

  /// Upstream episode ids ordered by their upstream `number`. Position
  /// (1-based) is the same token the content adapter puts in the reference.
  final List<int> episodeIds;

  int? episodeIdAt(int position) {
    if (position <= 0 || position > episodeIds.length) return null;
    return episodeIds[position - 1];
  }
}
