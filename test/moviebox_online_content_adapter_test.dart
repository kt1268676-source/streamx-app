import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:streamx/models/content_item.dart';
import 'package:streamx/models/external_content.dart';
import 'package:streamx/models/resolved_video_source.dart';
import 'package:streamx/services/content/content_http_client.dart';
import 'package:streamx/services/content/content_source.dart';
import 'package:streamx/services/content/html_listing_parser.dart';
import 'package:streamx/services/content/moviebox_online_content_adapter.dart';

const String _listingHtml = '''
<html><body>
  <a href="/movie/123"><img src="/a.jpg" alt="Alpha"></a>
  <a href="/anime/77"><img src="/p.jpg" alt="Anime X"></a>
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

MovieBoxOnlineContentAdapter _adapter(_FakeHttp http) {
  return MovieBoxOnlineContentAdapter(
    baseUrl: 'https://movieboxonline.test',
    httpClient: http.client,
  );
}

void main() {
  group('MovieBoxOnlineContentAdapter', () {
    test('parses the home listing and paginates with ?page=', () async {
      final _FakeHttp http = _FakeHttp(_listingHtml);

      final ExternalContentPage page =
          await _adapter(http).fetchCatalog(page: 2);

      expect(http.calls.single.queryParameters['page'], '2');
      expect(page.items, hasLength(2));
      expect(page.items.first.title, 'Alpha');
      expect(page.items.last.type, ContentType.anime);
      expect(page.hasMore, isTrue);
    });

    test('page 1 does not append a page query', () async {
      final _FakeHttp http = _FakeHttp(_listingHtml);

      await _adapter(http).fetchCatalog();

      expect(http.calls.single.queryParameters, isEmpty);
    });

    test('unsupported shelves throw ContentSourceUnsupportedException', () {
      final _FakeHttp http = _FakeHttp(_listingHtml);

      expect(
        _adapter(http).fetchCatalog(shelf: ContentShelf.tollywood),
        throwsA(isA<ContentSourceUnsupportedException>()),
      );
      expect(http.calls, isEmpty);
    });

    test('search is declared unsupported', () {
      final _FakeHttp http = _FakeHttp(_listingHtml);
      final MovieBoxOnlineContentAdapter adapter = _adapter(http);

      expect(adapter.supportsSearch, isFalse);
      expect(
        adapter.search('one piece'),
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
      final MovieBoxOnlineContentAdapter adapter =
          MovieBoxOnlineContentAdapter(
        baseUrl: 'https://movieboxonline.test',
        httpClient: client,
      );

      expect(
        adapter.fetchCatalog(),
        throwsA(isA<ContentSourceUnavailableException>()),
      );
    });

    test('extractStreams returns the page candidates', () async {
      final _FakeHttp http = _FakeHttp(
        '<iframe src="/embed/1"></iframe>'
        '<script>{"file":"https://cdn.test/x.m3u8"}</script>',
      );

      final List<HtmlStreamCandidate> streams = await _adapter(http)
          .extractStreams(_item('https://movieboxonline.test/movie/123'));

      expect(streams, hasLength(2));
      expect(streams.first.streamType, StreamType.hls);
    });

    test('extractStreams fails typed when the page has no stream', () {
      final _FakeHttp http = _FakeHttp('<html><body>nothing</body></html>');

      expect(
        _adapter(http).extractStreams(
          _item('https://movieboxonline.test/movie/123'),
        ),
        throwsA(isA<ContentSourceUnavailableException>()),
      );
    });

    test('fetchDetail returns the matching card', () async {
      final _FakeHttp http = _FakeHttp(_listingHtml);

      final ExternalContent detail = await _adapter(http).fetchDetail(
        _item('https://movieboxonline.test/movie/123'),
      );

      expect(detail.title, 'Alpha');
      expect(detail.externalId, 'https://movieboxonline.test/movie/123');
    });

    test('fetchDetail fails typed when the card is missing', () {
      final _FakeHttp http = _FakeHttp(_listingHtml);

      expect(
        _adapter(http).fetchDetail(
          _item('https://movieboxonline.test/movie/999'),
        ),
        throwsA(isA<ContentSourceNotFoundException>()),
      );
    });

    test('exposes the documented identity', () {
      final MovieBoxOnlineContentAdapter adapter = _adapter(_FakeHttp(''));

      expect(adapter.id, 'movieboxonline');
      expect(adapter.displayName, 'MovieBoxOnline');
    });
  });
}

ExternalContent _item(String externalId) {
  return ExternalContent(
    sourceId: 'movieboxonline',
    externalId: externalId,
    title: 'Alpha',
    type: ContentType.movie,
  );
}
