import 'package:flutter_test/flutter_test.dart';

import 'package:streamx/models/content_item.dart';
import 'package:streamx/models/episode.dart';
import 'package:streamx/models/external_content.dart';
import 'package:streamx/services/content/content_http_client.dart';
import 'package:streamx/services/content/content_source.dart';
import 'package:streamx/services/content/four_movie_content_adapter.dart';

const String _movieBody = '''
{"page":2,"results":[
  {"id":1368337,"title":"The Odyssey","poster_path":"/5rhTDKUhPYvpdQIijFIs5VoWsON.jpg","backdrop_path":"/back.jpg","vote_average":7.8,"release_date":"2026-07-15","genre_ids":[12,14,28],"overview":"A hero sails home.","original_language":"en"},
  {"id":1003596,"title":"Avengers: Doomsday","poster_path":"https://image.tmdb.org/t/p/w300/av.jpg","backdrop_path":null,"vote_average":0,"release_date":"2026-12-18","genre_ids":[878,28],"overview":"Doom.","original_language":"en"}
],"total_pages":3,"total_results":50}
''';

const String _tvBody = '''
{"page":1,"results":[
  {"id":37854,"name":"One Piece","poster_path":"/op.jpg","backdrop_path":"/opback.jpg","vote_average":8.755,"first_air_date":"1999-10-20","genre_ids":[10759,35,16],"overview":"Pirates.","original_language":"ja"}
],"total_pages":276,"total_results":5503}
''';

const String _searchBody = '''
{"page":1,"results":[
  {"id":1,"media_type":"person","name":"Somebody"},
  {"id":37854,"media_type":"tv","name":"One Piece","first_air_date":"1999-10-20","genre_ids":[16],"poster_path":"/op.jpg"},
  {"id":900667,"media_type":"movie","title":"One Piece Film Red","release_date":"2022-08-06","genre_ids":[16,28],"poster_path":"/red.jpg"}
],"total_pages":5}
''';

const String _detailBody = '''
{"id":1368337,"title":"The Odyssey","poster_path":"/od.jpg","backdrop_path":"/odback.jpg","vote_average":8.1,"release_date":"2026-07-15","genres":[{"id":12,"name":"Adventure"},{"id":14,"name":"Fantasy"}],"overview":"A long voyage."}
''';

/// Records every requested URI and answers with a fixed body/status.
final class _FakeHttp {
  _FakeHttp(this.body, {this.statusCode = 200, this.byPath});

  final String body;
  final int statusCode;
  final Map<String, String>? byPath;
  final List<Uri> calls = <Uri>[];

  late final ContentHttpClient client = ContentHttpClient(
    retries: 0,
    retryDelay: Duration.zero,
    fetcher: (Uri url, Map<String, String> headers) async {
      calls.add(url);
      return ContentHttpResponse(
        statusCode: statusCode,
        body: byPath?[url.path] ?? body,
      );
    },
  );
}

FourMovieContentAdapter _adapter(_FakeHttp http) {
  return FourMovieContentAdapter(
    baseUrl: 'https://4movie.test',
    imageBaseUrl: 'https://img.test/t/p',
    httpClient: http.client,
  );
}

void main() {
  group('FourMovieContentAdapter catalog', () {
    test('C-Drama shelf is left to KissKH (no unplayable TMDB cards)',
        () async {
      final _FakeHttp http = _FakeHttp(_movieBody);

      final ExternalContentPage page = await _adapter(http).fetchCatalog(
        shelf: ContentShelf.cdrama,
      );

      expect(page.items, isEmpty);
      expect(http.calls, isEmpty);
    });

    test('Reality TV shelf queries reality TV shows, not movies', () async {
      final _FakeHttp http = _FakeHttp(_tvBody);

      await _adapter(http).fetchCatalog(shelf: ContentShelf.realityTv);

      expect(http.calls.single.path, '/api/tmdb/discover/tv');
      expect(http.calls.single.queryParameters['with_genres'], '10764');
    });

    test('parses a movie page, upgrades posters and reports pagination',
        () async {
      final _FakeHttp http = _FakeHttp(_movieBody);
      final FourMovieContentAdapter adapter = _adapter(http);

      final ExternalContentPage page = await adapter.fetchCatalog(
        shelf: ContentShelf.trending,
        page: 2,
      );

      expect(http.calls, hasLength(1));
      expect(http.calls.first.path, '/api/tmdb/discover/movie');
      expect(http.calls.first.queryParameters['page'], '2');
      expect(
        http.calls.first.queryParameters['sort_by'],
        'popularity.desc',
      );

      expect(page.items, hasLength(2));
      expect(page.page, 2);
      expect(page.totalPages, 3);
      expect(page.hasMore, isTrue);

      final ExternalContent odyssey = page.items.first;
      expect(odyssey.sourceId, '4movie');
      expect(odyssey.externalId, '1368337');
      expect(odyssey.title, 'The Odyssey');
      expect(odyssey.type, ContentType.movie);
      expect(
        odyssey.posterUrl,
        'https://img.test/t/p/w780/5rhTDKUhPYvpdQIijFIs5VoWsON.jpg',
      );
      expect(odyssey.backdropUrl, 'https://img.test/t/p/w1280/back.jpg');
      expect(odyssey.releaseYear, 2026);
      expect(odyssey.rating, 7.8);
      expect(odyssey.language, 'en');
      expect(
        odyssey.genres,
        containsAll(<String>['Adventure', 'Fantasy', 'Action']),
      );
      expect(odyssey.providerReference, 'movie:1368337');

      final ExternalContent avengers = page.items[1];
      expect(
        avengers.posterUrl,
        'https://image.tmdb.org/t/p/w780/av.jpg',
      );
      expect(avengers.rating, isNull);
    });

    test('bollywood shelf filters Hindi originals', () async {
      final _FakeHttp http = _FakeHttp(_movieBody);
      final FourMovieContentAdapter adapter = _adapter(http);

      await adapter.fetchCatalog(shelf: ContentShelf.bollywood);

      expect(
        http.calls.first.queryParameters['with_original_language'],
        'hi',
      );
      expect(http.calls.first.path, '/api/tmdb/discover/movie');
    });

    test('anime shelf uses the tv discover endpoint and marks anime', () async {
      final _FakeHttp http = _FakeHttp(_tvBody);
      final FourMovieContentAdapter adapter = _adapter(http);

      final ExternalContentPage page = await adapter.fetchCatalog(
        shelf: ContentShelf.anime,
      );

      expect(http.calls.first.path, '/api/tmdb/discover/tv');
      expect(http.calls.first.queryParameters['with_genres'], '16');
      expect(
        http.calls.first.queryParameters['with_original_language'],
        'ja',
      );
      expect(page.items.single.title, 'One Piece');
      expect(page.items.single.type, ContentType.anime);
      expect(page.items.single.releaseYear, 1999);
      expect(page.items.single.providerReference, 'tv:37854');
    });

    test('donghua shelf asks for Chinese animation on TV', () async {
      final _FakeHttp http = _FakeHttp(_tvBody);
      final FourMovieContentAdapter adapter = _adapter(http);

      await adapter.fetchCatalog(shelf: ContentShelf.donghua);

      expect(http.calls.first.path, '/api/tmdb/discover/tv');
      expect(http.calls.first.queryParameters['with_genres'], '16');
      expect(
        http.calls.first.queryParameters['with_original_language'],
        'zh',
      );
    });

    test('rating sort maps to vote_average.desc', () async {
      final _FakeHttp http = _FakeHttp(_movieBody);
      final FourMovieContentAdapter adapter = _adapter(http);

      await adapter.fetchCatalog(sort: ContentSort.rating);

      expect(
        http.calls.first.queryParameters['sort_by'],
        'vote_average.desc',
      );
    });

    test('newest sort uses the right date field per media kind', () async {
      final _FakeHttp movie = _FakeHttp(_movieBody);
      await _adapter(movie).fetchCatalog(sort: ContentSort.newest);
      expect(
        movie.calls.first.queryParameters['sort_by'],
        'primary_release_date.desc',
      );

      final _FakeHttp tv = _FakeHttp(_tvBody);
      await _adapter(tv).fetchCatalog(
        shelf: ContentShelf.series,
        sort: ContentSort.newest,
      );
      expect(
        tv.calls.first.queryParameters['sort_by'],
        'first_air_date.desc',
      );
    });
  });

  group('FourMovieContentAdapter search', () {
    test('drops non-media results and maps movie/tv types', () async {
      final _FakeHttp http = _FakeHttp(_searchBody);
      final FourMovieContentAdapter adapter = _adapter(http);

      final ExternalContentPage page = await adapter.search('one piece');

      expect(http.calls.first.path, '/api/tmdb/search/multi');
      expect(http.calls.first.queryParameters['query'], 'one piece');
      expect(page.items, hasLength(2));
      expect(page.items.first.type, ContentType.anime);
      expect(page.items.last.type, ContentType.movie);
      expect(page.totalPages, 5);
    });

    test('blank query returns empty without a network call', () async {
      final _FakeHttp http = _FakeHttp(_searchBody);
      final FourMovieContentAdapter adapter = _adapter(http);

      final ExternalContentPage page = await adapter.search('   ');

      expect(page.items, isEmpty);
      expect(http.calls, isEmpty);
    });
  });

  group('FourMovieContentAdapter detail + failures', () {
    test('fetchDetail uses the movie endpoint and the genres array', () async {
      final _FakeHttp http = _FakeHttp(_detailBody);
      final FourMovieContentAdapter adapter = _adapter(http);

      const ExternalContent listing = ExternalContent(
        sourceId: '4movie',
        externalId: '1368337',
        title: 'The Odyssey',
        type: ContentType.movie,
      );

      final ExternalContent detail = await adapter.fetchDetail(listing);

      expect(http.calls.first.path, '/api/tmdb/movie/1368337');
      expect(detail.title, 'The Odyssey');
      expect(detail.overview, 'A long voyage.');
      expect(detail.genres, <String>['Adventure', 'Fantasy']);
      expect(detail.rating, 8.1);
      expect(detail.releaseYear, 2026);
    });

    test('404 maps to ContentSourceNotFoundException', () {
      final _FakeHttp http = _FakeHttp('missing', statusCode: 404);

      expect(
        _adapter(http).fetchCatalog(),
        throwsA(isA<ContentSourceNotFoundException>()),
      );
    });

    test('malformed JSON maps to ContentSourceParseException', () {
      final _FakeHttp http = _FakeHttp('<html>not json</html>');

      expect(
        _adapter(http).fetchCatalog(),
        throwsA(isA<ContentSourceParseException>()),
      );
    });

    test('exposes the documented identity and capabilities', () {
      final FourMovieContentAdapter adapter = _adapter(_FakeHttp('{}'));

      expect(adapter.id, '4movie');
      expect(adapter.displayName, '4Movie');
      expect(adapter.supportsSearch, isTrue);
    });
  });

  group('FourMovieContentAdapter fetchEpisodes', () {
    final String tvDetailBody = '''
{"id":37854,"name":"One Piece","seasons":[
  {"season_number":1,"episode_count":2},
  {"season_number":2,"episode_count":3}
]}
''';
    final String season1Body = '''
{"id":3572,"episodes":[
  {"season_number":1,"episode_number":1,"name":"Pilot","runtime":59,"still_path":"/p1.jpg"},
  {"season_number":1,"episode_number":2,"name":"The Journey","runtime":24,"still_path":"/p2.jpg"}
]}
''';
    final String season2Body = '''
{"id":3573,"episodes":[
  {"season_number":2,"episode_number":1,"name":"The Beginning","runtime":22,"still_path":"/p3.jpg"},
  {"season_number":2,"episode_number":2,"name":"The Ocean","runtime":25,"still_path":"/p4.jpg"},
  {"season_number":2,"episode_number":3,"name":"The Storm","runtime":30,"still_path":"/p5.jpg"}
]}
''';

    test('web series returns every episode across all seasons', () async {
      final _FakeHttp http = _FakeHttp(
        '{}',
        byPath: <String, String>{
          '/api/tmdb/tv/37854': tvDetailBody,
          '/api/tmdb/tv/37854/season/1': season1Body,
          '/api/tmdb/tv/37854/season/2': season2Body,
        },
      );
      final FourMovieContentAdapter adapter = _adapter(http);

      final List<Episode> episodes = await adapter.fetchEpisodes(
        const ExternalContent(
          sourceId: '4movie',
          externalId: '37854',
          title: 'One Piece',
          type: ContentType.webSeries,
        ),
      );

      expect(episodes, hasLength(5));
      expect(episodes.first.episodeNumber, 1);
      expect(episodes.last.episodeNumber, 3);
      expect(episodes.last.contentId, '4movie:tv:37854:s2:e3');
      expect(episodes.last.seasonId, 'ext:4movie:37854:s2');
      expect(
        http.calls.map((Uri uri) => uri.path).toList(),
        <String>[
          '/api/tmdb/tv/37854',
          '/api/tmdb/tv/37854/season/1',
          '/api/tmdb/tv/37854/season/2',
        ],
      );
    });

    test('movies expose no episode list', () async {
      final _FakeHttp http = _FakeHttp('{}');
      final FourMovieContentAdapter adapter = _adapter(http);

      final List<Episode> episodes = await adapter.fetchEpisodes(
        const ExternalContent(
          sourceId: '4movie',
          externalId: '1368337',
          title: 'The Odyssey',
          type: ContentType.movie,
        ),
      );

      expect(episodes, isEmpty);
      expect(http.calls, isEmpty);
    });
  });
}
