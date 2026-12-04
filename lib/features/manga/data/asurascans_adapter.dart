import '../application/mangadex_client.dart';
import '../../../services/content/content_filters.dart';
import '../../../services/content/content_http_client.dart';
import 'manga_source.dart';

/// AsuraScans adapter — the public JSON API behind asurascans.com.
///
/// MangaDex is unreachable from this network (TLS is reset), so the hub's
/// default source is AsuraScans: it returns real catalog, chapter and page
/// data, including working CDN image URLs.
///
///  - catalog: `/api/series?page=1&perPage=N&order=popular`
///  - search:  `/api/search?query=`
///  - detail:  `/api/series/<slug>`
///  - chapters:`/api/series/<slug>/chapters`
///  - pages:   `/api/series/<slug>/chapters/<chapter-slug>`
final class AsuraScansAdapter implements MangaSource {
  AsuraScansAdapter({ContentHttpClient? httpClient, this.baseUrl = kBase})
      : _http = httpClient ?? ContentHttpClient();

  static const String kBase = 'https://api.asurascans.com';

  final String baseUrl;
  final ContentHttpClient _http;

  @override
  String get sourceId => 'asura';

  @override
  String get displayName => 'Asura Scans';

  Uri _uri(String path, [Map<String, String>? query]) =>
      Uri.parse(baseUrl).replace(path: path, queryParameters: query);

  Map<String, dynamic>? _dataMap(Object? json) {
    if (json is! Map<String, dynamic>) return null;
    final Object? data = json['data'];
    return data is Map<String, dynamic> ? data : null;
  }

  List<Map<String, dynamic>> _dataList(Object? json) {
    if (json is! Map<String, dynamic>) return const <Map<String, dynamic>>[];
    final Object? data = json['data'];
    if (data is! List) return const <Map<String, dynamic>>[];
    return data.whereType<Map<String, dynamic>>().toList(growable: false);
  }

  @override
  Future<List<MangaEntry>> popular({
    required bool safeSearch,
    int limit = 18,
  }) async {
    try {
      final Object? json = await _http.getJson(
        _uri('/api/series', <String, String>{
          'page': '1',
          'perPage': '$limit',
          'order': 'popular',
        }),
      );
      return _entries(_dataList(json), safeSearch: safeSearch, limit: limit);
    } on Object {
      return const <MangaEntry>[];
    }
  }

  @override
  Future<List<MangaEntry>> search(
    String query, {
    required bool safeSearch,
    int limit = 24,
  }) async {
    final String term = query.trim();
    if (term.isEmpty) return const <MangaEntry>[];
    try {
      final Object? json = await _http.getJson(
        _uri('/api/search', <String, String>{'query': term}),
      );
      final List<MangaEntry> entries = _entries(
        _dataList(json),
        safeSearch: safeSearch,
        limit: 100,
      );
      // The upstream search is fuzzy; keep titles that plausibly match.
      return entries
          .where((MangaEntry entry) => isRelevantToQuery(term, entry.title))
          .take(limit)
          .toList(growable: false);
    } on Object {
      return const <MangaEntry>[];
    }
  }

  List<MangaEntry> _entries(
    List<Map<String, dynamic>> rows, {
    required bool safeSearch,
    required int limit,
  }) {
    final List<MangaEntry> out = <MangaEntry>[];
    for (final Map<String, dynamic> row in rows) {
      final MangaEntry? entry = _entryFrom(row);
      if (entry == null) continue;
      if (safeSearch && entry.mature) continue;
      out.add(entry);
      if (out.length >= limit) break;
    }
    return out;
  }

  MangaEntry? _entryFrom(Map<String, dynamic> row) {
    final String slug = ((row['slug'] as String?) ?? '').trim();
    final String title = ((row['title'] as String?) ?? '').trim();
    if (slug.isEmpty || title.isEmpty) return null;

    final List<String> genres = <String>[
      if (row['genres'] is List)
        for (final Object? genre in row['genres'] as List)
          if (genre is Map && genre['name'] is String)
            genre['name'] as String,
    ];

    return MangaEntry(
      id: 'asura:$slug',
      title: title,
      coverUrl: (row['cover'] as String?)?.trim(),
      description: _plainText(row['description'] as String?),
      mature: isAdultContent(title, genres: genres),
    );
  }

  String? _plainText(String? html) {
    if (html == null) return null;
    final String text = html
        .replaceAll(RegExp(r'<[^>]*>'), ' ')
        .replaceAll('&amp;', '&')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'")
        .replaceAll('&nbsp;', ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return text.isEmpty ? null : text;
  }

  String _slugOf(String mangaId) {
    final String bare = mangaId.replaceFirst('asura:', '');
    return bare.split(':').first;
  }

  @override
  Future<List<MangaChapter>> chapters(String mangaId) async {
    final String slug = _slugOf(mangaId);
    if (slug.isEmpty) return const <MangaChapter>[];
    try {
      final Object? json =
          await _http.getJson(_uri('/api/series/$slug/chapters'));
      final List<Map<String, dynamic>> rows = _dataList(json);
      final List<MangaChapter> out = <MangaChapter>[];
      for (final Map<String, dynamic> row in rows) {
        final String chapterSlug = ((row['slug'] as String?) ?? '').trim();
        final num? number = row['number'] as num?;
        if (chapterSlug.isEmpty || number == null) continue;
        out.add(
          MangaChapter(
            id: 'asura:$slug:$chapterSlug',
            chapter: number.toDouble(),
            title: 'Chapter ${_trimNumber(number)}',
            pages: (row['page_count'] as num?)?.toInt() ?? 0,
          ),
        );
      }
      out.sort((MangaChapter a, MangaChapter b) =>
          a.chapter.compareTo(b.chapter));
      return out;
    } on Object {
      return const <MangaChapter>[];
    }
  }

  String _trimNumber(num value) {
    final double number = value.toDouble();
    return number == number.roundToDouble()
        ? number.toInt().toString()
        : number.toString();
  }

  @override
  Future<List<String>> pages(String chapterId) async {
    final String bare = chapterId.replaceFirst('asura:', '');
    final List<String> parts = bare.split(':');
    if (parts.length < 2) return const <String>[];
    final String slug = parts.first;
    final String chapterSlug = parts.last;
    try {
      final Object? json = await _http
          .getJson(_uri('/api/series/$slug/chapters/$chapterSlug'));
      final Map<String, dynamic>? data = _dataMap(json);
      final Object? chapter = data?['chapter'];
      if (chapter is! Map<String, dynamic>) return const <String>[];
      final Object? pages = chapter['pages'];
      if (pages is! List) return const <String>[];
      return pages
          .whereType<Map<String, dynamic>>()
          .map((Map<String, dynamic> page) => (page['url'] as String?) ?? '')
          .where((String url) => url.startsWith('http'))
          .toList(growable: false);
    } on Object {
      return const <String>[];
    }
  }

  @override
  Future<MangaEntry?> byId(String mangaId) async {
    final String slug = _slugOf(mangaId);
    if (slug.isEmpty) return null;
    try {
      final Object? json = await _http.getJson(_uri('/api/series/$slug'));
      final Map<String, dynamic>? data = _dataMap(json);
      if (data == null) return null;
      return _entryFrom(data);
    } on Object {
      return null;
    }
  }
}
