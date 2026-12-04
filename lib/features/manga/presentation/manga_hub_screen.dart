import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/streamx_colors.dart';
import '../../../app/theme/streamx_typography.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/providers/backend_providers.dart';
import '../../../core/widgets/state_views.dart';
import '../application/manga_providers.dart';
import '../application/mangadex_client.dart';
import '../data/manga_source.dart';

/// V4.3 Multi-source Manga / Light Novel / Webtoon hub.
/// Sources: MangaDex, Webtoons.com, Qtoon.org.
/// Safe Search toggle (18+ filter), in-section search, source tabs,
/// and server-persisted "Continue Reading" rail.
class MangaHubScreen extends ConsumerWidget {
  const MangaHubScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bool backendReady = ref.watch(backendReadyProvider);
    final bool safeSearch = ref.watch(mangaSafeSearchProvider);
    final String query = ref.watch(mangaSearchTermProvider);
    final List<MangaSource> sources = ref.watch(mangaSourcesProvider);
    final String selectedSource = ref.watch(selectedMangaSourceProvider);

    return Scaffold(
      backgroundColor: StreamXColors.canvas,
      appBar: AppBar(
        title: Text(
          'Manga & Books',
          style: StreamXTypography.headlineSmall.copyWith(
            color: StreamXColors.onSurface,
          ),
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.symmetric(vertical: StreamXSpacing.sm),
          children: [
            // Source tabs
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: StreamXSpacing.screenMargin,
              ),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: sources.map((MangaSource source) {
                    final bool isSelected = source.sourceId == selectedSource;
                    return Padding(
                      padding: const EdgeInsets.only(right: StreamXSpacing.sm),
                      child: FilterChip(
                        label: Text(source.displayName),
                        selected: isSelected,
                        onSelected: (_) {
                          ref.read(selectedMangaSourceProvider.notifier).state =
                              source.sourceId;
                          // Clear search when switching sources
                          ref.read(mangaSearchTermProvider.notifier).state = '';
                        },
                        selectedColor: StreamXColors.primaryBright,
                        labelStyle: StreamXTypography.labelMedium.copyWith(
                          color: isSelected
                              ? Colors.white
                              : StreamXColors.onSurface,
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
            ),
            const SizedBox(height: StreamXSpacing.md),
            // In-section search + Safe Search toggle.
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: StreamXSpacing.screenMargin,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      textInputAction: TextInputAction.search,
                      onSubmitted: (String value) => ref
                          .read(mangaSearchTermProvider.notifier)
                          .state = value.trim(),
                      style: StreamXTypography.bodyMedium.copyWith(
                        color: StreamXColors.onSurface,
                      ),
                      decoration: InputDecoration(
                        hintText: 'Search mangas, novels, webtoons…',
                        prefixIcon: const Icon(
                          Icons.search_rounded,
                          size: 20,
                        ),
                        suffixIcon: query.isEmpty
                            ? null
                            : IconButton(
                                icon: const Icon(Icons.close_rounded, size: 18),
                                onPressed: () => ref
                                    .read(mangaSearchTermProvider.notifier)
                                    .state = '',
                              ),
                      ),
                    ),
                  ),
                  const SizedBox(width: StreamXSpacing.md),
                  Column(
                    children: [
                      Switch(
                        value: safeSearch,
                        activeThumbColor: StreamXColors.primaryBright,
                        onChanged: (bool value) => ref
                            .read(mangaSafeSearchProvider.notifier)
                            .state = value,
                      ),
                      Text(
                        'Safe (18+)',
                        style: StreamXTypography.labelSmall.copyWith(
                          color: StreamXColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: StreamXSpacing.md),
            if (!backendReady)
              const Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: StreamXSpacing.screenMargin,
                ),
                child: Text(
                  'Sign in to sync your reading progress across devices.',
                  style: StreamXTypography.bodySmall,
                ),
              )
            else ...[
              const _ContinueReadingRail(),
              const SizedBox(height: StreamXSpacing.lg),
            ],
            if (query.isNotEmpty)
              _SearchResultsGrid(query: query, safeSearch: safeSearch)
            else ...[
              // MangaDex: show three shelves (manga, webtoon, novel)
              // Other sources: show unified catalog
              if (selectedSource == 'mangadex') ...[
                const _MangaShelf(
                  kind: 'manga',
                  title: 'Mangas',
                  subtitle: 'Popular right now',
                ),
                const _MangaShelf(
                  kind: 'webtoon',
                  title: 'Webtoons',
                  subtitle: 'Long-strip vertical scroll',
                ),
                const _MangaShelf(
                  kind: 'novel',
                  title: 'Light Novels',
                  subtitle: 'Chaptered text originals',
                ),
              ] else
                const _UnifiedCatalog(),
            ],
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Reading history management (delete one / clear all)
// ---------------------------------------------------------------------------

void showMangaHistorySheet(BuildContext context) {
  showModalBottomSheet<void>(
    context: context,
    backgroundColor: StreamXColors.surface,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius:
          BorderRadius.vertical(top: Radius.circular(StreamXRadius.sheet)),
    ),
    builder: (_) => const _HistoryManagerSheet(),
  );
}

class _HistoryManagerSheet extends ConsumerStatefulWidget {
  const _HistoryManagerSheet();

  @override
  ConsumerState<_HistoryManagerSheet> createState() =>
      _HistoryManagerSheetState();
}

class _HistoryManagerSheetState extends ConsumerState<_HistoryManagerSheet> {
  bool _busy = false;

  Future<void> _delete(String mangaId) async {
    setState(() => _busy = true);
    try {
      await ref.read(readingProgressRepositoryProvider).delete(mangaId);
      ref.invalidate(continueReadingProvider);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not delete that entry.')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _clearAll() async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: const Text('Clear reading history?'),
        content: const Text(
          'This removes every saved position. It cannot be undone.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Clear all'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    setState(() => _busy = true);
    try {
      await ref.read(readingProgressRepositoryProvider).clear();
      ref.invalidate(continueReadingProvider);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not clear history.')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final AsyncValue<List<Map<String, dynamic>>> rail =
        ref.watch(continueReadingProvider);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          StreamXSpacing.lg,
          StreamXSpacing.lg,
          StreamXSpacing.lg,
          StreamXSpacing.md,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text('Reading History', style: StreamXTypography.headlineSmall),
            const SizedBox(height: StreamXSpacing.xs),
            Text(
              'Saved on this account — deleting here removes it on every '
              'device.',
              style: StreamXTypography.bodySmall.copyWith(
                color: StreamXColors.textMuted,
              ),
            ),
            const SizedBox(height: StreamXSpacing.md),
            Flexible(
              child: rail.when(
                loading: () => const Center(
                  child: CircularProgressIndicator(
                    color: StreamXColors.primaryBright,
                  ),
                ),
                error: (_, _) => const Text('Could not load history.'),
                data: (List<Map<String, dynamic>> items) {
                  if (items.isEmpty) {
                    return const Padding(
                      padding: EdgeInsets.symmetric(vertical: StreamXSpacing.lg),
                      child: Text('No reading history yet.'),
                    );
                  }
                  return ListView.builder(
                    shrinkWrap: true,
                    itemCount: items.length,
                    itemBuilder: (_, int index) {
                      final Map<String, dynamic> item = items[index];
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          (item['manga_title'] as String?) ?? 'Untitled',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          'Ch ${item['chapter_label'] ?? ''} · '
                          'p${item['page'] ?? 1}',
                        ),
                        trailing: IconButton(
                          icon: const Icon(Icons.delete_outline_rounded),
                          onPressed: _busy
                              ? null
                              : () => _delete(item['manga_id'] as String),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
            const SizedBox(height: StreamXSpacing.sm),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: _busy ? null : _clearAll,
                child: const Text('Clear all history'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Continue Reading rail
// ---------------------------------------------------------------------------

class _ContinueReadingRail extends ConsumerWidget {
  const _ContinueReadingRail();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rail = ref.watch(continueReadingProvider);
    return rail.when(
      loading: () => const SizedBox.shrink(),
      error: (_, _) => const SizedBox.shrink(),
      data: (List<Map<String, dynamic>> items) {
        if (items.isEmpty) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: StreamXSpacing.screenMargin,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Continue Reading',
                      style: StreamXTypography.titleMedium.copyWith(
                        color: StreamXColors.onSurface,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () => showMangaHistorySheet(context),
                    child: const Text('Manage'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: StreamXSpacing.sm),
            SizedBox(
              height: 200,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(
                  horizontal: StreamXSpacing.screenMargin,
                ),
                itemCount: items.length,
                separatorBuilder: (_, _) =>
                    const SizedBox(width: StreamXSpacing.sm),
                itemBuilder: (_, int index) {
                  final Map<String, dynamic> item = items[index];
                  return _ContinueReadingCard(
                    mangaId: item['manga_id'] as String,
                    title: (item['manga_title'] as String?) ?? 'Untitled',
                    cover: item['manga_cover'] as String?,
                    label:
                        'Ch ${(item['chapter_label'] ?? '')} · p${item['page'] ?? 1}',
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }
}

class _ContinueReadingCard extends StatelessWidget {
  const _ContinueReadingCard({
    required this.mangaId,
    required this.title,
    required this.label,
    this.cover,
  });

  final String mangaId;
  final String title;
  final String label;
  final String? cover;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onLongPress: () {
        showDialog(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Remove from History'),
            content: Text('Remove "$title" from your reading history?'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
              TextButton(
                onPressed: () async {
                  Navigator.pop(context);
                  await ProviderScope.containerOf(context)
                      .read(readingProgressRepositoryProvider)
                      .delete(mangaId);
                  ProviderScope.containerOf(context)
                      .invalidate(continueReadingProvider);
                },
                child: const Text('Remove', style: TextStyle(color: Colors.red)),
              ),
            ],
          ),
        );
      },
      onTap: () => context.push(
        '/manga-reader/${Uri.encodeComponent(mangaId)}',
      ),
      borderRadius: const BorderRadius.all(Radius.circular(StreamXRadius.md)),
      child: SizedBox(
        width: 130,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius:
                  const BorderRadius.all(Radius.circular(StreamXRadius.md)),
              child: SizedBox(
                width: 130,
                height: 160,
                child: cover == null
                    ? Container(
                        color: StreamXColors.surface,
                        alignment: Alignment.center,
                        child: const Icon(Icons.menu_book_rounded),
                      )
                    : CachedNetworkImage(
                        imageUrl: cover!,
                        fit: BoxFit.cover,
                        errorWidget: (_, _, _) => Container(
                          color: StreamXColors.surface,
                        ),
                      ),
              ),
            ),
            const SizedBox(height: StreamXSpacing.xs),
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: StreamXTypography.labelMedium.copyWith(
                color: StreamXColors.onSurface,
              ),
            ),
            Text(
              label,
              style: StreamXTypography.labelSmall.copyWith(
                color: StreamXColors.textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Shelves + search grid
// ---------------------------------------------------------------------------

class _MangaShelf extends ConsumerWidget {
  const _MangaShelf({required this.kind, required this.title, required this.subtitle});

  final String kind;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final row = ref.watch(mangaRowProvider(kind));
    return row.when(
      loading: () => const Padding(
        padding: EdgeInsets.all(StreamXSpacing.screenMargin),
        child: LoadingView(title: 'Loading shelf…'),
      ),
      error: (Object _, StackTrace _) => Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: StreamXSpacing.screenMargin,
        ),
        child: ErrorView(
          title: 'Could not load $title',
          subtitle: 'MangaDex is unreachable (VPN may help) — retry in a moment.',
          onRetry: () => ref.invalidate(mangaRowProvider(kind)),
        ),
      ),
      data: (List<MangaEntry> items) {
        if (items.isEmpty) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: StreamXSpacing.screenMargin,
              ),
              child: StreamXSectionHeaderMini(title: title, subtitle: subtitle),
            ),
            const SizedBox(height: StreamXSpacing.sm),
            SizedBox(
              height: 260,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(
                  horizontal: StreamXSpacing.screenMargin,
                ),
                itemCount: items.length,
                separatorBuilder: (_, _) =>
                    const SizedBox(width: StreamXSpacing.sm),
                // A horizontal list gives children unbounded width; the
                // card needs an explicit width or its `width: double.infinity`
                // poster collapses to zero and the shelf paints blank tiles.
                itemBuilder: (_, int index) => SizedBox(
                  width: 140,
                  child: _MangaCard(entry: items[index]),
                ),
              ),
            ),
            const SizedBox(height: StreamXSpacing.md),
          ],
        );
      },
    );
  }
}

class _SearchResultsGrid extends ConsumerWidget {
  const _SearchResultsGrid({required this.query, required this.safeSearch});

  final String query;
  final bool safeSearch;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final results = ref.watch(mangaSearchProvider(query));
    // Re-run the search when the safe-search toggle flips.
    ref.listen(mangaSafeSearchProvider, (_, _) {
      ref.invalidate(mangaSearchProvider(query));
    });
    return results.when(
      loading: () => const LoadingView(title: 'Searching…'),
      error: (Object _, StackTrace _) => ErrorView(
        title: 'Search failed',
        subtitle: 'Try again in a moment.',
        onRetry: () => ref.invalidate(mangaSearchProvider(query)),
      ),
      data: (List<MangaEntry> items) {
        if (items.isEmpty) {
          return const EmptyView(
            icon: Icons.search_off_rounded,
            title: 'No results',
            subtitle: 'Try a different title.',
          );
        }
        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(
            StreamXSpacing.screenMargin,
            0,
            StreamXSpacing.screenMargin,
            StreamXSpacing.lg,
          ),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            childAspectRatio: 0.60,
            mainAxisSpacing: 14,
            crossAxisSpacing: 12,
          ),
          itemCount: items.length,
          itemBuilder: (_, int index) => _MangaCard(entry: items[index]),
        );
      },
    );
  }
}

class _MangaCard extends StatelessWidget {
  const _MangaCard({required this.entry});

  final MangaEntry entry;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => context.push(
        '/manga-reader/${Uri.encodeComponent(entry.id)}',
      ),
      borderRadius: const BorderRadius.all(Radius.circular(StreamXRadius.md)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius:
                  const BorderRadius.all(Radius.circular(StreamXRadius.md)),
              child: SizedBox(
                width: double.infinity,
                child: entry.coverUrl == null
                    ? Container(
                        color: StreamXColors.surface,
                        alignment: Alignment.center,
                        child: Text(
                          entry.title.isEmpty ? '?' : entry.title[0],
                          style: StreamXTypography.headlineLarge.copyWith(
                            color: StreamXColors.surfaceContainerHigh,
                          ),
                        ),
                      )
                    : CachedNetworkImage(
                        imageUrl: entry.coverUrl!,
                        fit: BoxFit.cover,
                        httpHeaders: const <String, String>{
                          'Referer': 'https://www.webtoons.com/',
                        },
                        errorWidget: (_, _, _) => Container(
                          color: StreamXColors.surface,
                          alignment: Alignment.center,
                          child: Text(
                            entry.title.isEmpty ? '?' : entry.title[0],
                            style: StreamXTypography.headlineLarge.copyWith(
                              color: StreamXColors.surfaceContainerHigh,
                            ),
                          ),
                        ),
                      ),
              ),
            ),
          ),
          const SizedBox(height: StreamXSpacing.xs),
          Text(
            entry.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: StreamXTypography.labelMedium.copyWith(
              color: StreamXColors.onSurface,
            ),
          ),
        ],
      ),
    );
  }
}

/// Unified catalog for non-MangaDex sources (Webtoons, Qtoon).
class _UnifiedCatalog extends ConsumerWidget {
  const _UnifiedCatalog();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final catalog = ref.watch(mangaCatalogProvider);
    return catalog.when(
      loading: () => const Padding(
        padding: EdgeInsets.symmetric(horizontal: StreamXSpacing.screenMargin),
        child: LoadingView(title: 'Loading catalog…'),
      ),
      error: (_, _) => Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: StreamXSpacing.screenMargin,
        ),
        child: ErrorView(
          title: 'Could not load catalog',
          subtitle: 'Source may be unavailable. Try again.',
          onRetry: () => ref.invalidate(mangaCatalogProvider),
        ),
      ),
      data: (items) {
        if (items.isEmpty) {
          return const Padding(
            padding: EdgeInsets.all(StreamXSpacing.lg),
            child: EmptyView(
              icon: Icons.menu_book_outlined,
              title: 'No titles found',
              subtitle: 'This source returned no results right now.',
            ),
          );
        }
        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(
            StreamXSpacing.screenMargin,
            0,
            StreamXSpacing.screenMargin,
            StreamXSpacing.lg,
          ),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            childAspectRatio: 0.60,
            mainAxisSpacing: 14,
            crossAxisSpacing: 12,
          ),
          itemCount: items.length,
          itemBuilder: (_, int index) => _MangaCard(entry: items[index]),
        );
      },
    );
  }
}

/// Lightweight section header (avoids importing the full widgets barrel).
class StreamXSectionHeaderMini extends StatelessWidget {
  const StreamXSectionHeaderMini({
    super.key,
    required this.title,
    required this.subtitle,
  });

  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: StreamXTypography.headlineSmall.copyWith(
            color: StreamXColors.onSurface,
          ),
        ),
        Text(
          subtitle,
          style: StreamXTypography.bodySmall.copyWith(
            color: StreamXColors.textMuted,
          ),
        ),
      ],
    );
  }
}
