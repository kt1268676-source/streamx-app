import 'package:flutter_test/flutter_test.dart';

import 'package:streamx/features/search/application/search_providers.dart';
import 'package:streamx/models/category.dart';
import 'package:streamx/models/content_item.dart';

ContentItem _item(String id, {List<Category> categories = const []}) {
  return ContentItem(
    id: id,
    title: 'Title $id',
    type: ContentType.movie,
    categories: categories,
  );
}

void main() {
  group('filterByCategory', () {
    final List<ContentItem> items = <ContentItem>[
      _item(
        'action',
        categories: const [Category(id: '1', name: 'Action', slug: 'action')],
      ),
      _item(
        'comedy',
        categories: const [Category(id: '2', name: 'Comedy', slug: 'comedy')],
      ),
      _item('plain'),
    ];

    test('returns everything when no chip is selected', () {
      expect(filterByCategory(items, null), items);
      expect(filterByCategory(items, ''), items);
    });

    test('keeps only items in the selected category', () {
      final List<ContentItem> action = filterByCategory(items, 'action');
      expect(action.map((ContentItem item) => item.id), <String>['action']);
    });

    test('an unknown slug yields an empty list (never the old results)', () {
      expect(filterByCategory(items, 'nope'), isEmpty);
    });
  });
}
