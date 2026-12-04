import '../application/mangadex_client.dart';
import '../../../services/content/content_filters.dart';
import '../../../services/content/content_http_client.dart';
import 'manga_source.dart';

/// Webtoons.com adapter (catalog + chapters + page images).
///
/// Webtoons has no public API, so this scrapes the mobile catalog and the
/// desktop list/viewer pages. The mobile catalog is small, but it gives the
/// canonical list URL for every title, which is what makes chapter and page
/// scraping possible. (The previous version returned a single placeholder
/// chapter and no pages, so every tap opened an empty reader.)
class WebtoonsAdapter implements MangaSource {
  WebtoonsAdapter({ContentHttpClient? httpClient})
      : _http = httpClient ?? ContentHttpClient();

  final ContentHttpClient _http;

  static const String kBase = 'https://m.webtoons.com';
  static const String kDesktop = 'https://www.webtoons.com';
  static const String kCatalogPath = '/en/genre';

  @override
  String get sourceId => 'webtoons';

  @override
  String get displayName => 'Webtoons';

  Future<String?> _fetchHtml(String url) async {
    try {
      return await _http.getText(Uri.parse(url));
    } on Object {
      return null;
    }
  }

  /// Cards look like:
  ///   <a href="https://m.webtoons.com/en/romance/<slug>/list?title_no=8135"
  ///      data-title-no="8135">
  ///     <div class="image_wrap" data-title-unsuitable-for-children="true">
  ///       <img src="COVER">
  ///       <strong class="title">TITLE</strong>
  static final RegExp _cardPattern = RegExp(
    r'<a href="([^"]+)"[^>]*data-title-no="(\d+)"[\s\S]*?'
    r'data-title-unsuitable-for-children="([^"]*)"[\s\S]*?'
    r'<img[^>]+src="([^"]+)"[\s\S]*?'
    r'<strong class="title">([^<]*)</strong>',
    dotAll: true,
  );

  List<MangaEntry> _parseCards(String html, {required bool safeSearch}) {
    final List<MangaEntry> entries = <MangaEntry>[];
    final Set<String> seen = <String>{};
    for (final RegExpMatch match in _cardPattern.allMatches(html)) {
      final String href = match.group(1) ?? '';
      final String titleNo = match.group(2) ?? '';
      final bool mature = (match.group(3) ?? 'false') == 'true';
      final String cover = match.group(4) ?? '';
      final String title = _cleanTitle(match.group(5) ?? '');
      if (titleNo.isEmpty || title.isEmpty) continue;
      if (safeSearch && mature) continue;
      if (!seen.add(titleNo)) continue;

      // Keep the canonical desktop list URL in the id so chapters() works
      // even in a fresh session that never loaded the catalog.
      final String listUrl = href
          .replaceFirst('https://m.webtoons.com', kDesktop)
          .replaceFirst('http://m.webtoons.com', kDesktop);
      entries.add(
        MangaEntry(
          id: 'webtoons:$titleNo|$listUrl',
          title: title,
          coverUrl: cover.startsWith('http') ? cover : null,
          mature: mature,
          description: null,
        ),
      );
    }
    return entries;
  }

  String _cleanTitle(String raw) {
    return raw
        .replaceAll('&amp;', '&')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'")
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .trim();
  }

  @override
  Future<List<MangaEntry>> popular({
    required bool safeSearch,
    int limit = 18,
  }) async {
    final String? html = await _fetchHtml('$kBase$kCatalogPath');
    if (html == null) return const <MangaEntry>[];
    return _parseCards(html, safeSearch: safeSearch)
        .take(limit)
        .toList(growable: false);
  }

  @override
  Future<List<MangaEntry>> search(
    String query, {
    required bool safeSearch,
    int limit = 24,
  }) async {
    final String term = query.trim();
    if (term.isEmpty) return const <MangaEntry>[];

    // Desktop search is server-rendered and uses the same card markup.
    final String? searchHtml = await _fetchHtml(
      '$kDesktop/en/search?keyword=${Uri.encodeQueryComponent(term)}',
    );
    if (searchHtml != null) {
      final List<MangaEntry> hits =
          _parseCards(searchHtml, safeSearch: safeSearch);
      if (hits.isNotEmpty) {
        return hits
            .where((MangaEntry entry) => isRelevantToQuery(term, entry.title))
            .take(limit)
            .toList(growable: false);
      }
    }

    final List<MangaEntry> catalog = await popular(
      safeSearch: safeSearch,
      limit: 100,
    );
    final String lower = term.toLowerCase();
    return catalog
        .where((MangaEntry entry) => entry.title.toLowerCase().contains(lower))
        .take(limit)
        .toList(growable: false);
  }

  String _listUrlOf(String mangaId) {
    final int pipe = mangaId.indexOf('|');
    if (pipe < 0) return '';
    return mangaId.substring(pipe + 1);
  }

  @override
  Future<List<MangaChapter>> chapters(String mangaId) async {
    final String listUrl = _listUrlOf(mangaId);
    if (listUrl.isEmpty) return const <MangaChapter>[];
    final String? html = await _fetchHtml(listUrl);
    if (html == null) return const <MangaChapter>[];

    // Viewer links carry everything the reader needs:
    //   /en/romance/<slug>/episode-98/viewer?title_no=8135&episode_no=98
    final RegExp linkPattern =
        RegExp(r'href="([^"]*episode_no=(\d+)[^"]*)"');
    final Map<int, String> urls = <int, String>{};
    for (final RegExpMatch match in linkPattern.allMatches(html)) {
      final String href = match.group(1) ?? '';
      final int? number = int.tryParse(match.group(2) ?? '');
      if (number == null || href.isEmpty) continue;
      final String absolute = href.startsWith('http')
          ? href
          : href.startsWith('//')
              ? 'https:$href'
              : '$kDesktop$href';
      urls.putIfAbsent(number, () => absolute);
    }

    final List<MangaChapter> chapters = urls.entries
        .map((MapEntry<int, String> entry) => MangaChapter(
              id: 'webtoons:${entry.key}|${entry.value}',
              chapter: entry.key.toDouble(),
              title: 'Episode ${entry.key}',
              pages: 0,
            ))
        .toList(growable: false);
    chapters.sort((MangaChapter a, MangaChapter b) =>
        a.chapter.compareTo(b.chapter));
    return chapters;
  }

  @override
  Future<List<String>> pages(String chapterId) async {
    final int pipe = chapterId.indexOf('|');
    if (pipe < 0) return const <String>[];
    final String viewerUrl = chapterId.substring(pipe + 1);
    final String? html = await _fetchHtml(viewerUrl);
    if (html == null) return const <String>[];

    final RegExp imagePattern = RegExp(
      r'data-url="(https://webtoon-phinf\.pstatic\.net/[^"]+\.(?:jpg|jpeg|png|webp)[^"]*)"',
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
    final int pipe = mangaId.indexOf('|');
    final String titleNo = mangaId
        .replaceFirst('webtoons:', '')
        .split('|')
        .first;
    if (titleNo.isEmpty) return null;
    final String listUrl =
        pipe < 0 ? '$kDesktop/en/genre/list?title_no=$titleNo' : mangaId.substring(pipe + 1);
    final String? html = await _fetchHtml(listUrl);
    if (html == null) return null;

    final RegExp titlePattern =
        RegExp(r'<h1[^>]*class="subj"[^>]*>([\s\S]*?)</h1>');
    final RegExpMatch? titleMatch = titlePattern.firstMatch(html);
    final String title = titleMatch == null
        ? ''
        : _cleanTitle(
            titleMatch.group(1)!.replaceAll(RegExp(r'<[^>]*>'), ' ').trim(),
          );
    final bool mature = RegExp(
      r'data-title-unsuitable-for-children="true"',
    ).hasMatch(html);

    return MangaEntry(
      id: 'webtoons:$titleNo|$listUrl',
      title: title.isEmpty ? 'Webtoons #$titleNo' : title,
      mature: mature,
    );
  }
}
