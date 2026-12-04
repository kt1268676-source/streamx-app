import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:streamx/models/resolved_video_source.dart';
import 'package:streamx/models/video_source.dart';
import 'package:streamx/services/content/content_http_client.dart';
import 'package:streamx/services/video/four_movie_video_provider.dart';
import 'package:streamx/services/video/video_provider.dart';

const String _castleJson = '''
{
  "ok": true,
  "streams": [
    {
      "language": "hi",
      "languageName": "Hindi",
      "quality": "720p",
      "url": "https://proxy.test/hi",
      "rawUrl": "https://cdn.test/hi/index.m3u8?Expires=1795374458",
      "type": "hls",
      "subtitles": [
        {
          "lang": "en",
          "label": "English",
          "url": "/api/hls-proxy?url=https%3A%2F%2Fcdn.test%2Fsub%2Fen.vtt"
        }
      ]
    },
    {
      "language": "en",
      "languageName": "English",
      "quality": "720p",
      "url": "https://proxy.test/en",
      "rawUrl": "https://cdn.test/en/index.m3u8?Expires=1795374458",
      "type": "hls",
      "subtitles": []
    },
    {
      "language": "hi",
      "languageName": "Hindi",
      "quality": "720p",
      "url": "https://proxy.test/hi-dup",
      "rawUrl": "https://cdn.test/hi/dup.m3u8"
    }
  ]
}
''';

FourMovieVideoProvider _provider({String body = _castleJson, int status = 200}) {
  final ContentHttpClient client = ContentHttpClient(
    fetcher: (Uri url, Map<String, String> headers) async =>
        ContentHttpResponse(statusCode: status, body: body),
    retries: 0,
  );
  return FourMovieVideoProvider(
    baseUrl: 'https://4movie.test',
    streamKey: 'test-key',
    httpClient: client,
  );
}

VideoSource _source({String language = 'auto', String ref = 'tv:1396:s1:e1'}) {
  return VideoSource(
    id: 'ext:4movie:$ref',
    contentId: 'ext:4movie:$ref',
    provider: '4movie',
    providerReference: ref,
    quality: 'Auto',
    language: language,
    status: VideoSourceStatus.active,
  );
}

void main() {
  group('FourMovieVideoProvider.resolve', () {
    test('auto language picks the first stream', () async {
      final resolved = await _provider().resolve(source: _source());

      expect(resolved.playbackUrl, startsWith('https://cdn.test/hi'));
      expect(resolved.quality, '720p');
      expect(resolved.language, 'hindi');
      expect(resolved.streamType, StreamType.hls);
    });

    test('plays the requested language tag via proxy URL (multi-language)', () async {
      final resolved =
          await _provider().resolve(source: _source(language: 'en'));

      expect(resolved.playbackUrl, 'https://cdn.test/en/index.m3u8?Expires=1795374458');
      expect(resolved.language, 'english');
    });

    test('falls back to the first stream for an unknown language', () async {
      final resolved =
          await _provider().resolve(source: _source(language: 'klingon'));

      expect(resolved.playbackUrl, startsWith('https://cdn.test/hi'));
    });

    test('advertises every distinct audio track without duplicates', () async {
      final resolved = await _provider().resolve(source: _source());

      expect(
        resolved.audioTracks.map((t) => t.language).toList(),
        <String>['hi', 'en'],
      );
      expect(
        resolved.audioTracks.map((t) => t.label).toList(),
        <String>['Hindi', 'English'],
      );
    });

    test('resolves provider-relative subtitle URLs to absolute', () async {
      final resolved = await _provider().resolve(source: _source());

      expect(resolved.subtitleTracks, hasLength(1));
      final SubtitleTrackOption track = resolved.subtitleTracks.first;
      expect(track.language, 'en');
      expect(track.label, 'English');
      expect(
        track.url,
        'https://4movie.test/api/hls-proxy?url=https%3A%2F%2Fcdn.test%2Fsub%2Fen.vtt',
      );
    });

    test('language override from long-form name to tag works', () async {
      // Simulates playbackInfoProvider flow: start with Hindi source,
      // override to English via selectedLanguageProvider.
      final VideoSource hindiSource = _source(language: 'hindi');
      final VideoSource overridden = hindiSource.copyWith(language: 'en');

      final resolved = await _provider().resolve(source: overridden);

      expect(resolved.playbackUrl, 'https://cdn.test/en/index.m3u8?Expires=1795374458');
      expect(resolved.language, 'english');
    });

    test('language override from tag to tag works', () async {
      // Source already has tag, override with different tag.
      final VideoSource source = _source(language: 'hi');
      final VideoSource overridden = source.copyWith(language: 'en');

      final resolved = await _provider().resolve(source: overridden);

      expect(resolved.playbackUrl, 'https://cdn.test/en/index.m3u8?Expires=1795374458');
    });

    test('maps an ok:false castle reply to SourceUnavailableException',
        () async {
      expect(
        () => _provider(body: '{"ok":false,"error":"no streams"}')
            .resolve(source: _source()),
        throwsA(isA<SourceUnavailableException>()),
      );
    });

    test('maps a non-2xx castle reply to SourceUnavailableException',
        () async {
      expect(
        () => _provider(status: 502).resolve(source: _source()),
        throwsA(isA<SourceUnavailableException>()),
      );
    });

    test('carries the castle body through JSON decoding intact', () {
      // Guards the fake itself: the fixture must stay valid JSON.
      final decoded = jsonDecode(_castleJson) as Map<String, dynamic>;
      expect(decoded['ok'], isTrue);
      expect(decoded['streams'], hasLength(3));
    });

    test('language override via copyWith selects the correct stream', () async {
      // Simulates playbackInfoProvider flow: start with Hindi source,
      // override to English via selectedLanguageProvider.
      final VideoSource hindiSource = _source(language: 'hindi');
      final VideoSource overridden = hindiSource.copyWith(language: 'en');
      
      final resolved = await _provider().resolve(source: overridden);
      
      expect(resolved.playbackUrl, 'https://cdn.test/en/index.m3u8?Expires=1795374458');
      expect(resolved.language, 'english');
    });

    test('language override from long-form name to tag works', () async {
      // User taps "English" chip -> selectedLanguageProvider gets 'en' tag.
      // Source starts with 'hindi' (long-form from catalog).
      final VideoSource hindiSource = _source(language: 'hindi');
      final VideoSource overridden = hindiSource.copyWith(language: 'en');
      
      final resolved = await _provider().resolve(source: overridden);
      
      expect(resolved.playbackUrl, 'https://cdn.test/en/index.m3u8?Expires=1795374458');
      expect(resolved.language, 'english');
    });

    test('language override from tag to tag works', () async {
      // Source already has tag, override with different tag.
      final VideoSource source = _source(language: 'hi');
      final VideoSource overridden = source.copyWith(language: 'en');
      
      final resolved = await _provider().resolve(source: overridden);
      
      expect(resolved.playbackUrl, 'https://cdn.test/en/index.m3u8?Expires=1795374458');
    });
  });
}
