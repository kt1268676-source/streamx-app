import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:streamx/models/content_item.dart';
import 'package:streamx/models/external_content.dart';
import 'package:streamx/models/resolved_video_source.dart';
import 'package:streamx/services/content/content_http_client.dart';
import 'package:streamx/services/content/content_source.dart';
import 'package:streamx/services/content/html_listing_parser.dart';
import 'package:streamx/services/content/seven_movies_content_adapter.dart';

const String _listingHtml = '''
<html><body>
  <a href="/movie/500"><img src="/a.jpg" alt="Seven Alpha"></a>
  <a href="/series/9"><img src="/s.jpg" alt="Seven Show"></a>
</body></html>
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

SevenMoviesContentAdapter _adapter(_FakeHttp http) {
  return SevenMoviesContentAdapter(
    baseUrl: 'https://7movies.test',
    httpClient: http.client,
  );
}

void main() {
  group('SevenMoviesContentAdapter', () {
    test('parses the home listing and paginates with ?page=', () async {
      final _FakeHttp http = _FakeHttp(_listingHtml);

      final ExternalContentPage page =
          await _adapter(http).fetchCatalog(page: 3);

      expect(http.calls.single.queryParameters['page'], '3');
      expect(page.items, hasLength(2));
      expect(page.items.first.title, 'Seven Alpha');
      expect(page.items.last.type, ContentType.webSeries);
    });

    test('unsupported shelves throw ContentSourceUnsupportedException', () {
      final _FakeHttp http = _FakeHttp(_listingHtml);

      expect(
        _adapter(http).fetchCatalog(shelf: ContentShelf.tollywood),
        throwsA(isA<ContentSourceUnsupportedException>()),
      );
    });

    test('search is declared unsupported', () {
      final _FakeHttp http = _FakeHttp(_listingHtml);

      expect(
        _adapter(http).search('x'),
        throwsA(isA<ContentSourceUnsupportedException>()),
      );
      expect(http.calls, isEmpty);
    });

    test('network timeouts become ContentSourceUnavailableException', () {
      final ContentHttpClient client = ContentHttpClient(
        retries: 0,
        retryDelay: Duration.zero,
        fetcher: (Uri url, Map<String, String> headers) async {
          throw TimeoutException('slow');
        },
      );
      final SevenMoviesContentAdapter adapter = SevenMoviesContentAdapter(
        baseUrl: 'https://7movies.test',
        httpClient: client,
      );

      expect(
        adapter.fetchCatalog(),
        throwsA(isA<ContentSourceUnavailableException>()),
      );
    });

    test('extractStreams returns the page candidates', () async {
      final _FakeHttp http = _FakeHttp(
        '<iframe src="/embed/2"></iframe>'
        '<script>{"file":"https://cdn.test/y.m3u8"}</script>',
      );

      final List<HtmlStreamCandidate> streams = await _adapter(http)
          .extractStreams(_item('https://7movies.test/movie/500'));

      expect(streams, hasLength(2));
      expect(streams.first.streamType, StreamType.hls);
    });

    test('extractStreams fails typed when the page has no stream', () {
      final _FakeHttp http = _FakeHttp('<html><body>nothing</body></html>');

      expect(
        _adapter(http).extractStreams(
          _item('https://7movies.test/movie/500'),
        ),
        throwsA(isA<ContentSourceUnavailableException>()),
      );
    });

    test('fetchDetail returns the matching card', () async {
      final _FakeHttp http = _FakeHttp(_listingHtml);

      final ExternalContent detail = await _adapter(http).fetchDetail(
        _item('https://7movies.test/movie/500'),
      );

      expect(detail.title, 'Seven Alpha');
    });

    test('exposes the documented identity', () {
      final SevenMoviesContentAdapter adapter = _adapter(_FakeHttp(''));

      expect(adapter.id, '7movies');
      expect(adapter.displayName, '7Movies');
    });
  });
}

ExternalContent _item(String externalId) {
  return ExternalContent(
    sourceId: '7movies',
    externalId: externalId,
    title: 'Seven Alpha',
    type: ContentType.movie,
  );
}
