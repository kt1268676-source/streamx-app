import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/backend_providers.dart';
import '../../../models/content_item.dart';
import '../../../models/watch_history_item.dart';
import '../../community/domain/community_models.dart';

/// Home feed data sources. `null` type = whole catalog.
final homeRowProvider = FutureProvider.family<List<ContentItem>, ContentType?>(
  (ref, type) => ref.watch(contentRepositoryProvider).listContent(
        type: type,
        limit: 12,
      ),
);

final webSeriesRowProvider = FutureProvider<List<ContentItem>>(
  (ref) => ref.watch(contentRepositoryProvider).listContent(
        type: ContentType.webSeries,
        limit: 12,
      ),
);

/// V4.3 "Because you watched…" — server-side recommendation RPC that
/// seeds off the signed-in user's recent watch history (shared
/// categories) and falls back to top-rated for new users.
final recommendedForMeProvider = FutureProvider<List<ContentItem>>(
  (ref) async {
    final Object? rows =
        await ref.watch(supabaseClientProvider).rpc('recommended_for_me');
    return (rows as List<dynamic>)
        .map<ContentItem>(
          (row) => ContentItem.fromMap(Map<String, dynamic>.from(row as Map<dynamic, dynamic>)),
        )
        .toList(growable: false);
  },
);

/// Stitch regional shelves (streamx_home_multi_category_regional):
/// every rail is a category slug in the catalog. Empty category rows are
/// handled by the row shell (hidden) so the feed stays clean.
final regionalRowProvider =
    FutureProvider.family<List<ContentItem>, String>(
  (ref, slug) => ref.watch(contentRepositoryProvider).listContent(
        categorySlug: slug,
        limit: 12,
      ),
);

/// Trending Today — top-rated across the whole catalog.
final trendingTodayProvider = FutureProvider<List<ContentItem>>(
  (ref) => ref.watch(contentRepositoryProvider).listContent(
        orderBy: 'rating',
        limit: 12,
      ),
);

/// Top 10 In India — top-rated movies (numbered rail per the Stitch feed).
final top10InIndiaProvider = FutureProvider<List<ContentItem>>(
  (ref) => ref.watch(contentRepositoryProvider).listContent(
        type: ContentType.movie,
        orderBy: 'rating',
        limit: 10,
      ),
);

/// New Releases — newest catalog entries first.
final newReleasesProvider = FutureProvider<List<ContentItem>>(
  (ref) => ref.watch(contentRepositoryProvider).listContent(
        orderBy: 'created_at',
        limit: 12,
      ),
);

/// Premium Picks — VIP-only titles (VIP-ONLY ACCESS rail).
final premiumPicksProvider = FutureProvider<List<ContentItem>>(
  (ref) => ref.watch(contentRepositoryProvider).listContent(
        isVip: true,
        limit: 12,
      ),
);

/// Featured banner — top-rated title for the hero card.
final featuredContentProvider =
    FutureProvider.family<ContentItem?, ContentType?>(
  (ref, type) async {
    final List<ContentItem> topRated = await ref
        .watch(contentRepositoryProvider)
        .listContent(
          type: type,
          orderBy: 'rating',
          limit: 1,
        );
    return topRated.isEmpty ? null : topRated.first;
  },
);

/// Continue-watching rail (Phase 8): the signed-in user's in-progress
/// checkpoints, newest first. RLS scopes rows server-side; the UI only
/// renders this when the backend is ready.
final continueWatchingProvider = FutureProvider<List<WatchHistoryItem>>(
  (ref) => ref
      .watch(watchHistoryRepositoryProvider)
      .getContinueWatching(limit: 12),
);

/// Reality TV / Live Channels shelf — filtered by "Reality TV" group.
final realityTvChannelsProvider = FutureProvider<List<LiveChannel>>(
  (ref) async {
    final channels = await ref
        .watch(communityRepositoryProvider)
        .listLiveChannels();
    return channels
        .where((ch) => ch.channelGroup == 'Reality TV')
        .toList(growable: false);
  },
);
