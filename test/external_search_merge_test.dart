import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:streamx/core/providers/content_providers.dart';
import 'package:streamx/features/search/application/external_search_providers.dart';
import 'package:streamx/models/content_item.dart';
import 'package:streamx/models/external_content.dart';
import 'package:streamx/services/content/content_source.dart';
import 'package:streamx/services/content/content_source_registry.dart';

final class _FakeAdapter extends ContentSourceAdapter {
  _FakeAdapter({required this.items});

  final List<ExternalContent> items;
  final List<String> searchCalls = <String>[];

  @override
  final String id = '4movie';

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
    return ExternalContentPage(items: items, page: page, totalPages: 1);
  }

  @override
  Future<ExternalContent> fetchDetail(ExternalContent item) async => item;

  @override
  Future<ExternalContentPage> search(String query, {int page = 1}) async {
    searchCalls.add(query);
    return ExternalContentPage(items: items, page: page, totalPages: 1);
  }
}

void main() {
  group('mergeCatalogResults', () {
    test('keeps backend rows first and dedupes external matches', () {
      final List<ContentItem> merged = mergeCatalogResults(
        <ContentItem>[
          ContentItem(
            id: 'db-1',
            title: 'The Odyssey',
            type: ContentType.movie,
            releaseYear: 2026,
          ),
        ],
        <ContentItem>[
          ContentItem(
            id: '4movie:movie:1368337',
            title: 'the odyssey',
            type: ContentType.movie,
            releaseYear: 2026,
          ),
          ContentItem(
            id: '4movie:movie:2',
            title: 'Other',
            type: ContentType.movie,
          ),
        ],
      );

      expect(merged.map((ContentItem item) => item.id), <String>[
        'db-1',
        '4movie:movie:2',
      ]);
    });
  });

  group('externalSearchProvider', () {
    test('blank queries short-circuit without hitting the registry', () async {
      final _FakeAdapter adapter = _FakeAdapter(
        items: const <ExternalContent>[ExternalContent(sourceId: '4movie', externalId: '1', title: 'X', type: ContentType.movie)],
      );
      final ProviderContainer container = ProviderContainer(
        retry: (_, _) => null,
        overrides: [
          contentSourceRegistryProvider.overrideWithValue(
            ContentSourceRegistry(adapters: <ContentSourceAdapter>[adapter]),
          ),
        ],
      );
      addTearDown(container.dispose);

      final List<ContentItem> items =
          await container.read(externalSearchProvider('   ').future);

      expect(items, isEmpty);
      expect(adapter.searchCalls, isEmpty);
    });

    test('maps registry search results to external content items', () async {
      final _FakeAdapter adapter = _FakeAdapter(
        items: const <ExternalContent>[
          ExternalContent(
            sourceId: '4movie',
            externalId: '1368337',
            title: 'The Odyssey',
            type: ContentType.movie,
            releaseYear: 2026,
          ),
        ],
      );
      final ProviderContainer container = ProviderContainer(
        retry: (_, _) => null,
        overrides: [
          contentSourceRegistryProvider.overrideWithValue(
            ContentSourceRegistry(adapters: <ContentSourceAdapter>[adapter]),
          ),
        ],
      );
      addTearDown(container.dispose);

      final List<ContentItem> items =
          await container.read(externalSearchProvider('odyssey').future);

      expect(items.single.id, '4movie:movie:1368337');
      expect(adapter.searchCalls, <String>['odyssey']);
    });
  });
}
