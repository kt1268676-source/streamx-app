import '../application/mangadex_client.dart';
import '../../../services/content/content_http_client.dart';
import 'manga_source.dart';

/// Qtoon.org adapter (catalog + chapters + page images).
///
/// Qtoon has no public JSON API, so this scrapes the server-rendered pages:
///  - catalog: `https://qtoon.org/?lang=en`
///  - detail:  `https://qtoon.org/manhwa/<id>/<slug>?lang=en`
///  - reader:  `https://qtoon.org/read/<chapterId>`
///
/// The old implementation returned a single "View on Qtoon.org" placeholder
/// chapter, which is why every Qtoon title opened an empty reader.
class QtoonAdapter implements MangaSource {
  QtoonAdapter({ContentHttpClient? httpClient})
      : _http = httpClient ?? ContentHttpClient();

  final ContentHttpClient _http;

  static const String kBase = 'https://qtoon.org';

  @override
  String get sourceId => 'qtoon';

  @override
  String get displayName => 'Qtoon';

  Future<String?> _fetchHtml(String url) async {
    try {
      return await _http.getText(Uri.parse(url));
    } on Object {
      return null;
    }
  }

  /// Cards look like:
  ///   <div class="lr-card"><a href="https://qtoon.org/manhwa/5422/slug"
  ///   class="lr-cover"><img src="..." alt="TITLE">
  static final RegExp _cardPattern = RegExp(
    r'href="(?:https://qtoon\.org)?/(?:manga|manhwa)/(\d+)/([^"?]+)"[^>]*'
    r'class="lr-cover"[^>]*>\s*<img[^>]+src="(?!#)(?!data:)([^"]+)"[^>]*alt="([^"]*)"',
    dotAll: true,
  );

  List<MangaEntry> _parseCards(
    String html, {
    required bool safeSearch,
    required int limit,
  }) {
    final List<MangaEntry> entries = <MangaEntry>[];
    final Set<String> seen = <String>{};
    for (final RegExpMatch match in _cardPattern.allMatches(html)) {
      final String id = match.group(1) ?? '';
      final String slug = match.group(2) ?? '';
      final String coverUrl = match.group(3) ?? '';
      final String title = _cleanTitle(match.group(4) ?? '');
      if (id.isEmpty || title.isEmpty) continue;
      if (!seen.add(id)) continue;

      final bool isMature = _detectMatureContent(title, '');
      if (safeSearch && isMature) continue;

      entries.add(
        MangaEntry(
          id: 'qtoon:$id|$slug',
          title: title,
          coverUrl: _normalizeUrl(coverUrl),
          mature: isMature,
          description: null,
        ),
      );
      if (entries.length >= limit) break;
    }
    return entries;
  }

  bool _detectMatureContent(String title, String context) {
    const List<String> matureKeywords = <String>[
      '18+',
      'mature',
      'adult',
      'nsfw',
      'hentai',
      'ecchi',
      'yaoi',
      'smut',
    ];
    final String haystack = '${title.toLowerCase()} ${context.toLowerCase()}';
    return matureKeywords.any(haystack.contains);
  }

  String _cleanTitle(String raw) {
    return raw
        .replaceAll('&amp;', '&')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'")
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  String? _normalizeUrl(String url) {
    if (url.isEmpty) return null;
    if (url.startsWith('http')) return url;
    if (url.startsWith('//')) return 'https:$url';
    if (url.startsWith('/')) return '$kBase$url';
    return null;
  }

  @override
  Future<List<MangaEntry>> popular({
    required bool safeSearch,
    int limit = 18,
  }) async {
    final String? html = await _fetchHtml('$kBase/?lang=en');
    if (html == null) return const <MangaEntry>[];
    return _parseCards(html, safeSearch: safeSearch, limit: limit);
  }

  @override
  Future<List<MangaEntry>> search(
    String query, {
    required bool safeSearch,
    int limit = 24,
  }) async {
    final String term = query.trim();
    if (term.isEmpty) return const <MangaEntry>[];

    final String? html = await _fetchHtml(
      '$kBase/search?q=${Uri.encodeQueryComponent(term)}&lang=en',
    );
    if (html != null) {
      final List<MangaEntry> hits =
          _parseCards(html, safeSearch: safeSearch, limit: limit);
      if (hits.isNotEmpty) return hits;
    }

    final List<MangaEntry> catalog =
        await popular(safeSearch: safeSearch, limit: 100);
    final String lower = term.toLowerCase();
    return catalog
        .where((MangaEntry entry) => entry.title.toLowerCase().contains(lower))
        .take(limit)
        .toList(growable: false);
  }

  /// `qtoon:<id>|<slug>`.
  ({String id, String slug}) _seriesOf(String mangaId) {
    final String bare = mangaId.replaceFirst('qtoon:', '');
    final int pipe = bare.indexOf('|');
    return (
      id: pipe < 0 ? bare : bare.substring(0, pipe),
      slug: pipe < 0 ? '' : bare.substring(pipe + 1),
    );
  }

  @override
  Future<List<MangaChapter>> chapters(String mangaId) async {
    final ({String id, String slug}) series = _seriesOf(mangaId);
    if (series.id.isEmpty || series.slug.isEmpty) {
      return const <MangaChapter>[];
    }
    final String? html = await _fetchHtml(
      '$kBase/manhwa/${series.id}/${series.slug}?lang=en',
    );
    if (html == null) return const <MangaChapter>[];

    // <li data-ep-num="225" data-langs="en">
    //   <a href="https://qtoon.org/read/591602">
    final RegExp chapterPattern = RegExp(
      r'data-ep-num="([0-9.]+)"[^>]*data-langs="([^"]*)"[\s\S]*?href="(?:https://qtoon\.org)?/read/(\d+)"',
    );
    final List<MangaChapter> chapters = <MangaChapter>[];
    final Set<String> seen = <String>{};
    for (final RegExpMatch match in chapterPattern.allMatches(html)) {
      final double? number = double.tryParse(match.group(1) ?? '');
      final String langs = (match.group(2) ?? '').toLowerCase();
      final String readId = match.group(3) ?? '';
      if (number == null || readId.isEmpty) continue;
      if (langs.isNotEmpty && !langs.split(',').contains('en')) continue;
      if (!seen.add(readId)) continue;
      chapters.add(
        MangaChapter(
          id: 'qtoon:$readId',
          chapter: number,
          title: 'Episode ${_trimNumber(number)}',
          pages: 0,
        ),
      );
    }
    chapters.sort((MangaChapter a, MangaChapter b) =>
        a.chapter.compareTo(b.chapter));
    return chapters;
  }

  String _trimNumber(double value) {
    return value == value.roundToDouble()
        ? value.toInt().toString()
        : value.toString();
  }

  @override
  Future<List<String>> pages(String chapterId) async {
    final String readId =
        chapterId.replaceFirst('qtoon:', '').split(':').first;
    if (readId.isEmpty) return const <String>[];
    final String? html = await _fetchHtml('$kBase/read/$readId');
    if (html == null) return const <String>[];

    final RegExp imagePattern = RegExp(
      r'(?:data-src|src)="(https://storage\.zonatmo\.org/qtoon/chapters/[^"]+\.(?:webp|jpg|jpeg|png)[^"]*)"',
      caseSensitive: false,
    );
    final List<String> images = <String>[];
    final Set<String> seen = <String>{};
    for (final RegExpMatch match in imagePattern.allMatches(html)) {
      final String url = match.group(1) ?? '';
      if (url.isNotEmpty && seen.add(url)) images.add(url);
    }
    return images;
  }

  @override
  Future<MangaEntry?> byId(String mangaId) async {
    final ({String id, String slug}) series = _seriesOf(mangaId);
    if (series.id.isEmpty || series.slug.isEmpty) return null;
    final String? html = await _fetchHtml(
      '$kBase/manhwa/${series.id}/${series.slug}?lang=en',
    );
    if (html == null) return null;

    final RegExpMatch? titleMatch =
        RegExp(r'<h1[^>]*>([\s\S]*?)</h1>').firstMatch(html);
    final String title = titleMatch == null
        ? ''
        : _cleanTitle(
            titleMatch.group(1)!.replaceAll(RegExp(r'<[^>]*>'), ' ').trim(),
          );
    return MangaEntry(
      id: mangaId,
      title: title.isEmpty ? 'Qtoon #${series.id}' : title,
      mature: _detectMatureContent(title, html.substring(
        0,
        html.length > 4000 ? 4000 : html.length,
      )),
    );
  }
}
