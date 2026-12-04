import 'package:flutter_test/flutter_test.dart';

import 'package:streamx/models/resolved_video_source.dart';
import 'package:streamx/models/video_source.dart';
import 'package:streamx/services/video/dev_video_provider.dart';
import 'package:streamx/services/video/video_provider.dart';
import 'package:streamx/services/video/video_resolution_service.dart';

VideoSource _source({
  String provider = 'dev',
  String reference = 'demo-hls',
  String quality = '1080p',
  String language = 'hindi',
}) {
  return VideoSource(
    id: 'src-1',
    contentId: 'content-1',
    provider: provider,
    providerReference: reference,
    quality: quality,
    language: language,
    status: VideoSourceStatus.active,
    sortOrder: 0,
  );
}

/// Adapter that crashes with a non-VideoProvider error, verifying the
/// service's graceful normalisation.
final class _CrashingProvider extends VideoProvider {
  const _CrashingProvider();

  @override
  String get id => 'crash';

  @override
  Future<ResolvedVideoSource> resolve({required VideoSource source}) async {
    throw StateError('boom');
  }
}

/// Adapter that always returns an already-expired playback link.
final class _ExpiredProvider extends VideoProvider {
  const _ExpiredProvider();

  @override
  String get id => 'expired';

  @override
  Future<ResolvedVideoSource> resolve({required VideoSource source}) async {
    return ResolvedVideoSource(
      sourceId: source.id,
      playbackUrl: 'https://example.test/manifest.m3u8',
      streamType: StreamType.hls,
      quality: source.quality,
      language: source.language,
      expiresAt: DateTime(2020, 1, 1),
    );
  }
}

void main() {
  group('StreamType.ofUrl', () {
    test('classifies hls / mp4 / embed from extensions', () {
      expect(
        StreamType.ofUrl('https://cdn.test/x/manifest.m3u8?token=abc'),
        StreamType.hls,
      );
      expect(StreamType.ofUrl('https://cdn.test/x/file.mp4'), StreamType.mp4);
      expect(
        StreamType.ofUrl('https://cdn.test/watch?v=abc'),
        StreamType.embed,
      );
    });
  });

  group('ResolvedVideoSource', () {
    test('non-expiring links are never expired', () {
      const ResolvedVideoSource stable = ResolvedVideoSource(
        sourceId: 's',
        playbackUrl: 'https://x.test',
        streamType: StreamType.hls,
        quality: '720p',
        language: 'english',
      );
      expect(stable.isExpired, isFalse);
    });

    test('past expiresAt marks the link expired', () {
      final ResolvedVideoSource dead = ResolvedVideoSource(
        sourceId: 's',
        playbackUrl: 'https://x.test',
        streamType: StreamType.hls,
        quality: '720p',
        language: 'english',
        expiresAt: DateTime(2020, 1, 1),
      );
      expect(dead.isExpired, isTrue);
    });
  });

  group('DevVideoProvider', () {
    const DevVideoProvider dev = DevVideoProvider();

    test(
        'resolves tag references to the demo HLS stream keeping metadata',
        () async {
      final ResolvedVideoSource resolved =
          await dev.resolve(source: _source());

      expect(resolved.sourceId, 'src-1');
      expect(resolved.streamType, StreamType.hls);
      expect(resolved.quality, '1080p');
      expect(resolved.language, 'hindi');
      expect(resolved.playbackUrl, kDevDemoStreamUrl);
      expect(resolved.isExpired, isFalse);
    });

    test('passes absolute URLs through and classifies mp4', () async {
      final ResolvedVideoSource resolved = await dev.resolve(
        source: _source(reference: 'https://files.test/movie.mp4'),
      );

      expect(resolved.playbackUrl, 'https://files.test/movie.mp4');
      expect(resolved.streamType, StreamType.mp4);
    });

    test('blank provider_reference fails with MalformedSourceException', () {
      expect(
        dev.resolve(source: _source(reference: '   ')),
        throwsA(isA<MalformedSourceException>()),
      );
    });
  });

  group('VideoResolutionService', () {
    test(
        'unknown provider without fallback throws UnsupportedProviderException',
        () async {
      final VideoResolutionService service = VideoResolutionService(
        adapters: const <String, VideoProvider>{},
      );

      expect(
        service.resolve(_source(provider: 'r2')),
        throwsA(isA<UnsupportedProviderException>()),
      );
    });

    test(
        'dev fallback keeps unknown providers working during testing',
        () async {
      final VideoResolutionService service = VideoResolutionService(
        adapters: const <String, VideoProvider>{},
        fallbackAdapter: const DevVideoProvider(),
      );

      final ResolvedVideoSource resolved =
          await service.resolve(_source(provider: 'unknown-host'));

      expect(resolved.streamType, StreamType.hls);
      expect(resolved.playbackUrl, kDevDemoStreamUrl);
    });

    test('wraps adapter crashes into ProviderCrashedException', () {
      final VideoResolutionService service = VideoResolutionService(
        adapters: const <String, VideoProvider>{'dev': _CrashingProvider()},
      );

      expect(
        service.resolve(_source()),
        throwsA(
          isA<ProviderCrashedException>().having(
            (ProviderCrashedException e) => e.message,
            'message',
            contains('failed unexpectedly'),
          ),
        ),
      );
      expect(service, isNotNull);
    });

    test('refuses to hand out expired resolved links', () {
      final VideoResolutionService service = VideoResolutionService(
        adapters: const <String, VideoProvider>{'expired': _ExpiredProvider()},
      );

      expect(
        service.resolve(_source(provider: 'expired')),
        throwsA(isA<SourceUnavailableException>()),
      );
    });

    test('rethrows adapter VideoProviderException untouched', () {
      final VideoResolutionService service = VideoResolutionService(
        adapters: const <String, VideoProvider>{'dev': DevVideoProvider()},
      );

      expect(
        service.resolve(_source(reference: '')),
        throwsA(isA<MalformedSourceException>()),
      );
    });
  });

  group('VipRequiredException (Phase 12)', () {
    test('is a VideoProviderException the player/UI can branch on', () {
      const VipRequiredException error = VipRequiredException(
        'VIP_REQUIRED: active VIP access is required for this title.',
      );

      expect(error, isA<VideoProviderException>());
      expect(error.message, contains('VIP_REQUIRED'));
      expect(error.toString(), startsWith('VipRequiredException:'));
    });

    test('sealed hierarchy exhaustiveness — every subtype stays branchable',
        () {
      // Compile-time exhaustiveness guard: adding/removing a failure kind
      // breaks this switch, keeping the player's error branches honest.
      String describe(VideoProviderException error) => switch (error) {
            SourceUnavailableException() => 'unavailable',
            UnsupportedProviderException() => 'unsupported',
            MalformedSourceException() => 'malformed',
            ProviderCrashedException() => 'crashed',
            VipRequiredException() => 'vip-required',
          };

      const VipRequiredException vipError = VipRequiredException(
        'VIP_REQUIRED: locked',
      );
      expect(describe(vipError), 'vip-required');
    });
  });
}
