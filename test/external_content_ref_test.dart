import 'package:flutter_test/flutter_test.dart';

import 'package:streamx/models/content_item.dart';
import 'package:streamx/models/external_content.dart';

void main() {
  group('ExternalContentRef.tryParse', () {
    test('parses a movie ref', () {
      final ExternalContentRef ref =
          ExternalContentRef.tryParse('4movie:movie:1368337')!;

      expect(ref.sourceId, '4movie');
      expect(ref.providerReference, 'movie:1368337');
      expect(ref.externalId, '1368337');
      expect(ref.isMovie, isTrue);
      expect(ref.contentType, ContentType.movie);
    });

    test('parses a tv ref', () {
      final ExternalContentRef ref =
          ExternalContentRef.tryParse('4movie:tv:37854')!;

      expect(ref.sourceId, '4movie');
      expect(ref.providerReference, 'tv:37854');
      expect(ref.externalId, '37854');
      expect(ref.isMovie, isFalse);
      expect(ref.contentType, ContentType.webSeries);
    });

    test('keeps colon-bearing HTML external ids intact', () {
      final ExternalContentRef ref = ExternalContentRef.tryParse(
        'movieboxonline:movie:https://movieboxonline.net/movie/1',
      )!;

      expect(ref.sourceId, 'movieboxonline');
      expect(
        ref.externalId,
        'https://movieboxonline.net/movie/1',
      );
    });

    test('returns null for DB ids and junk', () {
      expect(
        ExternalContentRef.tryParse('5f0c1a52-0000-4000-8000-000000000000'),
        isNull,
      );
      expect(ExternalContentRef.tryParse('4movie'), isNull);
      expect(ExternalContentRef.tryParse('4movie:1368337'), isNull);
      expect(ExternalContentRef.tryParse(':movie:1'), isNull);
      expect(ExternalContentRef.tryParse(''), isNull);
    });
  });
}
