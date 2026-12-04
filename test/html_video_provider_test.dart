import 'package:flutter_test/flutter_test.dart';

import 'package:streamx/models/resolved_video_source.dart';
import 'package:streamx/models/video_source.dart';
import 'package:streamx/services/content/content_http_client.dart';
import 'package:streamx/services/content/content_source.dart';
import 'package:streamx/services/content/html_listing_parser.dart';
import 'package:streamx/services/video/html_video_provider.dart';
import 'package:streamx/services/video/video_provider.dart';

final class _FakeFetcher {
  _FakeFetcher(this.responses);

  final Map<Uri, ContentHttpResponse> responses;

  Future<ContentHttpResponse> call(Uri url, Map<String, String> headers) async {
    final ContentHttpResponse? response = responses[url];
    if (response == null) {
      throw ContentSourceUnavailableException('not found in fake');
    }
    return response;
  }
}

void main() {
  group('HtmlVideoProvider', () {
    final HtmlListingParser parser = const HtmlListingParser();
    final _FakeFetcher fakeFetcher = _FakeFetcher(<Uri, ContentHttpResponse>{
      Uri.parse('https://movieboxonline.net/movie/1'): ContentHttpResponse(
        statusCode: 200,
        body:
            '<html><body><iframe src="https://cdn.movieboxonline.net/embed/abc"></iframe>'
            '<video src="https://cdn.movieboxonline.net/hls/index.m3u8"></video></body></html>',
      ),
      Uri.parse('https://7movies.ac/movie/9'): ContentHttpResponse(
        statusCode: 200,
        body: '<html><body></body></html>',
      ),
    });
    final ContentHttpClient http = ContentHttpClient(
      fetcher: fakeFetcher.call,
      timeout: const Duration(seconds: 2),
      retries: 0,
    );

    test('resolves the first HLS candidate from the watch page', () async {
      final HtmlVideoProvider provider = HtmlVideoProvider(
        sourceId: 'movieboxonline',
        baseUrl: 'https://movieboxonline.net',
        httpClient: http,
        parser: parser,
      );

      final ResolvedVideoSource resolved = await provider.resolve(
        source: const VideoSource(
          id: 'src-1',
          contentId: 'movieboxonline:movie:https://movieboxonline.net/movie/1',
          provider: 'movieboxonline',
          providerReference: 'movie:https://movieboxonline.net/movie/1',
          quality: 'Auto',
          language: 'auto',
          status: VideoSourceStatus.active,
        ),
      );

      expect(resolved.playbackUrl, contains('index.m3u8'));
      expect(resolved.streamType, StreamType.hls);
      expect(resolved.quality, 'Auto');
      expect(resolved.language, 'auto');
    });

    test('throws typed when the watch page has no streams', () async {
      final HtmlVideoProvider provider = HtmlVideoProvider(
        sourceId: '7movies',
        baseUrl: 'https://7movies.ac',
        httpClient: http,
        parser: parser,
      );

      await expectLater(
        provider.resolve(
          source: const VideoSource(
            id: 'src-2',
            contentId: '7movies:movie:https://7movies.ac/movie/9',
            provider: '7movies',
            providerReference: 'movie:https://7movies.ac/movie/9',
            quality: 'Auto',
            language: 'auto',
            status: VideoSourceStatus.active,
          ),
        ),
        throwsA(isA<SourceUnavailableException>()),
      );
    });
  });
}
