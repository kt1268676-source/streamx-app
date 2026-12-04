import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/providers/backend_providers.dart';
import '../../../../models/category.dart';
import '../../../../models/content_item.dart';

/// Category chips for the search/filter screen.
final categoriesProvider = FutureProvider<List<Category>>(
  (ref) => ref.watch(contentRepositoryProvider).getCategories(),
);

/// Selected category slug for filter chips (null = all). Toggling the
/// same slug clears the filter.
class SelectedCategoryController extends Notifier<String?> {
  @override
  String? build() => null;

  void toggle(String slug) {
    state = state == slug ? null : slug;
  }

  void clear() => state = null;
}

final selectedCategoryProvider =
    NotifierProvider<SelectedCategoryController, String?>(
  SelectedCategoryController.new,
);

/// Current submitted search term (empty = browse mode).
class SearchTermController extends Notifier<String> {
  @override
  String build() => '';

  void submit(String value) => state = value.trim();

  void clear() => state = '';
}

final submittedSearchTermProvider =
    NotifierProvider<SearchTermController, String>(SearchTermController.new);

/// Category filter applied to search hits — the SQL search has no slug
/// argument, so the selected chip is enforced on the joined categories
/// instead of silently showing the unfiltered search again.
List<ContentItem> filterByCategory(List<ContentItem> items, String? slug) {
  if (slug == null || slug.isEmpty) return items;
  return items
      .where((ContentItem item) =>
          item.categories.any((Category category) => category.slug == slug))
      .toList(growable: false);
}

/// Browse/search results: submitted term → ilike search, otherwise the
/// selected category (or the whole catalog when both empty).
final searchResultsProvider = FutureProvider.family<
    List<ContentItem>, ({String query, String? slug})>(
  (ref, params) async {
    final repo = ref.watch(contentRepositoryProvider);
    if (params.query.isNotEmpty) {
      return filterByCategory(
        await repo.searchContent(params.query),
        params.slug,
      );
    }
    return repo.listContent(categorySlug: params.slug, limit: 40);
  },
);
