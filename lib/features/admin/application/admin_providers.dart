import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/backend_providers.dart';
import '../../../models/category.dart';
import '../../../models/content_item.dart';
import '../../../models/episode.dart';
import '../../../models/season.dart';
import '../../../models/video_source.dart';
import '../domain/admin_stats.dart';
import 'admin_repository.dart';

/// Admin data access. Still the SAME anon-key client as the rest of the
/// app — Row Level Security (002 + 008) is the authority; this provider
/// only wires the panel-facing repository.
final Provider<AdminRepository> adminRepositoryProvider =
    Provider<AdminRepository>((ref) {
  return AdminRepository(ref.watch(supabaseClientProvider));
});

/// Server-answered gate signal for the panel UI. `false` while no
/// backend is linked (nothing today can be administrated anyway).
final FutureProvider<bool> adminAccessProvider = FutureProvider<bool>(
  (ref) async {
    if (!ref.watch(backendReadyProvider)) return false;
    return ref.watch(adminRepositoryProvider).isCurrentUserAdmin();
  },
);

/// Dashboard counters (`admin_content_stats` — server refuses non-admins).
final FutureProvider<AdminStats> adminStatsProvider = FutureProvider<AdminStats>(
  (ref) => ref.watch(adminRepositoryProvider).fetchStats(),
);

/// Everything, drafts included — admin RLS branch from 008.
final FutureProvider<List<ContentItem>> adminCatalogProvider =
    FutureProvider<List<ContentItem>>(
  (ref) => ref.watch(adminRepositoryProvider).listAllTitles(),
);

/// Genre list for category pickers on the dashboard/title manager.
final FutureProvider<List<Category>> adminCategoriesProvider =
    FutureProvider<List<Category>>(
  (ref) => ref.watch(adminRepositoryProvider).listCategories(),
);

/// Static fields of one title for the editors (drafts included).
// ignore: prefer_final_locals on region comments is irrelevant; keep naming
final adminTitleProvider =
    FutureProvider.family<ContentItem, String>(
  (ref, String contentId) => ref
      .watch(adminRepositoryProvider)
      .getTitle(contentId)
      .then((ContentItem? item) {
    if (item == null) {
      throw StateError('Title not found: $contentId');
    }
    return item;
  }),
);

/// Seasons of a title in the admin manager.
final adminSeasonsProvider =
    FutureProvider.family<List<Season>, String>(
  (ref, String contentId) =>
      ref.watch(adminRepositoryProvider).listAllSeasons(contentId),
);

/// Episodes of a title in the admin manager (drafts included).
final adminEpisodesProvider =
    FutureProvider.family<List<Episode>, String>(
  (ref, String contentId) =>
      ref.watch(adminRepositoryProvider).listAllEpisodes(contentId),
);

/// Provider-neutral sources of a title (including inactive) for the
/// admin manager. End-user playback keeps using the Phase 12 RPC.
final adminSourcesProvider =
    FutureProvider.family<List<VideoSource>, String>(
  (ref, String contentId) =>
      ref.watch(adminRepositoryProvider).listAllSources(contentId),
);

/// Currently attached genre ids of one title (manager picker state).
final adminContentCategoryIdsProvider =
    FutureProvider.family<List<String>, String>(
  (ref, String contentId) =>
      ref.watch(adminRepositoryProvider).attachedCategoryIds(contentId),
);

/// Shared refresh after any admin mutation: catalog, stats and tag
/// families all re-read once.
void refreshAdminData(Ref ref) {
  ref.invalidate(adminStatsProvider);
  ref.invalidate(adminCatalogProvider);
}
