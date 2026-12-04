import 'package:flutter_test/flutter_test.dart';

import 'package:streamx/models/content_item.dart';
import 'package:streamx/models/external_content.dart';
import 'package:streamx/services/content/content_source.dart';

/// Minimal adapter proving the contract is implementable without a real
/// network layer.
final class _FakeAdapter extends ContentSourceAdapter {
  @override
  String get id => 'fake';

  @override
  String get displayName => 'Fake';

  @override
  bool get supportsSearch => true;

  @override
  Future<ExternalContentPage> fetchCatalog({
    ContentShelf shelf = ContentShelf.trending,
    int page = 1,
    ContentSort sort = ContentSort.popularity,
  }) async {
    return ExternalContentPage.empty;
  }

  @override
  Future<ExternalContent> fetchDetail(ExternalContent item) async => item;

  @override
  Future<ExternalContentPage> search(String query, {int page = 1}) async {
    return ExternalContentPage.empty;
  }
}

void main() {
  group('ContentSourceException', () {
    test('every subtype is a ContentSourceException with a typed toString', () {
      const List<ContentSourceException> errors = <ContentSourceException>[
        ContentSourceUnavailableException('down'),
        ContentSourceNotFoundException('missing'),
        ContentSourceParseException('bad json'),
        ContentSourceUnsupportedException('not supported'),
        ContentSourceCrashedException('boom'),
      ];

      for (final ContentSourceException error in errors) {
        expect(error, isA<ContentSourceException>());
        expect(error.message, isNotEmpty);
        expect(error.toString(), startsWith('${error.runtimeType}:'));
      }
    });

    test('sealed hierarchy exhaustiveness — every subtype stays branchable',
        () {
      // Compile-time guard: adding/removing a failure kind breaks this
      // switch, keeping call-site error branches honest.
      String describe(ContentSourceException error) => switch (error) {
            ContentSourceUnavailableException() => 'unavailable',
            ContentSourceNotFoundException() => 'not-found',
            ContentSourceParseException() => 'parse',
            ContentSourceUnsupportedException() => 'unsupported',
            ContentSourceCrashedException() => 'crashed',
          };

      expect(
        describe(const ContentSourceUnavailableException('x')),
        'unavailable',
      );
      expect(describe(const ContentSourceParseException('x')), 'parse');
    });
  });

  group('ContentShelf', () {
    test('exposes the spec categories with stable slugs and labels', () {
      expect(
        ContentShelf.values.map((ContentShelf shelf) => shelf.slug),
        <String>[
          'trending',
          'hollywood',
          'bollywood',
          'tollywood',
          'anime',
          'donghua',
          'series',
          'kdrama',
          'cdrama',
          'realitytv',
        ],
      );
      expect(ContentShelf.hollywood.label, 'Hollywood');
      expect(ContentShelf.bollywood.label, 'Bollywood');
      expect(ContentShelf.tollywood.label, 'Tollywood');
      expect(ContentShelf.anime.label, 'Anime');
      expect(ContentShelf.donghua.label, 'Donghua');
      expect(ContentShelf.kdrama.label, 'K-Drama');
      expect(ContentShelf.cdrama.label, 'C-Drama');
      expect(ContentShelf.realityTv.label, 'Reality TV');
    });
  });

  group('ContentSourceAdapter', () {
    test('is implementable with the documented contract', () async {
      final _FakeAdapter adapter = _FakeAdapter();

      expect(adapter.id, 'fake');
      expect(adapter.displayName, 'Fake');
      expect(adapter.supportsSearch, isTrue);
      expect(await adapter.fetchCatalog(), isA<ExternalContentPage>());
      expect(await adapter.search('x'), isA<ExternalContentPage>());

      const ExternalContent item = ExternalContent(
        sourceId: 'fake',
        externalId: '1',
        title: 'T',
        type: ContentType.movie,
      );
      expect(await adapter.fetchDetail(item), item);
    });
  });
}
