import 'package:flutter_test/flutter_test.dart';

import 'package:streamx/models/content_item.dart';
import 'package:streamx/models/episode.dart';
import 'package:streamx/models/external_content.dart';
import 'package:streamx/services/content/content_http_client.dart';
import 'package:streamx/services/content/content_source.dart';
import 'package:streamx/services/content/kisskh_content_adapter.dart';

const String _dramaEpisodesBody = '''
{
  "id": 1396,
  "title": "High School DxD",
  "status": "Completed",
  "episodesCount": 2,
  "episodes": [
    {"id": 39832, "number": 2, "sub": 0},
    {"id": 39831, "number": 1, "sub": 0}
  ]
}
''';

final class _FakeHttp {
  _FakeHttp(this.body);

  final String body;
  final List<Uri> calls = <Uri>[];

  late final ContentHttpClient client = ContentHttpClient(
    retries: 0,
    retryDelay: Duration.zero,
    fetcher: (Uri url, Map<String, String> headers) async {
      calls.add(url);
      return ContentHttpResponse(statusCode: 200, body: body);
    },
  );
}

KissKHContentAdapter _adapter(_FakeHttp http) {
  return KissKHContentAdapter(
    baseUrl: 'https://kisskh.test',
    httpClient: http.client,
  );
}

void main() {
  group('KissKHContentAdapter fetchCatalog', () {
    const String listBody = '''
{"data":[{"id":1,"title":"Test Drama","thumbnail":null}],"totalCount":1,"pageSize":20}
''';

    test('C-Drama shelf requests mainland-China dramas', () async {
      final _FakeHttp http = _FakeHttp(listBody);
      final KissKHContentAdapter adapter = _adapter(http);

      final ExternalContentPage page = await adapter.fetchCatalog(
        shelf: ContentShelf.cdrama,
      );

      expect(page.items, hasLength(1));
      expect(http.calls.single.path, '/api/DramaList/List');
      expect(http.calls.single.queryParameters['country'], '1');
    });

    test('unsupported shelves never touch the network', () async {
      final _FakeHttp http = _FakeHttp(listBody);

      final ExternalContentPage page = await _adapter(http).fetchCatalog(
        shelf: ContentShelf.hollywood,
      );

      expect(page.items, isEmpty);
      expect(http.calls, isEmpty);
    });
  });

  group('KissKHContentAdapter search', () {
    test('parses the bare-array Search response (C-Dramas in Explore)',
        () async {
      final _FakeHttp http = _FakeHttp(
        '[{"id":6158,"title":"Hidden Love (2023)","thumbnail":null}]',
      );

      final ExternalContentPage page = await _adapter(http).search('Hidden Love');

      expect(page.items, hasLength(1));
      expect(page.items.single.title, 'Hidden Love (2023)');
      expect(http.calls.single.path, '/api/DramaList/Search');
      expect(http.calls.single.queryParameters['q'], 'Hidden Love');
    });
  });

  group('KissKHContentAdapter fetchEpisodes', () {
    test('maps the upstream episode list, all episodes of the drama',
        () async {
      final _FakeHttp http = _FakeHttp(_dramaEpisodesBody);
      final KissKHContentAdapter adapter = _adapter(http);

      final List<Episode> episodes = await adapter.fetchEpisodes(
        const ExternalContent(
          sourceId: 'kisskh',
          externalId: '1396',
          title: 'High School DxD',
          type: ContentType.webSeries,
        ),
      );

      expect(episodes, hasLength(2));
      expect(episodes.map((Episode e) => e.episodeNumber), <int>[1, 2]);
      expect(episodes.first.contentId, 'kisskh:tv:1396:s1:e1');
      expect(episodes.last.contentId, 'kisskh:tv:1396:s1:e2');
      expect(http.calls.single.path, '/api/DramaList/Drama/1396');
    });

    test('includes fractional specials and keeps positional references',
        () async {
      final _FakeHttp http = _FakeHttp('''
{
  "id": 6158,
  "title": "Hidden Love (2023)",
  "episodes": [
    {"id": 129724, "number": 25.5},
    {"id": 129725, "number": 26},
    {"id": 128344, "number": 1}
  ]
}
''');
      final KissKHContentAdapter adapter = _adapter(http);

      final List<Episode> episodes = await adapter.fetchEpisodes(
        const ExternalContent(
          sourceId: 'kisskh',
          externalId: '6158',
          title: 'Hidden Love',
          type: ContentType.webSeries,
        ),
      );

      expect(episodes, hasLength(3));
      expect(
        episodes.map((Episode e) => e.episodeNumber),
        <int>[1, 2, 3],
      );
      expect(episodes[1].contentId, 'kisskh:tv:6158:s1:e2');
      expect(episodes[1].id, 'ext:kisskh:6158:e2');
      expect(episodes[1].title, 'Episode 25.5');
      expect(episodes[2].contentId, 'kisskh:tv:6158:s1:e3');
      expect(episodes[2].title, 'Episode 26');
    });

    test('no episode tree upstream yields an empty list (graceful)', () async {
      final _FakeHttp http = _FakeHttp('{}');
      final KissKHContentAdapter adapter = _adapter(http);

      final List<Episode> episodes = await adapter.fetchEpisodes(
        const ExternalContent(
          sourceId: 'kisskh',
          externalId: '999999',
          title: 'Unknown',
          type: ContentType.webSeries,
        ),
      );

      expect(episodes, isEmpty);
    });
  });
}
