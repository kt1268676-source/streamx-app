import 'package:flutter_test/flutter_test.dart';

import 'package:streamx/models/content_item.dart';
import 'package:streamx/models/external_content.dart';

void main() {
  group('ExternalContent', () {
    test('providerReference is movie:<id> for films and tv:<id> for series',
        () {
      const ExternalContent film = ExternalContent(
        sourceId: '4movie',
        externalId: '1368337',
        title: 'The Odyssey',
        type: ContentType.movie,
      );
      const ExternalContent show = ExternalContent(
        sourceId: '4movie',
        externalId: '37854',
        title: 'One Piece',
        type: ContentType.anime,
      );

      expect(film.providerReference, 'movie:1368337');
      expect(show.providerReference, 'tv:37854');
    });

    test('toContentItem maps fields and slugs genre categories', () {
      const ExternalContent item = ExternalContent(
        sourceId: '4movie',
        externalId: '1',
        title: 'X',
        type: ContentType.movie,
        posterUrl: 'https://img/x.jpg',
        backdropUrl: 'https://img/b.jpg',
        overview: 'Plot',
        releaseYear: 2026,
        rating: 7.5,
        genres: <String>['Science Fiction', 'Action'],
      );

      final ContentItem mapped = item.toContentItem();

      expect(mapped.id, '4movie:movie:1');
      expect(mapped.title, 'X');
      expect(mapped.type, ContentType.movie);
      expect(mapped.posterUrl, 'https://img/x.jpg');
      expect(mapped.bannerUrl, 'https://img/b.jpg');
      expect(mapped.description, 'Plot');
      expect(mapped.releaseYear, 2026);
      expect(mapped.rating, 7.5);
      expect(
        mapped.categories.map((category) => category.slug),
        <String>['science-fiction', 'action'],
      );
    });

    test('series cards use the tv provider reference in their id', () {
      const ExternalContent item = ExternalContent(
        sourceId: '4movie',
        externalId: '37854',
        title: 'One Piece',
        type: ContentType.anime,
      );

      expect(item.toContentItem().id, '4movie:tv:37854');
    });

    test('hasMore compares page against totalPages', () {
      const ExternalContentPage first = ExternalContentPage(
        items: <ExternalContent>[],
        page: 1,
        totalPages: 3,
      );
      const ExternalContentPage last = ExternalContentPage(
        items: <ExternalContent>[],
        page: 3,
        totalPages: 3,
      );

      expect(first.hasMore, isTrue);
      expect(last.hasMore, isFalse);
      expect(ExternalContentPage.empty.hasMore, isFalse);
    });
  });
}
