import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/content_providers.dart';
import '../../../models/content_item.dart';
import '../../../models/external_content.dart';
import '../../../services/content/content_filters.dart';
import '../../../services/content/content_source.dart';
import '../../../services/content/content_source_registry.dart';

/// One external home rail, keyed by shelf.
///
/// Fans out across every registered adapter that serves the shelf and
/// merges the results. Sources that are unreachable or do not serve this
/// shelf fail typed and are skipped, so a single dead host never blanks the
/// whole rail. When no adapter is registered the rail resolves to an empty
/// list and the UI hides it.
///
/// The provider is `autoDispose` so every visit to Home (and every app
/// resume that rebuilds the screen) re-queries upstream instead of serving
/// a session-long cache — that is what makes newly released episodes and
/// movies appear without restarting the app.
final externalShelfProvider =
    FutureProvider.autoDispose.family<List<ContentItem>, ContentShelf>(
        (ref, shelf) async {
  final ContentSourceRegistry registry =
      ref.watch(contentSourceRegistryProvider);

  final List<ContentItem> merged = <ContentItem>[];
  final Set<String> seen = <String>{};

  // Fetch every adapter in parallel with a short cap. The old sequential
  // loop waited 12s+ per dead mirror before showing any cards.
  Future<ExternalContentPage?> fetch(ContentSourceAdapter adapter) async {
    try {
      return await adapter
          .fetchCatalog(shelf: shelf)
          .timeout(const Duration(seconds: 6));
    } on Object {
      return null;
    }
  }

  final List<ExternalContentPage?> pages =
      await Future.wait(registry.adapters.map(fetch));
  for (final ExternalContentPage? page in pages) {
    if (page == null) continue;
    for (final ExternalContent item in page.items) {
      if (isAdultContent(item.title, genres: item.genres)) continue;
      final String key = dedupeKeyFor(item.title, item.releaseYear);
      if (key.isEmpty) continue;
      final bool duplicate = merged.any((ContentItem existing) =>
          titlesLikelySame(
            item.title,
            item.releaseYear,
            existing.title,
            existing.releaseYear,
          ));
      if (duplicate) continue;
      if (seen.add(key)) merged.add(item.toContentItem());
    }
  }

  return merged;
});
