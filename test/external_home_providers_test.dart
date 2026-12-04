import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:streamx/core/providers/content_providers.dart';
import 'package:streamx/features/home/application/external_home_providers.dart';
import 'package:streamx/models/content_item.dart';
import 'package:streamx/models/external_content.dart';
import 'package:streamx/services/content/content_source.dart';
import 'package:streamx/services/content/content_source_registry.dart';

final class _FakeAdapter extends ContentSourceAdapter {
  _FakeAdapter({required this.items, this.id = '4movie'});

  final List<ExternalContent> items;
  final List<ContentShelf> shelves = <ContentShelf>[];

  @override
  final String id;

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
    shelves.add(shelf);
    return ExternalContentPage(items: items, page: page, totalPages: 1);
  }

  @override
  Future<ExternalContent> fetchDetail(ExternalContent item) async => item;

  @override
  Future<ExternalContentPage> search(String query, {int page = 1}) async {
    return ExternalContentPage(items: items, page: page, totalPages: 1);
  }
}

void main() {
  ProviderContainer containerWith(List<ContentSourceAdapter> adapters) {
    final ProviderContainer container = ProviderContainer(
      retry: (_, _) => null,
      overrides: [
        contentSourceRegistryProvider.overrideWithValue(
          ContentSourceRegistry(adapters: adapters),
        ),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  test('maps adapter catalog items to ContentItems', () async {
    final _FakeAdapter adapter = _FakeAdapter(
      items: const [
        ExternalContent(
          sourceId: '4movie',
          externalId: '1368337',
          title: 'The Odyssey',
          type: ContentType.movie,
          releaseYear: 2026,
          posterUrl: 'https://image.tmdb.org/t/p/w780/odyssey.jpg',
        ),
      ],
    );
    final ProviderContainer container = containerWith(<ContentSourceAdapter>[adapter]);

    final List<ContentItem> items =
        await container.read(externalShelfProvider(ContentShelf.hollywood).future);

    expect(items, hasLength(1));
    expect(items.single.id, '4movie:movie:1368337');
    expect(items.single.title, 'The Odyssey');
    expect(adapter.shelves.single, ContentShelf.hollywood);
  });

  test('falls back to the first adapter when 4movie is not registered',
      () async {
    final _FakeAdapter other = _FakeAdapter(
      id: 'other',
      items: const [
        ExternalContent(
          sourceId: 'other',
          externalId: '1',
          title: 'Other',
          type: ContentType.movie,
        ),
      ],
    );
    final ProviderContainer container = containerWith(<ContentSourceAdapter>[other]);

    final List<ContentItem> items =
        await container.read(externalShelfProvider(ContentShelf.trending).future);

    expect(items.single.id, 'other:movie:1');
  });

  test('merges items from every adapter that serves the shelf', () async {
    final _FakeAdapter first = _FakeAdapter(
      items: const [
        ExternalContent(
          sourceId: '4movie',
          externalId: '1368337',
          title: 'The Odyssey',
          type: ContentType.movie,
          releaseYear: 2026,
        ),
      ],
    );
    final _FakeAdapter second = _FakeAdapter(
      id: '7movies',
      items: const [
        ExternalContent(
          sourceId: '7movies',
          externalId: '881',
          title: 'Seven Worlds',
          type: ContentType.movie,
        ),
      ],
    );
    final ProviderContainer container = containerWith(
      <ContentSourceAdapter>[first, second],
    );

    final List<ContentItem> items =
        await container.read(externalShelfProvider(ContentShelf.trending).future);

    expect(items.map((ContentItem item) => item.id), <String>[
      '4movie:movie:1368337',
      '7movies:movie:881',
    ]);
  });

  test('returns an empty list when no adapters are registered', () async {
    final ProviderContainer container = containerWith(<ContentSourceAdapter>[]);

    final List<ContentItem> items =
        await container.read(externalShelfProvider(ContentShelf.trending).future);

    expect(items, isEmpty);
  });
}
