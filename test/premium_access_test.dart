import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:streamx/core/providers/backend_providers.dart';
import 'package:streamx/core/providers/video_providers.dart';
import 'package:streamx/features/auth/domain/user_profile.dart';
import 'package:streamx/features/details/application/vip_access.dart';
import 'package:streamx/features/player/application/playback_providers.dart';
import 'package:streamx/models/content_item.dart';
import 'package:streamx/models/resolved_video_source.dart';
import 'package:streamx/models/video_source.dart';
import 'package:streamx/repositories/content_repository.dart';
import 'package:streamx/services/video/dev_video_provider.dart';
import 'package:streamx/services/video/video_provider.dart';
import 'package:streamx/services/video/video_resolution_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final SupabaseClient _offlineClient = SupabaseClient(
  'https://example.test',
  'anon',
);

VideoSource _movieSource() => VideoSource(
      id: 'src-1',
      contentId: 'content-1',
      provider: 'dev',
      providerReference: 'demo-hls',
      quality: '1080p',
      language: 'japanese',
      status: VideoSourceStatus.active,
    );

class _VipGateRepository extends ContentRepository {
  _VipGateRepository() : super(_offlineClient);

  @override
  Future<List<VideoSource>> getVideoSources({
    required String contentId,
    String? episodeId,
  }) async {
    throw const VipRequiredException(
      'VIP_REQUIRED: active VIP access is required for this title.',
    );
  }
}

class _OpenRepository extends ContentRepository {
  _OpenRepository({this.rows = const <VideoSource>[]}) : super(_offlineClient);

  final List<VideoSource> rows;

  @override
  Future<List<VideoSource>> getVideoSources({
    required String contentId,
    String? episodeId,
  }) async {
    return rows;
  }
}

class _StubResolutionService extends VideoResolutionService {
  _StubResolutionService()
      : super(adapters: const <String, VideoProvider>{}, fallbackAdapter: const DevVideoProvider());

  @override
  Future<ResolvedVideoSource> resolve(VideoSource source) {
    return Future<ResolvedVideoSource>.value(
      ResolvedVideoSource(
        sourceId: source.id,
        playbackUrl: 'https://example.test/stub.m3u8',
        streamType: StreamType.hls,
        quality: source.quality,
        language: source.language,
      ),
    );
  }
}

UserProfile _profile({DateTime? premiumUntil}) => UserProfile(
      id: 'user-1',
      email: 'keshav@streamx.test',
      displayName: 'Keshav',
      createdAt: DateTime(2026, 11, 1),
      premiumUntil: premiumUntil,
    );

ContentItem _content({required bool isVip}) => ContentItem(
      id: 'content-1',
      title: 'VIP Gate Test',
      type: ContentType.movie,
      isVip: isVip,
    );

void main() {
  group('playbackInfoProvider VIP access control (Phase 12)', () {
    test('unlocked title resolves server rows → provider-neutral playback', () async {
      final ProviderContainer container = ProviderContainer(
        // Riverpod 3 default retry (exponential backoff) re-schedules failed
        // providers and keeps .future pending forever; disable it so error
        // tests complete deterministically.
        retry: (_, _) => null,
        overrides: [
          contentRepositoryProvider.overrideWith(
            (ref) => _OpenRepository(rows: <VideoSource>[_movieSource()]),
          ),
          videoResolutionServiceProvider.overrideWith(
            (ref) => _StubResolutionService(),
          ),
        ],
      );
      addTearDown(container.dispose);

      // Keep playbackInfoProvider alive so its future emits or throws. Without
      // a listener, the autoDispose FutureProvider family element is torn down
      // mid-flight and the read future completes with a dispose StateError
      // instead of the real exception.
      container.listen(playbackInfoProvider(('content-1', null)), (_, _) {});
      final ResolvedVideoSource playback = await container.read(
        playbackInfoProvider(('content-1', null)).future,
      );

      expect(playback.sourceId, 'src-1');
      expect(playback.playbackUrl, 'https://example.test/stub.m3u8');
      expect(playback.streamType, StreamType.hls);
    });

    test('server VIP refusal (VipRequiredException) blocks playback — '
        'propagates untouched as the authorization error', () async {
      final ProviderContainer container = ProviderContainer(
        retry: (_, _) => null,
        overrides: [
          contentRepositoryProvider.overrideWith(
            (ref) => _VipGateRepository(),
          ),
          videoResolutionServiceProvider.overrideWith(
            (ref) => _StubResolutionService(),
          ),
        ],
      );
      addTearDown(container.dispose);

      // The state listener keeps the autoDispose family element alive so the
      // VipRequiredException raised by the server-side gate surfaces fully
      // intact (a dispose StateError would otherwise mask it).
      container.listen(playbackInfoProvider(('content-1', null)), (_, _) {});
      await expectLater(
        container.read(playbackInfoProvider(('content-1', null)).future),
        throwsA(
          isA<VipRequiredException>().having(
            (VipRequiredException e) => e.message,
            'message',
            contains('VIP_REQUIRED'),
          ),
        ),
      );
    });

    test('no accessible sources → graceful SourceUnavailableException',
        () async {
      final ProviderContainer container = ProviderContainer(
        retry: (_, _) => null,
        overrides: [
          contentRepositoryProvider.overrideWith(
            (ref) => _OpenRepository(),
          ),
          videoResolutionServiceProvider.overrideWith(
            (ref) => _StubResolutionService(),
          ),
        ],
      );
      addTearDown(container.dispose);

      // Same keep-alive requirement: with no sources the provider must surface
      // its own graceful SourceUnavailableException, not a dispose StateError.
      container.listen(playbackInfoProvider(('content-1', null)), (_, _) {});
      await expectLater(
        container.read(playbackInfoProvider(('content-1', null)).future),
        throwsA(isA<SourceUnavailableException>()),
      );
    });
  });

  group('isVipLockedForUser (details CTA gate — UI convenience only)', () {
    test('free content is never locked, even for guests', () {
      expect(
        isVipLockedForUser(_content(isVip: false), null),
        isFalse,
      );
    });

    test('VIP content locks guests / signed-out users', () {
      expect(isVipLockedForUser(_content(isVip: true), null), isTrue);
    });

    test('VIP content locks free users (no premium window)', () {
      expect(
        isVipLockedForUser(_content(isVip: true), _profile()),
        isTrue,
      );
    });

    test('VIP content unlocks users with a FUTURE premium window', () {
      expect(
        isVipLockedForUser(
          _content(isVip: true),
          _profile(premiumUntil: DateTime.now().add(const Duration(days: 7))),
        ),
        isFalse,
      );
    });

    test('VIP content re-locks EXPIRED premium windows', () {
      expect(
        isVipLockedForUser(
          _content(isVip: true),
          _profile(premiumUntil: DateTime(2020, 1, 1)),
        ),
        isTrue,
      );
    });
  });
}