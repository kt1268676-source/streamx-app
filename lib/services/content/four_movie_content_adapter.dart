import '../../models/content_item.dart';
import '../../models/episode.dart';
import '../../models/external_content.dart';
import 'content_filters.dart';
import 'content_http_client.dart';
import 'content_source.dart';

/// 4movie.in catalog adapter.
///
/// 4movie is a thin TMDB JSON proxy (verified live 2026-11-21):
///  - `/api/tmdb/discover/movie` + `?page=&sort_by=&with_original_language=`
///  - `/api/tmdb/discover/tv` + `?with_genres=16&with_original_language=ja`
///  - `/api/tmdb/search/multi?query=&page=`
///  - `/api/tmdb/movie/<id>` and `/api/tmdb/tv/<id>`
///
/// Playback is resolved separately by
/// `FourMovieVideoProvider` (`/api/castle`), so this adapter never stores
/// stream URLs — it only produces provider-neutral [ExternalContent].
final class FourMovieContentAdapter extends ContentSourceAdapter {
  FourMovieContentAdapter({
    required this.baseUrl,
    required this.imageBaseUrl,
    ContentHttpClient? httpClient,
  }) : _http = httpClient ?? ContentHttpClient();

  static const String kDefaultBaseUrl = 'https://4movie.in';
  static const String kDefaultImageBaseUrl = 'https://image.tmdb.org/t/p';

  /// API origin, e.g. `https://4movie.in`.
  final String baseUrl;

  /// TMDB image CDN base, e.g. `https://image.tmdb.org/t/p`.
  final String imageBaseUrl;

  final ContentHttpClient _http;

  /// TMDB genre ids → display names (movie + tv vocabularies).
  static const Map<int, String> genreNames = <int, String>{
    28: 'Action',
    12: 'Adventure',
    16: 'Animation',
    35: 'Comedy',
    80: 'Crime',
    99: 'Documentary',
    18: 'Drama',
    10751: 'Family',
    14: 'Fantasy',
    36: 'History',
    27: 'Horror',
    10402: 'Music',
    9648: 'Mystery',
    10749: 'Romance',
    878: 'Science Fiction',
    10770: 'TV Movie',
    53: 'Thriller',
    10752: 'War',
    37: 'Western',
    10759: 'Action & Adventure',
    10762: 'Kids',
    10763: 'News',
    10764: 'Reality',
    10765: 'Sci-Fi & Fantasy',
    10766: 'Soap',
    10767: 'Talk',
    10768: 'War & Politics',
  };

  @override
  String get id => '4movie';

  @override
  String get displayName => '4Movie';

  @override
  bool get supportsSearch => true;

  @override
  Future<ExternalContentPage> fetchCatalog({
    ContentShelf shelf = ContentShelf.trending,
    int page = 1,
    ContentSort sort = ContentSort.popularity,
  }) async {
    // The C-Drama rail belongs to KissKH: its native episode endpoint is the
    // only source whose streams are verified for these titles. 4movie's
    // castle only carries a handful of them, so serving TMDB C-Dramas here
    // put unplayable cards ahead of working ones.
    if (shelf == ContentShelf.cdrama) return ExternalContentPage.empty;

    final bool tv =
        shelf == ContentShelf.anime ||
        shelf == ContentShelf.donghua ||
        shelf == ContentShelf.series ||
        shelf == ContentShelf.kdrama ||
        shelf == ContentShelf.realityTv;
    final String path =
        tv ? '/api/tmdb/discover/tv' : '/api/tmdb/discover/movie';

    final String? originalLanguage = switch (shelf) {
      ContentShelf.hollywood => 'en',
      ContentShelf.bollywood => 'hi',
      ContentShelf.tollywood => 'te',
      ContentShelf.anime => 'ja',
      ContentShelf.donghua => 'zh',
      ContentShelf.kdrama => 'ko',
      ContentShelf.cdrama => 'zh',
      ContentShelf.realityTv => null,
      ContentShelf.trending || ContentShelf.series => null,
    };

    final Map<String, String> query = <String, String>{
      'page': '$page',
      'sort_by': _sortBy(sort, tv: tv),
      'with_original_language': ?originalLanguage,
      if (shelf == ContentShelf.anime || shelf == ContentShelf.donghua)
        'with_genres': '16',
      // Reality is a TV-only genre; without it the rail filled up with
      // movies that have nothing to do with live/reality shows.
      if (shelf == ContentShelf.realityTv) 'with_genres': '10764',
    };

    final Object? json = await _http.getJson(_endpoint(path, query));
    final ExternalContentPage result = _pageFrom(
      json,
      requestedPage: page,
      fallbackType: tv ? ContentType.webSeries : ContentType.movie,
    );

    // Reality is its own rail. Bigg Boss and similar Indian reality shows
    // used to leak into Web Series/Trending because TMDB lists them as TV;
    // keep them in Reality TV only.
    final bool isRealityRail = shelf == ContentShelf.realityTv;
    final List<ExternalContent> items = result.items
        .where((ExternalContent item) {
          final bool reality = item.genres.contains('Reality');
          return isRealityRail ? reality : !reality;
        })
        .toList(growable: false);
    return ExternalContentPage(
      items: items,
      page: result.page,
      totalPages: result.totalPages,
    );
  }

  @override
  Future<ExternalContentPage> search(String query, {int page = 1}) async {
    final String term = query.trim();
    if (term.isEmpty) return ExternalContentPage.empty;

    final Object? json = await _http.getJson(
      _endpoint('/api/tmdb/search/multi', <String, String>{
        'query': term,
        'page': '$page',
      }),
    );

    final Map<String, dynamic> map = _asMap(json);
    final List<ExternalContent> items = <ExternalContent>[];
    for (final Map<String, dynamic> raw in _results(map)) {
      final String? mediaType = raw['media_type'] as String?;
      if (mediaType != 'movie' && mediaType != 'tv') continue;
      final ExternalContent item = _parseItem(
        raw,
        fallbackType: mediaType == 'movie'
            ? ContentType.movie
            : ContentType.webSeries,
        mediaType: mediaType,
      );
      // Drop adult results here as well; the registry repeats the check for
      // adapters that do not filter.
      if (isAdultContent(item.title, genres: item.genres)) continue;
      items.add(item);
    }

    return ExternalContentPage(
      items: items,
      page: (map['page'] as num?)?.toInt() ?? page,
      totalPages: (map['total_pages'] as num?)?.toInt() ?? page,
    );
  }

  @override
  Future<ExternalContent> fetchDetail(ExternalContent item) async {
    final bool tv = item.type != ContentType.movie;
    final String path =
        '${tv ? '/api/tmdb/tv' : '/api/tmdb/movie'}/${item.externalId}';

    final Object? json = await _http.getJson(_endpoint(path));
    return _parseItem(
      _asMap(json),
      fallbackType: item.type,
      mediaType: tv ? 'tv' : 'movie',
    );
  }

  @override
  Future<List<Episode>> fetchEpisodes(ExternalContent item) async {
    // Movies are single-shot; series get one episode per upstream season.
    if (item.type == ContentType.movie) return const <Episode>[];

    final String tmdbId = item.externalId;
    final List<Episode> episodes = <Episode>[];

    final Object? tvJson = await _http.getJson(_endpoint('/api/tmdb/tv/$tmdbId'));
    final Map<String, dynamic> tv = _asMap(tvJson);
    final List<dynamic> seasons =
        tv['seasons'] is List ? tv['seasons'] as List : <dynamic>[];
    for (final dynamic rawSeason in seasons) {
      if (rawSeason is! Map) continue;
      final int seasonNumber =
          (rawSeason['season_number'] as num?)?.toInt() ?? 0;
      if (seasonNumber < 1) continue;
      final int? expected =
          (rawSeason['episode_count'] as num?)?.toInt();
      if (expected != null && expected <= 0) continue;

      try {
        final Object? seasonJson =
            await _http.getJson(_endpoint('/api/tmdb/tv/$tmdbId/season/$seasonNumber'));
        final Map<String, dynamic> season = _asMap(seasonJson);
        final List<dynamic> rawEpisodes =
            season['episodes'] is List ? season['episodes'] as List : <dynamic>[];
        for (final dynamic rawEpisode in rawEpisodes) {
          if (rawEpisode is! Map) continue;
          final int episodeNumber =
              (rawEpisode['episode_number'] as num?)?.toInt() ?? 1;
          episodes.add(
            Episode(
              id: 'ext:${item.sourceId}:${item.externalId}:s$seasonNumber:e$episodeNumber',
              contentId: '${item.sourceId}:${item.providerReference}:s$seasonNumber:e$episodeNumber',
              seasonId: 'ext:${item.sourceId}:${item.externalId}:s$seasonNumber',
              episodeNumber: episodeNumber,
              title: ((rawEpisode['name'] as String?) ?? '').trim().isEmpty
                  ? 'Episode $episodeNumber'
                  : (rawEpisode['name'] as String).trim(),
              thumbnailUrl: _image(rawEpisode['still_path'] as String?, 'w300'),
              durationSeconds: (rawEpisode['runtime'] as num?)?.toInt(),
              introEndSeconds: null,
              published: true,
            ),
          );
        }
      } on ContentSourceException {
        // Season unavailable upstream — keep the remaining seasons.
        continue;
      }
    }

    episodes.sort((Episode a, Episode b) {
      final int bySeason =
          _seasonNumberOf(a.seasonId).compareTo(_seasonNumberOf(b.seasonId));
      if (bySeason != 0) return bySeason;
      return a.episodeNumber.compareTo(b.episodeNumber);
    });
    return episodes;
  }

  /// Season number encoded in synthesized external season ids
  /// (`ext:<source>:<id>:s<season>`).
  int _seasonNumberOf(String seasonId) {
    final int marker = seasonId.lastIndexOf(':s');
    if (marker < 0) return 0;
    return int.tryParse(seasonId.substring(marker + 2)) ?? 0;
  }

  String _sortBy(ContentSort sort, {required bool tv}) {
    return switch (sort) {
      ContentSort.popularity => 'popularity.desc',
      ContentSort.rating => 'vote_average.desc',
      ContentSort.newest =>
        tv ? 'first_air_date.desc' : 'primary_release_date.desc',
    };
  }

  Uri _endpoint(String path, [Map<String, String>? query]) {
    return Uri.parse(baseUrl).replace(
      path: path,
      queryParameters: (query == null || query.isEmpty) ? null : query,
    );
  }

  ExternalContentPage _pageFrom(
    Object? json, {
    required int requestedPage,
    required ContentType fallbackType,
  }) {
    final Map<String, dynamic> map = _asMap(json);
    final int page = (map['page'] as num?)?.toInt() ?? requestedPage;
    final int totalPages =
        (map['total_pages'] as num?)?.toInt() ?? requestedPage;

    final List<ExternalContent> items = _results(map)
        .map((Map<String, dynamic> raw) =>
            _parseItem(raw, fallbackType: fallbackType))
        .where((ExternalContent item) =>
            !isAdultContent(item.title, genres: item.genres))
        .toList(growable: false);
    return ExternalContentPage(
      items: items,
      page: page,
      totalPages: totalPages,
    );
  }

  Map<String, dynamic> _asMap(Object? json) {
    if (json is Map<String, dynamic>) return json;
    throw const ContentSourceParseException(
      '4movie returned a non-object JSON payload',
    );
  }

  List<Map<String, dynamic>> _results(Map<String, dynamic> map) {
    final Object? results = map['results'];
    if (results is! List) {
      throw const ContentSourceParseException(
        '4movie payload has no results list',
      );
    }
    return results.whereType<Map<String, dynamic>>().toList(growable: false);
  }

  ExternalContent _parseItem(
    Map<String, dynamic> raw, {
    required ContentType fallbackType,
    String? mediaType,
  }) {
    final Object? id = raw['id'];
    if (id == null) {
      throw const ContentSourceParseException(
        '4movie result is missing its id',
      );
    }

    final List<int> genreIds = (raw['genre_ids'] as List?)
            ?.whereType<num>()
            .map((num value) => value.toInt())
            .toList(growable: false) ??
        const <int>[];

    final ContentType type = _resolveType(
      mediaType: mediaType,
      fallback: fallbackType,
      genreIds: genreIds,
    );

    final String title =
        (raw['title'] as String?) ?? (raw['name'] as String?) ?? '';
    final double? vote = (raw['vote_average'] as num?)?.toDouble();

    return ExternalContent(
      sourceId: '4movie',
      externalId: id.toString(),
      title: title,
      type: type,
      posterUrl: _image(raw['poster_path'] as String?, 'w780'),
      backdropUrl: _image(raw['backdrop_path'] as String?, 'w1280'),
      overview: raw['overview'] as String?,
      releaseYear: _year(
        (raw['release_date'] as String?) ?? (raw['first_air_date'] as String?),
      ),
      rating: (vote != null && vote > 0) ? vote : null,
      genres: _genres(raw, genreIds),
      language: raw['original_language'] as String?,
    );
  }

  ContentType _resolveType({
    required String? mediaType,
    required ContentType fallback,
    required List<int> genreIds,
  }) {
    if (mediaType == 'movie' || fallback == ContentType.movie) {
      return ContentType.movie;
    }
    // TV + Animation = anime; everything else stays a web series.
    if (genreIds.contains(16)) return ContentType.anime;
    return ContentType.webSeries;
  }

  List<String> _genres(Map<String, dynamic> raw, List<int> genreIds) {
    final Object? genres = raw['genres'];
    if (genres is List) {
      final List<String> names = genres
          .whereType<Map<String, dynamic>>()
          .map((Map<String, dynamic> genre) => genre['name'] as String?)
          .whereType<String>()
          .toList(growable: false);
      if (names.isNotEmpty) return names;
    }
    return genreIds
        .map((int genreId) => genreNames[genreId])
        .whereType<String>()
        .toList(growable: false);
  }

  int? _year(String? date) {
    if (date == null || date.length < 4) return null;
    return int.tryParse(date.substring(0, 4));
  }

  String? _image(String? rawPath, String size) {
    if (rawPath == null || rawPath.isEmpty) return null;

    if (rawPath.startsWith('http')) {
      return rawPath.replaceFirst(
        RegExp('/t/p/[^/]+/'),
        '/t/p/$size/',
      );
    }

    final String trimmedBase = imageBaseUrl.endsWith('/')
        ? imageBaseUrl.substring(0, imageBaseUrl.length - 1)
        : imageBaseUrl;
    final String normalizedPath =
        rawPath.startsWith('/') ? rawPath : '/$rawPath';
    return '$trimmedBase/$size$normalizedPath';
  }
}
