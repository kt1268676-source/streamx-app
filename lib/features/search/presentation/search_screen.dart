import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/streamx_colors.dart';
import '../../../app/theme/streamx_typography.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/providers/backend_providers.dart';
import '../../../core/widgets/state_views.dart';
import '../../../core/widgets/streamx_chips.dart';
import '../../../models/category.dart';
import '../../../models/content_item.dart';
import '../../../services/content/content_source.dart';
import '../../../shared_widgets/content_row.dart';
import '../../../shared_widgets/media_card.dart';
import '../../home/application/external_home_providers.dart';
import '../application/external_search_providers.dart';
import '../application/search_providers.dart';

/// Explore tab (Stitch "streamx_browse_filters"): search pill, category
/// filter chips, "Browse by Dimension" shortcut cards (Anime / Donghua /
/// Blockbuster Cinema / K-Drama) and the results grid.
class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key});

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    ref.read(submittedSearchTermProvider.notifier).submit(
          _controller.text,
        );
  }

  void _clearTerm() {
    _controller.clear();
    ref.read(submittedSearchTermProvider.notifier).clear();
  }

  @override
  Widget build(BuildContext context) {
    final bool backendReady = ref.watch(backendReadyProvider);
    final AsyncValue<List<Category>> categories =
        ref.watch(categoriesProvider);
    final String query = ref.watch(submittedSearchTermProvider);
    final String? selectedCategory = ref.watch(selectedCategoryProvider);

    final ({String query, String? slug}) params = (
      query: query,
      slug: selectedCategory,
    );
    final AsyncValue<List<ContentItem>> results =
        ref.watch(searchResultsProvider(params));
    final AsyncValue<List<ContentItem>> externalResults =
        ref.watch(externalSearchProvider(query));
    final List<ContentItem> externalItems =
        externalResults.value ?? const <ContentItem>[];

    final bool searching = query.isNotEmpty;
    final List<ContentItem> items = searching
        ? mergeCatalogResults(
            results.value ?? const <ContentItem>[],
            externalItems,
          )
        : results.value ?? const <ContentItem>[];

    Widget resultsGrid(List<ContentItem> gridItems) => GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(
        StreamXSpacing.screenMargin,
        StreamXSpacing.xs,
        StreamXSpacing.screenMargin,
        StreamXSpacing.lg,
      ),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 160,
        childAspectRatio: 0.68,
        mainAxisSpacing: 14,
        crossAxisSpacing: 12,
      ),
      itemCount: gridItems.length,
      itemBuilder: (_, int index) =>
          MediaCard(content: gridItems[index], flexible: true),
    );

    return Scaffold(
      backgroundColor: StreamXColors.canvas,
      appBar: AppBar(
        title: Text(
          'Explore',
          style: StreamXTypography.headlineSmall.copyWith(
            color: StreamXColors.onSurface,
          ),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            // Pill search field.
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: StreamXSpacing.screenMargin,
              ),
              child: TextField(
                controller: _controller,
                textInputAction: TextInputAction.search,
                onSubmitted: (_) => _submit(),
                style: StreamXTypography.bodyMedium.copyWith(
                  color: StreamXColors.onSurface,
                ),
                decoration: InputDecoration(
                  hintText: 'Search titles, characters, genres…',
                  prefixIcon: const Icon(
                    Icons.search_rounded,
                    size: 20,
                  ),
                  suffixIcon: query.isEmpty
                      ? null
                      : IconButton(
                          icon: const Icon(
                            Icons.close_rounded,
                            size: 18,
                          ),
                          onPressed: _clearTerm,
                        ),
                ),
              ),
            ),
            const SizedBox(height: StreamXSpacing.sm),

            // Category filter chips.
            SizedBox(
              height: 48,
              child: categories.value == null && categories.isLoading
                  ? const Center(
                      child: SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    )
                  : Builder(
                      builder: (_) {
                        final List<Category> list =
                            categories.value ?? const [];
                        if (list.isEmpty) {
                          return const SizedBox.shrink();
                        }
                        return ListView.separated(
                          scrollDirection: Axis.horizontal,
                          padding: const EdgeInsets.symmetric(
                            horizontal: StreamXSpacing.screenMargin,
                          ),
                          itemCount: list.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(width: StreamXSpacing.sm),
                          itemBuilder: (_, int index) {
                            final Category category = list[index];
                            final bool selected =
                                selectedCategory == category.slug;
                            return StreamXFilterChip(
                              label: category.name,
                              selected: selected,
                              onSelected: (_) {
                                ref
                                    .read(selectedCategoryProvider.notifier)
                                    .toggle(category.slug);
                              },
                            );
                          },
                        );
                      },
                    ),
            ),
            const SizedBox(height: StreamXSpacing.sm),

            // Browse by Dimension — Stitch shortcut cards.
            Expanded(child: Builder(builder: (_) {
              final List<Widget> children = <Widget>[
                const _DimensionCards(),
                const SizedBox(height: StreamXSpacing.md),
              ];
              if (!backendReady) {
                // External catalog keeps Explore usable without Supabase.
                if (query.isNotEmpty) {
                  if (externalResults.isLoading && externalItems.isEmpty) {
                    children.add(const SizedBox(
                      height: 220,
                      child: LoadingView(),
                    ));
                  } else if (externalResults.hasError) {
                    children.add(SizedBox(
                      height: 220,
                      child: ErrorView(
                        title: 'Search failed',
                        subtitle: describeError(externalResults.error),
                        onRetry: () =>
                            ref.invalidate(externalSearchProvider(query)),
                      ),
                    ));
                  } else if (externalItems.isEmpty) {
                    children.add(SizedBox(
                      height: 220,
                      child: EmptyView(
                        icon: Icons.search_off_rounded,
                        title: 'No results for "$query"',
                        subtitle: 'Try another title or clear the filter.',
                      ),
                    ));
                  } else {
                    children.add(resultsGrid(externalItems));
                  }
                } else {
                  final AsyncValue<List<ContentItem>> trendingExternal =
                      ref.watch(externalShelfProvider(ContentShelf.trending));
                  children.add(ContentRow(
                    title: 'Trending on 4Movie',
                    subtitle: 'TRENDING NOW · 4MOVIE',
                    items: trendingExternal.value ?? const <ContentItem>[],
                    isLoading: trendingExternal.isLoading,
                    error: trendingExternal.error,
                    onRetry: () =>
                        ref.invalidate(externalShelfProvider(ContentShelf.trending)),
                  ));
                }
              } else if (searching &&
                  (results.isLoading || externalResults.isLoading)) {
                children.add(const SizedBox(
                  height: 220,
                  child: LoadingView(),
                ));
              } else if (results.hasError) {
                children.add(SizedBox(
                  height: 220,
                  child: ErrorView(
                    title: 'Search failed',
                    subtitle: describeError(results.error),
                    onRetry: () =>
                        ref.invalidate(searchResultsProvider(params)),
                  ),
                ));
              } else {
                if (items.isEmpty) {
                  children.add(SizedBox(
                    height: 220,
                    child: EmptyView(
                      icon: Icons.search_off_rounded,
                      title: query.isEmpty
                          ? 'Nothing in this category yet'
                          : 'No results for "$query"',
                      subtitle: 'Try another title or clear the filter.',
                    ),
                  ));
                } else {
                  children.add(resultsGrid(items));
                }
              }
              // Everything below the pinned search + chips scrolls as one
              // feed, so small viewports never overflow the Column.
              return RefreshIndicator(
                color: StreamXColors.primaryBright,
                onRefresh: () async {
                  ref.invalidate(categoriesProvider);
                  if (query.isNotEmpty) {
                    ref.invalidate(searchResultsProvider(params));
                    ref.invalidate(externalSearchProvider(query));
                  } else {
                    ref.invalidate(externalShelfProvider(ContentShelf.trending));
                  }
                  await Future<void>.delayed(const Duration(milliseconds: 250));
                },
                child: SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: children,
                  ),
                ),
              );
            })),
          ],
        ),
      ),
    );
  }
}

/// "Browse by Dimension" — four gradient shortcut cards from the Stitch
/// explore design: Anime Dimension, Donghua Universe, Blockbuster Cinema
/// and K-Drama Heartbeats. Each applies its category filter instantly.
class _DimensionCards extends ConsumerWidget {
  const _DimensionCards();

  static const List<(String, String, String, IconData, Color)> _cards = [
    (
      'Anime Dimension',
      'Simulcast & Dubbed',
      'anime',
      Icons.flash_on_rounded,
      Color(0xFF8B5CF6),
    ),
    (
      'Donghua Universe',
      'Cultivation & 3D Epics',
      'donghua',
      Icons.auto_awesome_rounded,
      Color(0xFFEF4444),
    ),
    (
      'Blockbuster Cinema',
      'Global & Indian Hits',
      'hollywood',
      Icons.movie_rounded,
      Color(0xFF06B6D4),
    ),
    (
      'K-Drama Heartbeats',
      'Simulcast Episodes',
      'k-drama',
      Icons.favorite_rounded,
      Color(0xFFEC4899),
    ),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: StreamXSpacing.screenMargin,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Browse by Dimension',
                  style: StreamXTypography.titleMedium.copyWith(
                    color: StreamXColors.onSurface,
                  ),
                ),
              ),
              GestureDetector(
                onTap: () {
                  ref.read(selectedCategoryProvider.notifier).clear();
                  ref.read(submittedSearchTermProvider.notifier).clear();
                },
                child: Text(
                  'Explore All',
                  style: StreamXTypography.labelMedium.copyWith(
                    color: StreamXColors.primaryBright,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: StreamXSpacing.sm),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: StreamXSpacing.sm,
              crossAxisSpacing: StreamXSpacing.sm,
              childAspectRatio: 1.55,
            ),
            itemCount: _cards.length,
            itemBuilder: (_, int index) {
              final (String name, String tagline, String slug, IconData icon,
                      Color tint) = _cards[index];
              return _DimensionCard(
                name: name,
                tagline: tagline,
                icon: icon,
                tint: tint,
                onTap: () {
                  ref.read(selectedCategoryProvider.notifier)
                    ..clear()
                    ..toggle(slug);
                },
              );
            },
          ),
        ],
      ),
    );
  }
}

class _DimensionCard extends StatelessWidget {
  const _DimensionCard({
    required this.name,
    required this.tagline,
    required this.icon,
    required this.tint,
    required this.onTap,
  });

  final String name;
  final String tagline;
  final IconData icon;
  final Color tint;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: const BorderRadius.all(
        Radius.circular(StreamXRadius.md),
      ),
      onTap: onTap,
      child: Ink(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [tint.withValues(alpha: 0.35), tint.withValues(alpha: 0.08)],
          ),
          borderRadius: const BorderRadius.all(
            Radius.circular(StreamXRadius.md),
          ),
          border: Border.fromBorderSide(
            BorderSide(color: tint.withValues(alpha: 0.45)),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(StreamXSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Icon(icon, color: tint, size: 22),
                ],
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: StreamXTypography.titleSmall.copyWith(
                      color: StreamXColors.onSurface,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    tagline,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: StreamXTypography.labelSmall.copyWith(
                      color: StreamXColors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
