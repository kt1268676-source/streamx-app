import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:streamx/models/resolved_video_source.dart';
import 'package:streamx/models/video_source.dart';
import 'package:streamx/services/content/content_http_client.dart';
import 'package:streamx/services/video/kisskh_signature.dart';
import 'package:streamx/services/video/kisskh_video_provider.dart';
import 'package:streamx/services/video/video_provider.dart';

/// Upstream detail captured from the live API: episodes arrive newest-first
/// and the finale special uses a fractional number.
const String _detailBody = '''
{"title":"Revenged Love","country":"China","episodes":[
  {"id":190076,"number":24},
  {"id":189898,"number":22},
  {"id":189981,"number":23},
  {"id":129724,"number":25.5}
]}
''';

const String _subtitleBody = '''
[{"src":"https://sub.test/Ep22.en.srt.txt1","label":"English","land":"en","default":true},
 {"src":"https://sub.test/Ep22.id.srt.txt1","label":"Indonesia","land":"id","default":false}]
''';

final class _FakeKissKh {
  _FakeKissKh({this.episodeBodies = const <int, String>{}});

  final Map<int, String> episodeBodies;
  final List<Uri> calls = <Uri>[];

  late final ContentHttpClient client = ContentHttpClient(
    retries: 0,
    retryDelay: Duration.zero,
    fetcher: (Uri url, Map<String, String> headers) async {
      calls.add(url);
      if (url.path.startsWith('/api/DramaList/Drama/')) {
        return const ContentHttpResponse(statusCode: 200, body: _detailBody);
      }
      if (url.path.startsWith('/api/Sub/')) {
        return const ContentHttpResponse(statusCode: 200, body: _subtitleBody);
      }
      if (url.path.startsWith('/api/DramaList/Episode/')) {
        final String id = url.pathSegments.last.split('.').first;
        final String body = episodeBodies[int.parse(id)] ??
            '{"Video":"https://hls.test/$id/index.m3u8","Type":1}';
        return ContentHttpResponse(statusCode: 200, body: body);
      }
      return const ContentHttpResponse(statusCode: 404, body: '');
    },
  );
}

VideoSource _source(String reference) => VideoSource(
      id: 'ext:kisskh:$reference',
      contentId: 'kisskh:$reference',
      provider: 'kisskh',
      providerReference: reference,
      quality: 'Auto',
      language: 'auto',
    );

void main() {
  group('KissKHVideoProvider.resolve', () {
    test('maps a positional episode to the sorted upstream id', () async {
      final _FakeKissKh http = _FakeKissKh();
      final KissKHVideoProvider provider =
          KissKHVideoProvider(httpClient: http.client);

      final ResolvedVideoSource resolved =
          await provider.resolve(source: _source('tv:10826:s1:e1'));

      final List<Uri> episodeCalls = http.calls
          .where((Uri uri) => uri.path.startsWith('/api/DramaList/Episode/'))
          .toList();
      expect(episodeCalls, hasLength(1));
      expect(episodeCalls.single.path, '/api/DramaList/Episode/189898.png');
      expect(
        episodeCalls.single.queryParameters['kkey'],
        KissKhSignature.videoKey(189898),
      );
      expect(resolved.playbackUrl, 'https://hls.test/189898/index.m3u8');
      expect(resolved.streamType, StreamType.hls);
      expect(resolved.language, 'chinese');
      expect(resolved.quality, 'Auto');
    });

    test('fractional/special episodes resolve by position, not by int', () async {
      final _FakeKissKh http = _FakeKissKh();
      final KissKHVideoProvider provider =
          KissKHVideoProvider(httpClient: http.client);

      await provider.resolve(source: _source('tv:10826:s1:e4'));

      final Uri episodeCall = http.calls.firstWhere(
        (Uri uri) => uri.path.startsWith('/api/DramaList/Episode/'),
      );
      expect(episodeCall.path, '/api/DramaList/Episode/129724.png');
    });

    test('parses subtitle tracks into absolute URLs', () async {
      final _FakeKissKh http = _FakeKissKh();
      final KissKHVideoProvider provider =
          KissKHVideoProvider(httpClient: http.client);

      final ResolvedVideoSource resolved =
          await provider.resolve(source: _source('tv:10826:s1:e2'));

      expect(resolved.subtitleTracks, hasLength(2));
      expect(resolved.subtitleTracks.first.language, 'en');
      expect(resolved.subtitleTracks.first.label, 'English');
      expect(
        resolved.subtitleTracks.first.url,
        'https://sub.test/Ep22.en.srt.txt1',
      );
    });

    test('throws when the requested episode position does not exist', () {
      final _FakeKissKh http = _FakeKissKh();
      final KissKHVideoProvider provider =
          KissKHVideoProvider(httpClient: http.client);

      expect(
        provider.resolve(source: _source('tv:10826:s1:e99')),
        throwsA(isA<SourceUnavailableException>()),
      );
    });

    test('throws when the upstream episode has no stream', () {
      final _FakeKissKh http = _FakeKissKh(
        episodeBodies: <int, String>{
          189898: '{"Video":null,"Type":1}',
        },
      );
      final KissKHVideoProvider provider =
          KissKHVideoProvider(httpClient: http.client);

      expect(
        provider.resolve(source: _source('tv:10826:s1:e1')),
        throwsA(isA<SourceUnavailableException>()),
      );
    });

    test('rejects malformed references', () {
      final KissKHVideoProvider provider =
          KissKHVideoProvider(httpClient: _FakeKissKh().client);
      expect(
        provider.resolve(source: _source('tv:not-a-number')),
        throwsA(isA<MalformedSourceException>()),
      );
    });
  });

  group('KissKH detail JSON', () {
    test('keeps every episode including fractional specials', () {
      final Map<String, dynamic> json =
          jsonDecode(_detailBody) as Map<String, dynamic>;
      expect((json['episodes'] as List<dynamic>), hasLength(4));
    });
  });
}
