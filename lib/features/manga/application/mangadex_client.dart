import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

/// MangaDex public API client (api.mangadex.org) — the legal source for
/// the V4.3 Manga / Light Novel / Webtoon hub. No key required for the
/// public read endpoints used here.
///
/// Safe Search contract: when [safeSearch] is ON (default) only the
/// `safe` + `suggestive` content ratings are requested, so 18+
/// (`erotica` / `pornographic`) entries never appear anywhere in the
/// hub, search or rows.
class MangadexClient {
  MangadexClient({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  static const String kBase = 'https://api.mangadex.org';
  static const String kCovers = 'https://uploads.mangadex.org';

  static const List<String> _safeRatings = <String>['safe', 'suggestive'];
  static const List<String> _allRatings = <String>[
    'safe',
    'suggestive',
    'erotica',
    'pornographic',
  ];

  Map<String, String> get _headers => const <String, String>{
        'Accept': 'application/json',
        'User-Agent': 'StreamX/4.3 (Android)',
      };

  // QA 2026-11-17: the hub fires 4+ requests on open (tag index + three
  // shelves) and MangaDex answers bursts with 429, killing whole rows.
  // Serialize calls with minimum spacing and retry rate-limit / server
  // errors with a short backoff instead of surfacing an error state.
  Future<void> _queue = Future<void>.value();
  static const Duration _minSpacing = Duration(milliseconds: 400);

  Future<void> _gate() {
    final Future<void> ticket = _queue.then(
      (_) => Future<void>.delayed(_minSpacing),
    );
    _queue = ticket;
    return ticket;
  }

  Future<dynamic> _get(String path, Map<String, String> query) async {
    final Uri uri = Uri.parse(kBase + path).replace(queryParameters: query);
    Object? lastError;
    for (int attempt = 0; attempt < 3; attempt++) {
      try {
        await _gate();
        final http.Response response = await _client
            .get(uri, headers: _headers)
            .timeout(const Duration(seconds: 12));
        if (response.statusCode == 200) {
          return jsonDecode(utf8.decode(response.bodyBytes));
        }
        if (response.statusCode == 429 || response.statusCode >= 500) {
          // Rate-limited / flaky upstream — back off and retry.
          lastError = MangadexException('MangaDex busy '
              '(${response.statusCode})');
          await Future<void>.delayed(
            Duration(milliseconds: 900 * (attempt + 1) * (attempt + 1)),
          );
          continue;
        }
        throw const MangadexException('MangaDex request failed');
      } on TimeoutException catch (error) {
        lastError = error;
        await Future<void>.delayed(
          Duration(milliseconds: 900 * (attempt + 1) * (attempt + 1)),
        );
      }
    }
    throw lastError ?? const MangadexException('MangaDex request failed');
  }

  /// Tag UUID lookup ("Long Strip" → webtoons, "Novel" → light novels).
  Future<Map<String, String>> tagUuids() async {
    final dynamic body = await _get('/manga/tag', const <String, String>{});
    final Map<String, String> out = <String, String>{};
    for (final dynamic tag in (body['data'] as List<dynamic>)) {
      out[(tag['attributes']['name']['en'] as String).toLowerCase()] =
          tag['id'] as String;
    }
    return out;
  }

  /// Popular / recent shelf for one hub row. [tagUuid] scopes webtoons
  /// (Long Strip) or light novels (Novel); null = general mangas.
  Future<List<MangaEntry>> popular({
    required bool safeSearch,
    String? tagUuid,
    int limit = 18,
  }) async {
    final Map<String, String> q = {
      'limit': '$limit',
      'order[followedCount]': 'desc',
      'includes[]': 'cover_art',
      for (final String rating in safeSearch ? _safeRatings : _allRatings)
        'contentRating[]': rating,
    };
    if (tagUuid != null) {
      q['includeTags[]'] = tagUuid;
    }
    return _parseList(await _get('/manga', q));
  }

  Future<List<MangaEntry>> search(
    String title, {
    required bool safeSearch,
    String? tagUuid,
    int limit = 24,
  }) async {
    final Map<String, String> q = {
      'title': title,
      'limit': '$limit',
      'order[relevance]': 'desc',
      'includes[]': 'cover_art',
      for (final String rating in safeSearch ? _safeRatings : _allRatings)
        'contentRating[]': rating,
    };
    if (tagUuid != null) {
      q['includeTags[]'] = tagUuid;
    }
    return _parseList(await _get('/manga', q));
  }

  /// English chapter list (oldest → newest) for the reader.
  Future<List<MangaChapter>> chapters(String mangaId) async {
    final Map<String, String> q = <String, String>{
      'translatedLanguage[]': 'en',
      'order[chapter]': 'asc',
      'limit': '300',
      ...{
        for (final String rating in _safeRatings) 'contentRating[]': rating,
      },
    };
    final dynamic body = await _get('/manga/$mangaId/feed', q);
    final List<dynamic> data = body['data'] as List<dynamic>;
    final List<MangaChapter> out = <MangaChapter>[];
    for (final dynamic row in data) {
      final Map<String, dynamic> attrs = Map<String, dynamic>.from(
        row['attributes'] as Map<dynamic, dynamic>,
      );
      final String id = row['id'] as String;
      final double? chapter = (attrs['chapter'] as String?) == null
          ? null
          : double.tryParse(attrs['chapter'] as String);
      if (chapter == null) continue; // skip one-shot/extra uploads
      out.add(
        MangaChapter(
          id: id,
          chapter: chapter,
          title: attrs['title'] as String?,
          pages: (attrs['pages'] as num?)?.toInt() ?? 0,
        ),
      );
    }
    return out;
  }

  /// Page image URLs via the @home server endpoint.
  Future<List<String>> pages(String chapterId) async {
    final dynamic body = await _get('/at-home/server/$chapterId', const <String, String>{});
    final String baseUrl = body['baseUrl'] as String;
    final Map<String, dynamic> chapter = Map<String, dynamic>.from(
      body['chapter'] as Map<dynamic, dynamic>,
    );
    final String hash = chapter['hash'] as String;
    final List<dynamic> files = chapter['data'] as List<dynamic>;
    return files
        .map<String>(
          (file) => '$baseUrl/data/$hash/$file',
        )
        .toList(growable: false);
  }

  /// Single entry by id (reader header title/cover).
  Future<MangaEntry?> byId(String mangaId) async {
    final dynamic body = await _get(
      '/manga/$mangaId',
      const <String, String>{'includes[]': 'cover_art'},
    );
    final List<MangaEntry> parsed = _parseList(body);
    return parsed.isEmpty ? null : parsed.first;
  }

  static String _firstAltTitle(List<dynamic>? altTitles) {
    if (altTitles == null || altTitles.isEmpty) return 'Untitled';
    for (final dynamic row in altTitles) {
      final String? en = (row as Map<dynamic, dynamic>)['en'] as String?;
      if (en != null && en.isNotEmpty) return en;
    }
    for (final dynamic row in altTitles) {
      for (final dynamic value in (row as Map<dynamic, dynamic>).values) {
        if (value is String && value.isNotEmpty) return value;
      }
    }
    return 'Untitled';
  }

  List<MangaEntry> _parseList(dynamic body) {
    final List<dynamic> data = body['data'] as List<dynamic>;
    final List<MangaEntry> out = <MangaEntry>[];
    for (final dynamic row in data) {
      final Map<String, dynamic> attrs = Map<String, dynamic>.from(
        row['attributes'] as Map<dynamic, dynamic>,
      );
      String? cover;
      for (final dynamic rel in (row['relationships'] as List<dynamic>)) {
        if (rel['type'] == 'cover_art') {
          final String? file = rel['attributes']['fileName'] as String?;
          if (file != null) {
            cover = '$kCovers/covers/${row['id']}/$file.512.jpg';
          }
        }
      }
      out.add(
        MangaEntry(
          id: row['id'] as String,
          // Title preference: English title → first English alt title →
          // first alt title in any language → 'Untitled'.
          title: ((attrs['title'] as Map<dynamic, dynamic>?)?['en'] as String?) ??
              _firstAltTitle(attrs['altTitles'] as List<dynamic>?),
          coverUrl: cover,
          mature:
              !(attrs['contentRating'] as String? ?? 'safe').startsWith('safe'),
          description:
              (attrs['description'] as Map<dynamic, dynamic>?)?['en'] as String?,
        ),
      );
    }
    return out;
  }
}

class MangadexException implements Exception {
  const MangadexException(this.message);
  final String message;

  @override
  String toString() => message;
}

class MangaEntry {
  const MangaEntry({
    required this.id,
    required this.title,
    required this.mature,
    this.coverUrl,
    this.description,
  });

  final String id;
  final String title;
  final String? coverUrl;
  final String? description;
  final bool mature;
}

class MangaChapter {
  const MangaChapter({
    required this.id,
    required this.chapter,
    required this.pages,
    this.title,
  });

  final String id;
  final double chapter;
  final String? title;
  final int pages;
}
