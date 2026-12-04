import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/content_providers.dart';
import '../../../models/content_item.dart';
import '../../../models/external_content.dart';
import '../../../services/content/content_filters.dart';
import '../../../services/content/content_source_registry.dart';

/// Merge external + backend catalog results for one search grid.
///
/// Backend rows win on duplicates (they are the curated source). The key is
/// punctuation/case insensitive and year-aware, so `Re:ZERO` and `Re Zero`
/// (or a Chinese re-upload of the same show) collapse to one card. Adult
/// titles never reach the grid.
List<ContentItem> mergeCatalogResults(
  List<ContentItem> db,
  List<ContentItem> external,
) {
  final List<ContentItem> merged = <ContentItem>[];
  final Set<String> seen = <String>{};

  for (final ContentItem item in db) {
    if (isAdultContent(item.title)) continue;
    final String key = dedupeKeyFor(item.title, item.releaseYear);
    if (key.isEmpty) continue;
    if (seen.add(key)) merged.add(item);
  }
  for (final ContentItem item in external) {
    if (isAdultContent(item.title)) continue;
    final String key = dedupeKeyFor(item.title, item.releaseYear);
    if (key.isEmpty) continue;
    if (seen.contains(key)) continue;
    final bool duplicate = merged.any((ContentItem existing) =>
        titlesLikelySame(
          item.title,
          item.releaseYear,
          existing.title,
          existing.releaseYear,
        ));
    if (duplicate) continue;
    seen.add(key);
    merged.add(item);
  }
  return merged;
}

/// External catalog search across registered sources (fan-out via the
/// registry). Blank queries short-circuit to an empty list.
final externalSearchProvider =
    FutureProvider.family<List<ContentItem>, String>((ref, query) async {
  final String term = query.trim();
  if (term.isEmpty) return const <ContentItem>[];

  final ContentSourceRegistry registry =
      ref.watch(contentSourceRegistryProvider);
  final List<ExternalContent> results = await registry.searchAll(term);
  // Fuzzy upstream searches (KissKH especially) can return loosely related
  // titles; keep only those that plausibly answer the query.
  return results
      .where((ExternalContent item) => isRelevantToQuery(term, item.title))
      .map((ExternalContent item) => item.toContentItem())
      .toList(growable: false);
});
