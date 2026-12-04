import 'package:flutter_test/flutter_test.dart';

import 'package:streamx/models/content_item.dart';
import 'package:streamx/models/external_content.dart';
import 'package:streamx/services/content/content_source.dart';
import 'package:streamx/services/content/content_source_registry.dart';

final class _FakeAdapter extends ContentSourceAdapter {
  _FakeAdapter({
    required this.id,
    this.supportsSearch = true,
    this.items = const <ExternalContent>[],
    this.error,
    this.log,
  });

  @override
  final String id;

  @override
  final bool supportsSearch;

  final List<ExternalContent> items;
  final Object? error;
  final List<String>? log;

  @override
  String get displayName => id;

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
    log?.add('$id:$query');
    if (error != null) throw error!;
    return ExternalContentPage(items: items, page: page, totalPages: 1);
  }
}

ExternalContent _item(String sourceId, String externalId) {
  return ExternalContent(
    sourceId: sourceId,
    externalId: externalId,
    title: '$sourceId-$externalId',
    type: ContentType.movie,
  );
}

void main() {
  group('ContentSourceRegistry lookup', () {
    test('finds adapters by id and returns null for unknown ids', () {
      final ContentSourceRegistry registry = ContentSourceRegistry(
        adapters: <ContentSourceAdapter>[
          _FakeAdapter(id: 'a'),
          _FakeAdapter(id: 'b'),
        ],
      );

      expect(registry.adapterFor('a')?.id, 'a');
      expect(registry.adapterFor('b')?.id, 'b');
      expect(registry.adapterFor('missing'), isNull);
      expect(registry.adapters, hasLength(2));
    });
  });

  group('ContentSourceRegistry.searchAll', () {
    test('blank query returns empty without calling any adapter', () async {
      final List<String> log = <String>[];
      final ContentSourceRegistry registry = ContentSourceRegistry(
        adapters: <ContentSourceAdapter>[_FakeAdapter(id: 'a', log: log)],
      );

      expect(await registry.searchAll('   '), isEmpty);
      expect(log, isEmpty);
    });

    test('merges results in adapter order and dedupes repeated items',
        () async {
      final ContentSourceRegistry registry = ContentSourceRegistry(
        adapters: <ContentSourceAdapter>[
          _FakeAdapter(
            id: 'a',
            items: <ExternalContent>[_item('a', '1'), _item('a', '1')],
          ),
          _FakeAdapter(
            id: 'b',
            items: <ExternalContent>[_item('b', '2')],
          ),
        ],
      );

      final List<ExternalContent> merged = await registry.searchAll('x');

      expect(
        merged.map((ExternalContent item) => item.title),
        <String>['a-1', 'b-2'],
      );
    });

    test('skips adapters that do not support search', () async {
      final List<String> log = <String>[];
      final ContentSourceRegistry registry = ContentSourceRegistry(
        adapters: <ContentSourceAdapter>[
          _FakeAdapter(id: 'no-search', supportsSearch: false, log: log),
          _FakeAdapter(id: 'yes', log: log),
        ],
      );

      await registry.searchAll('x');

      expect(log, <String>['yes:x']);
    });

    test('tolerates one failing adapter when another succeeds', () async {
      final ContentSourceRegistry registry = ContentSourceRegistry(
        adapters: <ContentSourceAdapter>[
          _FakeAdapter(
            id: 'broken',
            error: const ContentSourceUnavailableException('down'),
          ),
          _FakeAdapter(id: 'ok', items: <ExternalContent>[_item('ok', '1')]),
        ],
      );

      final List<ExternalContent> merged = await registry.searchAll('x');

      expect(merged.single.title, 'ok-1');
    });

    test('rethrows the first error when every adapter fails', () {
      final ContentSourceRegistry registry = ContentSourceRegistry(
        adapters: <ContentSourceAdapter>[
          _FakeAdapter(
            id: 'a',
            error: const ContentSourceUnavailableException('down-a'),
          ),
          _FakeAdapter(
            id: 'b',
            error: const ContentSourceParseException('bad-b'),
          ),
        ],
      );

      expect(
        registry.searchAll('x'),
        throwsA(isA<ContentSourceUnavailableException>()),
      );
    });

    test('returns empty when no adapter supports search', () async {
      final ContentSourceRegistry registry = ContentSourceRegistry(
        adapters: <ContentSourceAdapter>[
          _FakeAdapter(id: 'a', supportsSearch: false),
        ],
      );

      expect(await registry.searchAll('x'), isEmpty);
    });
  });
}
