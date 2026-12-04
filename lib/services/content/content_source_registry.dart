import '../../models/external_content.dart';
import 'content_filters.dart';
import 'content_source.dart';

/// Registry of external catalog adapters.
///
/// Mirrors the `VideoResolutionService` registry convention: adapters are
/// registered once (in `content_providers.dart`) and every UI/import call
/// goes through this lookup. Adding a source never touches call sites.
final class ContentSourceRegistry {
  ContentSourceRegistry({required List<ContentSourceAdapter> adapters})
      : _adapters = List<ContentSourceAdapter>.unmodifiable(adapters);

  final List<ContentSourceAdapter> _adapters;

  /// Registered adapters in wiring order (first = preferred/default).
  List<ContentSourceAdapter> get adapters => _adapters;

  ContentSourceAdapter? adapterFor(String id) {
    for (final ContentSourceAdapter adapter in _adapters) {
      if (adapter.id == id) return adapter;
    }
    return null;
  }

  /// Fan-out search across every search-capable adapter.
  ///
  /// Partial results beat none: a failing source is ignored while another
  /// succeeds. When every attempted source fails, the first typed error is
  /// rethrown so the UI can show a real message instead of an empty grid.
  ///
  /// Every result is passed through the shared catalog hygiene rules:
  ///  - adult titles are dropped everywhere;
  ///  - fuzzy upstream hits that do not match the query are dropped;
  ///  - the same work returned by several sources (or in several languages)
  ///    is rendered once, preferring the original Japanese/Korean listing.
  Future<List<ExternalContent>> searchAll(String query, {int page = 1}) async {
    final String term = query.trim();
    if (term.isEmpty) return const <ExternalContent>[];

    final List<ContentSourceAdapter> candidates = _adapters
        .where((ContentSourceAdapter adapter) => adapter.supportsSearch)
        .toList(growable: false);
    if (candidates.isEmpty) return const <ExternalContent>[];

    final List<Object> outcomes = await Future.wait<Object>(
      candidates.map((ContentSourceAdapter adapter) async {
        try {
          return await adapter.search(term, page: page);
        } on Object catch (error) {
          return error;
        }
      }),
    );

    final List<ExternalContent> merged = <ExternalContent>[];
    final Map<String, int> indexByKey = <String, int>{};
    Object? firstError;
    bool anySucceeded = false;

    for (final Object outcome in outcomes) {
      if (outcome is! ExternalContentPage) {
        firstError ??= outcome;
        continue;
      }
      anySucceeded = true;
      for (final ExternalContent item in outcome.items) {
        if (isAdultContent(item.title, genres: item.genres)) continue;

        final String key = dedupeKeyFor(item.title, item.releaseYear);
        final int? existingIndex = indexByKey[key];
        if (existingIndex == null) {
          final int duplicateIndex = merged.indexWhere(
            (ExternalContent existing) => titlesLikelySame(
              item.title,
              item.releaseYear,
              existing.title,
              existing.releaseYear,
            ),
          );
          if (duplicateIndex >= 0) {
            if (_languageRank(item.language) >
                _languageRank(merged[duplicateIndex].language)) {
              merged[duplicateIndex] = item;
            }
            continue;
          }
          indexByKey[key] = merged.length;
          merged.add(item);
        } else if (_languageRank(item.language) >
            _languageRank(merged[existingIndex].language)) {
          merged[existingIndex] = item;
        }
      }
    }

    if (!anySucceeded && firstError != null) {
      if (firstError is ContentSourceException) throw firstError;
      throw ContentSourceCrashedException(
        'Content source search crashed: $firstError',
      );
    }

    return merged;
  }

  /// Original-language listings win a cross-source duplicate so a Japanese
  /// anime is not replaced by a Chinese re-upload of the same title.
  static int _languageRank(String? language) {
    return switch (language) {
      'ja' => 3,
      'ko' => 2,
      'zh' => 1,
      _ => 0,
    };
  }
}
