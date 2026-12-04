import '../../models/content_item.dart';
import '../../models/episode.dart';
import '../../models/external_content.dart';
import 'content_filters.dart';
import 'content_http_client.dart';
import 'content_source.dart';

/// KissKH catalog adapter — Chinese/Korean/Asian dramas via kisskh.is public API.
/// Graceful fallback: returns empty on any failure (site may be unreachable).
final class KissKHContentAdapter extends ContentSourceAdapter {
  KissKHContentAdapter({
    this.baseUrl = kDefaultBaseUrl,
    ContentHttpClient? httpClient,
  }) : _http = httpClient ?? ContentHttpClient();

  static const String kDefaultBaseUrl = 'https://kisskh.is';

  final String baseUrl;
  final ContentHttpClient _http;

  @override
  String get id => 'kisskh';

  @override
  String get displayName => 'KissKH';

  @override
  bool get supportsSearch => true;

  @override
  Future<ExternalContentPage> fetchCatalog({
    ContentShelf shelf = ContentShelf.trending,
    int page = 1,
    ContentSort sort = ContentSort.popularity,
  }) async {
    // KissKH is the playback-authoritative catalog for every Asian shelf it
    // can actually stream. Its native episode endpoint is verified for
    // C-Dramas (type 1 / country 1), K-Dramas (type 1 / country 2), Japanese
    // anime (type 3 / country 3) and Chinese animation (type 3 / country 1),
    // so these rails lead with cards that play instead of TMDB metadata whose
    // 4movie castle lookup returns `ok:false`.
    final int type;
    final int country;
    final ContentType contentType;
    final String language;
    switch (shelf) {
      case ContentShelf.cdrama:
        type = 1;
        country = 1;
        contentType = ContentType.webSeries;
        language = 'zh';
      case ContentShelf.kdrama:
        type = 1;
        country = 2;
        contentType = ContentType.webSeries;
        language = 'ko';
      case ContentShelf.anime:
        type = 3;
        country = 3;
        contentType = ContentType.anime;
        language = 'ja';
      case ContentShelf.donghua:
        type = 3;
        country = 1;
        contentType = ContentType.anime;
        language = 'zh';
      case ContentShelf.trending:
        type = 0;
        country = 0;
        contentType = ContentType.webSeries;
        language = 'zh';
      default:
        return ExternalContentPage.empty;
    }
    return _fetchList(
      page: page,
      sort: sort,
      type: type,
      country: country,
      contentType: contentType,
      language: language,
    );
  }

  @override
  Future<ExternalContentPage> search(String query, {int page = 1}) async {
    final String term = query.trim();
    if (term.isEmpty) return ExternalContentPage.empty;
    // Search every KissKH type, then keep only titles that actually match
    // the query — the upstream search is fuzzy and otherwise injects
    // unrelated C-Dramas into anime searches.
    final ExternalContentPage pageResult = await _fetchList(
      page: page,
      query: term,
      contentType: ContentType.webSeries,
      language: 'zh',
    );
    return ExternalContentPage(
      items: pageResult.items
          .where((ExternalContent item) =>
              isRelevantToQuery(term, item.title))
          .toList(growable: false),
      page: pageResult.page,
      totalPages: pageResult.totalPages,
    );
  }

  Future<ExternalContentPage> _fetchList({
    int page = 1,
    String query = '',
    ContentSort sort = ContentSort.popularity,
    int type = 0,
    int country = 0,
    ContentType contentType = ContentType.webSeries,
    String? language,
  }) async {
    final int order = switch (sort) {
      ContentSort.popularity => 1,
      ContentSort.newest => 2,
      ContentSort.rating => 4,
    };
    final Uri url = Uri.parse(baseUrl).replace(
      path: query.isEmpty ? '/api/DramaList/List' : '/api/DramaList/Search',
      queryParameters: <String, String>{
        if (query.isNotEmpty) 'q': query,
        'type': '$type',
        'sub': '0',
        'country': '$country',
        'status': '0',
        'order': '$order',
        'pageSize': '20',
        'page': '$page',
      },
    );

    try {
      final Object? json = await _http.getJson(url);
      // `/api/DramaList/List` wraps results in `{data,totalCount,...}` while
      // `/api/DramaList/Search` returns the array directly. Supporting both
      // shapes is what makes C-Dramas findable from Explore — previously
      // every search silently produced an empty page.
      final List<dynamic> rawData;
      final int totalCount;
      final int pageSize;
      if (json is List) {
        rawData = json;
        totalCount = json.length;
        pageSize = 20;
      } else if (json is Map<String, dynamic>) {
        final Object? data = json['data'];
        if (data is! List) return ExternalContentPage.empty;
        rawData = data;
        totalCount = (json['totalCount'] as num?)?.toInt() ?? data.length;
        pageSize = (json['pageSize'] as num?)?.toInt() ?? 20;
      } else {
        return ExternalContentPage.empty;
      }

      final List<ExternalContent> items = rawData
          .whereType<Map<String, dynamic>>()
          .map((Map<String, dynamic> map) => _toItem(
                map,
                contentType: contentType,
                language: language,
              ))
          .whereType<ExternalContent>()
          .toList(growable: false);

      final int totalPages =
          pageSize <= 0 ? 1 : (totalCount / pageSize).ceil().clamp(1, 9999);
      return ExternalContentPage(
        items: items,
        page: page,
        totalPages: totalPages,
      );
    } on ContentSourceException {
      // Graceful fallback — KissKH may be unreachable
      return ExternalContentPage.empty;
    } catch (_) {
      return ExternalContentPage.empty;
    }
  }

  ExternalContent? _toItem(
    Map<String, dynamic> map, {
    required ContentType contentType,
    String? language,
  }) {
    final int? id = (map['id'] as num?)?.toInt();
    final String title = ((map['title'] as String?) ?? '').trim();
    if (id == null || title.isEmpty) return null;
    if (isAdultContent(title)) return null;
    final String? thumb = (map['thumbnail'] as String?)?.trim();

    return ExternalContent(
      sourceId: this.id,
      externalId: '$id',
      title: title,
      type: contentType,
      posterUrl: thumb,
      language: language,
    );
  }

  @override
  Future<ExternalContent> fetchDetail(ExternalContent item) async {
    // KissKH detail endpoint — best effort. The numeric drama id may carry
    // trailing season/episode tokens for synthesized episode refs, so use
    // the bare catalog id.
    final String ref = item.providerReference;
    final ExternalContentRef? parsedRef = ExternalContentRef.tryParse(
      '$item.sourceId:$ref',
    );
    final String dramaId = parsedRef?.catalogId ?? item.externalId;
    try {
      final Uri url = Uri.parse(baseUrl).replace(
        path: '/api/DramaList/Drama/$dramaId',
        queryParameters: <String, String>{'isq': 'true'},
      );
      final Object? json = await _http.getJson(url);
      if (json is! Map<String, dynamic>) return item;
      final String? description = (json['description'] as String?)?.trim();
      final String? poster = (json['thumbnail'] as String?)?.trim();
      return ExternalContent(
        sourceId: item.sourceId,
        externalId: item.externalId,
        title: item.title,
        type: item.type,
        posterUrl: poster ?? item.posterUrl,
        backdropUrl: item.backdropUrl,
        overview: description ?? item.overview,
        releaseYear: item.releaseYear,
        rating: item.rating,
        genres: item.genres,
        language: item.language,
      );
    } catch (_) {
      return item;
    }
  }

  @override
  Future<List<Episode>> fetchEpisodes(ExternalContent item) async {
    final String ref = item.providerReference;
    final ExternalContentRef? parsedRef = ExternalContentRef.tryParse(
      '$item.sourceId:$ref',
    );
    final String dramaId = parsedRef?.catalogId ?? item.externalId;
    try {
      final Uri url = Uri.parse(baseUrl).replace(
        path: '/api/DramaList/Drama/$dramaId',
        queryParameters: <String, String>{'isq': 'true'},
      );
      final Object? json = await _http.getJson(url);
      if (json is! Map<String, dynamic>) return const <Episode>[];
      final Object? rawEpisodes = json['episodes'];
      if (rawEpisodes is! List) return const <Episode>[];

      // KissKH orders episodes newest-first and can use fractional numbers
      // for specials (e.g. 25.5). Playback resolves episodes by their
      // POSITION in this sorted list, so the displayed number and the
      // reference token stay in lockstep even when the upstream numbering
      // has gaps or halves.
      final List<Map<Object?, Object?>> ordered = rawEpisodes
          .whereType<Map<Object?, Object?>>()
          .toList(growable: false)
        ..sort((Map<Object?, Object?> a, Map<Object?, Object?> b) {
          final double left =
              (a['number'] as num?)?.toDouble() ?? double.infinity;
          final double right =
              (b['number'] as num?)?.toDouble() ?? double.infinity;
          return left.compareTo(right);
        });

      final List<Episode> episodes = <Episode>[];
      for (int index = 0; index < ordered.length; index++) {
        final int position = index + 1;
        final double rawNumber =
            (ordered[index]['number'] as num?)?.toDouble() ?? position.toDouble();
        final String label = _formatEpisodeLabel(rawNumber);
        episodes.add(
          Episode(
            id: 'ext:${item.sourceId}:${item.externalId}:e$position',
            contentId: '${item.sourceId}:${item.providerReference}:s1:e$position',
            seasonId: 'ext:${item.sourceId}:${item.externalId}:s1',
            episodeNumber: position,
            // Only show the upstream label when it differs from the
            // position (fractional/special episodes); otherwise the row
            // already displays "Episode <n>" on its own.
            title: label == '$position' ? '' : 'Episode $label',
            introEndSeconds: null,
            published: true,
          ),
        );
      }
      return episodes;
    } catch (_) {
      // Best effort: no episode tree upstream → no episodes to show.
      return const <Episode>[];
    }
  }

  /// `25` → `"25"`, `25.5` → `"25.5"` (no trailing `.0`).
  static String _formatEpisodeLabel(double value) {
    if (value == value.roundToDouble()) return value.toInt().toString();
    return value.toString();
  }
}