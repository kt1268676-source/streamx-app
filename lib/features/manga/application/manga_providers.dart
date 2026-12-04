import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/providers/backend_providers.dart';
import '../data/asurascans_adapter.dart';
import '../data/manga_source.dart';
import '../data/mangadex_adapter.dart';
import '../data/qtoon_adapter.dart';
import '../data/webtoons_adapter.dart';
import 'mangadex_client.dart';
import 'reading_progress_repository.dart';

/// MangaDex client.
final Provider<MangadexClient> mangadexClientProvider =
    Provider<MangadexClient>((ref) => MangadexClient());

/// Multi-source manga adapters.
final Provider<MangaSource> asuraScansSourceProvider =
    Provider<MangaSource>((ref) => AsuraScansAdapter());

final Provider<MangaSource> mangadexSourceProvider =
    Provider<MangaSource>((ref) => MangadexAdapter(ref.watch(mangadexClientProvider)));

final Provider<MangaSource> webtoonsSourceProvider =
    Provider<MangaSource>((ref) => WebtoonsAdapter());

final Provider<MangaSource> qtoonSourceProvider =
    Provider<MangaSource>((ref) => QtoonAdapter());

/// Available manga sources.
final Provider<List<MangaSource>> mangaSourcesProvider =
    Provider<List<MangaSource>>((ref) => <MangaSource>[
          ref.watch(asuraScansSourceProvider),
          ref.watch(webtoonsSourceProvider),
          ref.watch(qtoonSourceProvider),
          ref.watch(mangadexSourceProvider),
        ]);

/// Currently selected manga source.
final StateProvider<String> selectedMangaSourceProvider =
    StateProvider<String>((ref) => 'asura');

/// Search query state (hub search bar).
final StateProvider<String> mangaSearchTermProvider =
    StateProvider<String>((ref) => '');

/// Get the currently active source adapter.
final Provider<MangaSource> activeMangaSourceProvider =
    Provider<MangaSource>((ref) {
      final String sourceId = ref.watch(selectedMangaSourceProvider);
      final List<MangaSource> sources = ref.watch(mangaSourcesProvider);
      return sources.firstWhere(
        (s) => s.sourceId == sourceId,
        orElse: () => sources.first,
      );
    });

/// Manga catalog browse.
final mangaCatalogProvider = FutureProvider<List<MangaEntry>>((ref) async {
  final MangaSource source = ref.watch(activeMangaSourceProvider);
  return await source.popular(
        safeSearch: ref.watch(mangaSafeSearchProvider),
        limit: 24,
      );
});

/// Hub rows.
final mangaRowProvider =
    FutureProvider.family<List<MangaEntry>, String>((ref, kind) async {
      final String sourceId = ref.watch(selectedMangaSourceProvider);
      if (sourceId == 'mangadex') {
        final Map<String, String>? tags = ref.watch(mangaTagUuidsProvider).value;
        return ref.watch(mangadexClientProvider).popular(
              safeSearch: ref.watch(mangaSafeSearchProvider),
              tagUuid: switch (kind) {
                'webtoon' => tags?['long strip'],
                'novel' => tags?['novel'],
                _ => null,
              },
            );
      }
      return ref.watch(mangaCatalogProvider).value ?? const <MangaEntry>[];
    });

/// Search results.
final mangaSearchProvider =
    FutureProvider.family<List<MangaEntry>, String>((ref, query) {
      final MangaSource source = ref.watch(activeMangaSourceProvider);
      return source.search(
            query,
            safeSearch: ref.watch(mangaSafeSearchProvider),
          );
    });

/// Continue Reading rail.
final FutureProvider<List<Map<String, dynamic>>> continueReadingProvider =
    FutureProvider<List<Map<String, dynamic>>>(
  (ref) => ref.watch(readingProgressRepositoryProvider).recent(),
);

/// Safe search toggle.
final StateProvider<bool> mangaSafeSearchProvider =
    StateProvider<bool>((ref) => true);

/// MangaDex tag UUIDs for the three hub shelves.
final FutureProvider<Map<String, String>?> mangaTagUuidsProvider =
    FutureProvider<Map<String, String>?>((ref) async {
  try {
    return await ref.watch(mangadexClientProvider).tagUuids();
  } catch (_) {
    return null;
  }
});

/// Reading-progress I/O.
final Provider<ReadingProgressRepository> readingProgressRepositoryProvider =
    Provider<ReadingProgressRepository>((ref) {
      final SupabaseClient client = ref.watch(supabaseClientProvider);
      return ReadingProgressRepository(client);
    });
