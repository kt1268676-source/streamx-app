import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:streamx/features/player/application/playback_providers.dart';
import 'package:streamx/features/details/application/content_providers.dart';
import 'package:streamx/models/resolved_video_source.dart';
import 'package:streamx/models/video_source.dart';
import 'package:streamx/services/video/video_provider.dart';
import 'package:streamx/core/providers/video_providers.dart';
import 'package:streamx/core/widgets/streamx_chips.dart';
import 'package:streamx/services/video/dev_video_provider.dart';
import 'package:streamx/services/video/video_resolution_service.dart';
import 'package:streamx/shared_widgets/source_badge_row.dart';

/// Stub service: passes the resolved row through untouched so tests can
/// assert WHICH row the language tap selected.
class _StubResolutionService extends VideoResolutionService {
  _StubResolutionService()
      : super(
          adapters: const <String, VideoProvider>{},
          fallbackAdapter: const DevVideoProvider(),
        );

  @override
  Future<ResolvedVideoSource> resolve(VideoSource source) {
    return Future<ResolvedVideoSource>.value(
      ResolvedVideoSource(
        sourceId: source.id,
        playbackUrl: source.providerReference,
        streamType: StreamType.hls,
        quality: source.quality,
        language: source.language,
      ),
    );
  }
}

/// HOTFIX: language-tag taps must re-resolve playback for the tapped
/// row's language — chips are tappable and switch the player state.
void main() {
  final List<VideoSource> multiLangSources = <VideoSource>[
    const VideoSource(
      id: 'src-hindi',
      contentId: 'content-1',
      provider: 'direct_hls',
      providerReference: 'https://resolver.test/playlist.m3u8?lang=hin',
      quality: '1080p',
      language: 'hindi',
      status: VideoSourceStatus.active,
      sortOrder: 5,
    ),
    const VideoSource(
      id: 'src-tamil',
      contentId: 'content-1',
      provider: 'direct_hls',
      providerReference: 'https://resolver.test/playlist.m3u8?lang=tam',
      quality: '1080p',
      language: 'tamil',
      status: VideoSourceStatus.active,
      sortOrder: 6,
    ),
    const VideoSource(
      id: 'src-telugu',
      contentId: 'content-1',
      provider: 'direct_hls',
      providerReference: 'https://resolver.test/playlist.m3u8?lang=tel',
      quality: '1080p',
      language: 'telugu',
      status: VideoSourceStatus.active,
      sortOrder: 7,
    ),
    // Same-language duplicate (e.g. second provider row) must collapse.
    const VideoSource(
      id: 'src-hindi-dup',
      contentId: 'content-1',
      provider: 'direct_hls',
      providerReference: 'https://resolver.test/playlist.m3u8?lang=hin-2',
      quality: '1080p',
      language: 'hindi',
      status: VideoSourceStatus.active,
      sortOrder: 8,
    ),
  ];

  group('selectedSourceIdProvider → playbackInfoProvider (language tap)', () {
    test('default resolves the FIRST row (sort_order priority)', () async {
      final ProviderContainer container = ProviderContainer(
        retry: (_, _) => null,
        overrides: [
          videoSourcesProvider(('content-1', null)).overrideWith(
            (ref) => Future<List<VideoSource>>.value(multiLangSources),
          ),
          videoResolutionServiceProvider.overrideWith(
            (ref) => _StubResolutionService(),
          ),
        ],
      );
      addTearDown(container.dispose);

      container.listen(playbackInfoProvider(('content-1', null)), (_, _) {});
      final ResolvedVideoSource playback = await container.read(
        playbackInfoProvider(('content-1', null)).future,
      );

      expect(playback.sourceId, 'src-hindi');
    });

    test('tapping a language tag re-resolves THAT row instantly', () async {
      final ProviderContainer container = ProviderContainer(
        retry: (_, _) => null,
        overrides: [
          videoSourcesProvider(('content-1', null)).overrideWith(
            (ref) => Future<List<VideoSource>>.value(multiLangSources),
          ),
          videoResolutionServiceProvider.overrideWith(
            (ref) => _StubResolutionService(),
          ),
        ],
      );
      addTearDown(container.dispose);

      container.listen(playbackInfoProvider(('content-1', null)), (_, _) {});

      // Simulate the Tamil chip tap: write the source id, then the
      // playback provider must resolve that exact row.
      container.read(selectedSourceIdProvider(('content-1', null)).notifier)
          .state = 'src-tamil';

      final ResolvedVideoSource playback = await container.read(
        playbackInfoProvider(('content-1', null)).future,
      );
      expect(playback.sourceId, 'src-tamil');
      expect(playback.language, 'tamil');

      // Switch again: Telugu tap swaps the player state source.
      container.read(selectedSourceIdProvider(('content-1', null)).notifier)
          .state = 'src-telugu';

      final ResolvedVideoSource switched = await container.read(
        playbackInfoProvider(('content-1', null)).future,
      );
      expect(switched.sourceId, 'src-telugu');
      expect(switched.language, 'telugu');
    });

    test('unknown selected id falls back to the primary row safely', () async {
      final ProviderContainer container = ProviderContainer(
        retry: (_, _) => null,
        overrides: [
          videoSourcesProvider(('content-1', null)).overrideWith(
            (ref) => Future<List<VideoSource>>.value(multiLangSources),
          ),
          videoResolutionServiceProvider.overrideWith(
            (ref) => _StubResolutionService(),
          ),
        ],
      );
      addTearDown(container.dispose);

      container.read(selectedSourceIdProvider(('content-1', null)).notifier)
          .state = 'ghost-id';
      container.listen(playbackInfoProvider(('content-1', null)), (_, _) {});

      final ResolvedVideoSource playback = await container.read(
        playbackInfoProvider(('content-1', null)).future,
      );
      expect(playback.sourceId, 'src-hindi');
    });
  });

  group('SourceBadgeRow language tags (tap + dedupe + selection)', () {
    VideoSource? captured;
    late ProviderContainer container;
    setUp(() {
      captured = null;
      container = ProviderContainer(retry: (_, _) => null);
    });
    tearDown(() => container.dispose);

    Future<void> pumpRow(
      WidgetTester tester, {
      String? selectedSourceId,
    }) async {
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: Scaffold(
              body: SourceBadgeRow(
                sources: multiLangSources,
                selectedSourceId: selectedSourceId,
                onSourceSelected: (VideoSource source) => captured = source,
              ),
            ),
          ),
        ),
      );
      await tester.pump();
    }

    testWidgets('renders ONE tag per language (duplicates collapse)',
        (WidgetTester tester) async {
      await pumpRow(tester);
      expect(find.text('1080p · hindi'), findsOneWidget);
      expect(find.text('1080p · tamil'), findsOneWidget);
      expect(find.text('1080p · telugu'), findsOneWidget);
      expect(find.byType(StreamXBadge), findsNWidgets(3));
    });

    testWidgets('tapping a language tag emits THAT row to the callback',
        (WidgetTester tester) async {
      await pumpRow(tester);
      await tester.tap(find.text('1080p · tamil'));
      await tester.pump();
      expect(captured?.id, 'src-tamil');

      await tester.tap(find.text('1080p · telugu'));
      await tester.pump();
      expect(captured?.id, 'src-telugu');
    });

    testWidgets('selected chip renders filled, others unfilled',
        (WidgetTester tester) async {
      await pumpRow(tester, selectedSourceId: 'src-tamil');
      final StreamXBadge tamil = tester.widget<StreamXBadge>(
        find.ancestor(
          of: find.text('1080p · tamil'),
          matching: find.byType(StreamXBadge),
        ),
      );
      final StreamXBadge hindi = tester.widget<StreamXBadge>(
        find.ancestor(
          of: find.text('1080p · hindi'),
          matching: find.byType(StreamXBadge),
        ),
      );
      expect(tamil.filled, isTrue);
      expect(hindi.filled, isFalse);
    });

    testWidgets('without a callback the tags stay informational',
        (WidgetTester tester) async {
      // Details preview path: onSourceSelected == null → no gesture.
      captured = const VideoSource(
        id: 'sentinel',
        contentId: 'content-1',
        provider: 'direct_hls',
        providerReference: 'x',
        quality: '1080p',
        language: 'hindi',
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SourceBadgeRow(sources: multiLangSources),
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.text('1080p · tamil'), warnIfMissed: false);
      await tester.pump();
      expect(captured?.id, 'sentinel');
    });
  });
}
