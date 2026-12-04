import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:streamx/core/providers/content_providers.dart';
import 'package:streamx/features/details/application/content_providers.dart';
import 'package:streamx/models/content_item.dart';
import 'package:streamx/models/external_content.dart';
import 'package:streamx/models/video_source.dart';
import 'package:streamx/services/content/content_source.dart';
import 'package:streamx/services/content/content_source_registry.dart';
import 'package:streamx/services/video/video_provider.dart';

/// Fake external adapter that answers detail lookups from a fixture.
final class _FakeAdapter extends ContentSourceAdapter {
  _FakeAdapter({required this.detail});

  final ExternalContent detail;
  int detailCalls = 0;
  final List<ExternalContent> requested = <ExternalContent>[];

  @override
  String get id => '4movie';

  @override
  String get displayName => '4Movie';

  @override
  bool get supportsSearch => true;

  @override
  Future<ExternalContentPage> fetchCatalog({
    ContentShelf shelf = ContentShelf.trending,
    int page = 1,
    ContentSort sort = ContentSort.popularity,
  }) async {
    return ExternalContentPage(items: <ExternalContent>[detail], page: 1, totalPages: 1);
  }

  @override
  Future<ExternalContent> fetchDetail(ExternalContent item) async {
    detailCalls++;
    requested.add(item);
    return detail;
  }

  @override
  Future<ExternalContentPage> search(String query, {int page = 1}) async {
    return ExternalContentPage(items: <ExternalContent>[detail], page: 1, totalPages: 1);
  }
}

void main() {
  late _FakeAdapter adapter;
  late ProviderContainer container;

  setUp(() {
    adapter = _FakeAdapter(
      detail: const ExternalContent(
        sourceId: '4movie',
        externalId: '1368337',
        title: 'The Odyssey',
        type: ContentType.movie,
        releaseYear: 2026,
        posterUrl: 'https://image.tmdb.org/t/p/w780/odyssey.jpg',
      ),
    );
    container = ProviderContainer(
      retry: (_, _) => null,
      overrides: [
        contentSourceRegistryProvider.overrideWithValue(
          ContentSourceRegistry(adapters: <ContentSourceAdapter>[adapter]),
        ),
      ],
    );
    addTearDown(container.dispose);
  });

  group('contentDetailProvider (external)', () {
    test('resolves the detail through the matching adapter', () async {
      final ContentItem? item = await container.read(
        contentDetailProvider('4movie:movie:1368337').future,
      );

      expect(item, isNotNull);
      expect(item!.title, 'The Odyssey');
      expect(item.id, '4movie:movie:1368337');
      expect(adapter.detailCalls, 1);
    });

    test('passes the parsed reference to the adapter', () async {
      await container.read(contentDetailProvider('4movie:tv:37854').future);

      expect(adapter.requested.single.externalId, '37854');
      expect(adapter.requested.single.type, ContentType.webSeries);
    });

    test('unknown source resolves to null instead of calling Supabase',
        () async {
      final ContentItem? item =
          await container.read(contentDetailProvider('nope:movie:1').future);

      expect(item, isNull);
      expect(adapter.detailCalls, 0);
    });
  });

  group('videoSourcesProvider (external)', () {
    test('produces one active provider-neutral source', () async {
      final List<VideoSource> sources = await container.read(
        videoSourcesProvider(('4movie:movie:1368337', null)).future,
      );

      expect(sources, hasLength(1));
      final VideoSource source = sources.single;
      expect(source.provider, '4movie');
      expect(source.providerReference, 'movie:1368337');
      expect(source.contentId, '4movie:movie:1368337');
      expect(source.status, VideoSourceStatus.active);
      expect(source.quality, 'Auto');
      expect(source.language, 'auto');
      expect(source.episodeId, isNull);
    });

    test('tv refs keep the tv provider reference and episode id', () async {
      final List<VideoSource> sources = await container.read(
        videoSourcesProvider(('4movie:tv:37854', 'ep-1')).future,
      );

      final VideoSource source = sources.single;
      expect(source.provider, '4movie');
      expect(source.providerReference, 'tv:37854');
      expect(source.episodeId, 'ep-1');
    });

    test('unknown source fails typed for playback', () {
      expect(
        container.read(videoSourcesProvider(('nope:movie:1', null)).future),
        throwsA(isA<SourceUnavailableException>()),
      );
    });
  });
}
