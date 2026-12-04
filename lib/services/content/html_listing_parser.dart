import '../../models/content_item.dart';
import '../../models/external_content.dart';
import '../../models/resolved_video_source.dart';

/// One playable candidate extracted from an HTML page.
final class HtmlStreamCandidate {
  const HtmlStreamCandidate({required this.url, required this.streamType});

  final String url;
  final StreamType streamType;
}

/// Best-effort HTML extraction shared by the MovieBoxOnline and 7movies
/// adapters.
///
/// Both hosts are unreachable from the target network (verified
/// 2026-11-21: `ERR_CONNECTION_TIMED_OUT`), so this parser is deliberately
/// tolerant and never throws: it returns whatever cards/streams it can
/// find, and callers turn an empty result into a typed failure. The base
/// URL is env-configurable, so a reachable mirror needs no code change.
final class HtmlListingParser {
  const HtmlListingParser();

  static const Set<String> _contentMarkers = <String>{
    'movie',
    'movies',
    'film',
    'films',
    'watch',
    'series',
    'tv',
    'anime',
    'show',
    'shows',
  };

  static final RegExp _anchor = RegExp(
    r'''<a\b[^>]*href\s*=\s*["']([^"']+)["'][^>]*>(.*?)</a>''',
    caseSensitive: false,
    dotAll: true,
  );
  static final RegExp _img = RegExp(
    r'<img\b[^>]*>',
    caseSensitive: false,
    dotAll: true,
  );
  static final RegExp _iframe = RegExp(
    r'<iframe\b[^>]*>',
    caseSensitive: false,
    dotAll: true,
  );
  static final RegExp _media = RegExp(
    r'<(?:video|source)\b[^>]*>',
    caseSensitive: false,
    dotAll: true,
  );
  static final RegExp _quotedM3u8 = RegExp(
    r'''["']([^"']+\.m3u8[^"']*)["']''',
    caseSensitive: false,
  );
  static final RegExp _absoluteM3u8 = RegExp(
    r'''https?://[^\s"'<>]+\.m3u8[^\s"'<>]*''',
    caseSensitive: false,
  );

  /// Parse listing cards from [html]. `externalId` is the absolute detail
  /// URL (HTML sources address details by URL, not by a numeric id).
  List<ExternalContent> parseCards(
    String html, {
    required String sourceId,
    required Uri baseUri,
  }) {
    final Set<String> seen = <String>{};
    final List<ExternalContent> items = <ExternalContent>[];

    for (final RegExpMatch match in _anchor.allMatches(html)) {
      final String href = match.group(1) ?? '';
      final String inner = match.group(2) ?? '';
      if (href.trim().isEmpty) continue;

      final Uri absolute = baseUri.resolve(href.trim());
      if (!_isContentPath(absolute)) continue;

      final String key = absolute.toString();
      if (!seen.add(key)) continue;

      final String? imgTag = _img.firstMatch(inner)?.group(0);
      final String title = (_attr(imgTag, 'alt') ?? _stripTags(inner)).trim();
      if (title.isEmpty) continue;

      final String? rawPoster = _attr(imgTag, 'src') ??
          _attr(imgTag, 'data-src') ??
          _firstSrcset(_attr(imgTag, 'srcset'));

      items.add(
        ExternalContent(
          sourceId: sourceId,
          externalId: key,
          title: title,
          type: _typeFor(absolute),
          posterUrl:
              rawPoster == null ? null : _upgradePoster(_resolve(rawPoster, baseUri)),
        ),
      );
    }

    return items;
  }

  /// Extract playable candidates from a detail/watch page. HLS candidates
  /// come first, then MP4, then page embeds.
  List<HtmlStreamCandidate> extractStreams(
    String html, {
    required Uri baseUri,
  }) {
    final Set<String> seen = <String>{};
    final List<HtmlStreamCandidate> candidates = <HtmlStreamCandidate>[];

    void add(String? raw, StreamType? declared) {
      if (raw == null) return;
      final String trimmed = raw.trim();
      if (trimmed.isEmpty) return;
      final String lower = trimmed.toLowerCase();
      if (lower.startsWith('data:') ||
          lower.startsWith('javascript:') ||
          lower.startsWith('about:')) {
        return;
      }
      final String resolved = _resolve(trimmed, baseUri);
      if (!seen.add(resolved)) return;
      candidates.add(
        HtmlStreamCandidate(
          url: resolved,
          streamType: declared ?? StreamType.ofUrl(resolved),
        ),
      );
    }

    for (final RegExpMatch match in _iframe.allMatches(html)) {
      add(_attr(match.group(0), 'src'), StreamType.embed);
    }
    for (final RegExpMatch match in _media.allMatches(html)) {
      add(_attr(match.group(0), 'src'), null);
    }
    for (final RegExpMatch match in _quotedM3u8.allMatches(html)) {
      add(match.group(1), StreamType.hls);
    }
    for (final RegExpMatch match in _absoluteM3u8.allMatches(html)) {
      add(match.group(0), StreamType.hls);
    }

    candidates.sort(
      (HtmlStreamCandidate a, HtmlStreamCandidate b) =>
          _rank(a.streamType).compareTo(_rank(b.streamType)),
    );
    return candidates;
  }

  static int _rank(StreamType type) {
    switch (type) {
      case StreamType.hls:
        return 0;
      case StreamType.mp4:
        return 1;
      case StreamType.embed:
        return 2;
    }
  }

  bool _isContentPath(Uri uri) {
    return uri.pathSegments.any(_contentMarkers.contains);
  }

  ContentType _typeFor(Uri uri) {
    final Set<String> segments = uri.pathSegments.toSet();
    if (segments.contains('anime')) return ContentType.anime;
    if (segments.contains('series') ||
        segments.contains('tv') ||
        segments.contains('show') ||
        segments.contains('shows')) {
      return ContentType.webSeries;
    }
    return ContentType.movie;
  }

  String? _attr(String? tag, String name) {
    if (tag == null) return null;
    final RegExp pattern = RegExp(
      '\\b$name\\s*=\\s*["\']([^"\']*)["\']',
      caseSensitive: false,
    );
    return pattern.firstMatch(tag)?.group(1)?.trim();
  }

  String _stripTags(String html) {
    return html
        .replaceAll(RegExp(r'<[^>]*>'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  String? _firstSrcset(String? srcset) {
    if (srcset == null || srcset.trim().isEmpty) return null;
    final String first = srcset.split(',').first.trim();
    if (first.isEmpty) return null;
    return first.split(RegExp(r'\s+')).first;
  }

  String _resolve(String raw, Uri baseUri) {
    final String trimmed = raw.trim();
    if (trimmed.startsWith('//')) {
      return '${baseUri.scheme}:$trimmed';
    }
    return baseUri.resolve(trimmed).toString();
  }

  String _upgradePoster(String url) {
    if (!url.contains('image.tmdb.org/t/p/')) return url;
    return url.replaceFirst(RegExp('/t/p/[^/]+/'), '/t/p/w780/');
  }
}
