import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/streamx_router.dart';
import '../../../app/theme/streamx_colors.dart';
import '../../../app/theme/streamx_typography.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/providers/ads_providers.dart';
import '../../../core/providers/backend_providers.dart';
import '../../ads/infrastructure/ad_link_service.dart';
import '../../../core/widgets/streamx_card.dart';
import '../../../core/widgets/streamx_chips.dart';
import '../../../core/widgets/streamx_logo.dart';
import '../../../core/widgets/streamx_skeleton.dart';
import '../../../models/content_item.dart';
import '../../../services/content/content_source.dart';
import '../../../shared_widgets/content_row.dart';
import '../../../shared_widgets/imdb_rating_pill.dart';
import '../../../shared_widgets/watch_history_section.dart';

import '../application/external_home_providers.dart';
import '../application/home_providers.dart';

/// Stitch "streamx_home_multi_category_regional" feed: brand header +
/// search/notifications, category chips, rich hero banner with Play / My
/// List, gold VIP banner, Continue Watching, Trending Today, Top 10 In
/// India (numbered rail) and the regional shelves (Hollywood / Bollywood /
/// South Indian / K-Drama / Donghua / Web Series / New Releases / Premium
/// Picks). Data comes from the Phase 4 ContentRepository; when the
/// Supabase project is not linked yet this degrades to the setup banner.
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

/// Feed category chip — filters which shelves render.
enum _HomeCategory { all, anime, donghua, movies, series }

class _HomeScreenState extends ConsumerState<HomeScreen>
    with WidgetsBindingObserver {
  _HomeCategory _category = _HomeCategory.all;
  final AppResumeAdGate _resumeAdGate = AppResumeAdGate();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Returning to the app counts as a fresh visit: re-query every rail so a
  /// newly published episode/movie shows up without a restart.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    _refreshAllRails();
    _resumeAdGate.onResume(ref.read(adLinkServiceProvider));
  }

  void _refreshAllRails() {
    if (ref.read(backendReadyProvider)) {
      ref.invalidate(featuredContentProvider(null));
      ref.invalidate(continueWatchingProvider);
      ref.invalidate(trendingTodayProvider);
      ref.invalidate(top10InIndiaProvider);
      ref.invalidate(webSeriesRowProvider);
      ref.invalidate(newReleasesProvider);
      ref.invalidate(premiumPicksProvider);
      ref.invalidate(realityTvChannelsProvider);
    }
    for (final ContentShelf shelf in ContentShelf.values) {
      ref.invalidate(externalShelfProvider(shelf));
    }
  }

  @override
  Widget build(BuildContext context) {
    final WidgetRef ref = this.ref;
    final bool backendReady = ref.watch(backendReadyProvider);

    return Scaffold(
      backgroundColor: StreamXColors.canvas,
      body: SafeArea(
        child: RefreshIndicator(
          color: StreamXColors.primaryBright,
          onRefresh: () async {
            _refreshAllRails();
            await Future<void>.delayed(const Duration(milliseconds: 300));
          },
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.symmetric(vertical: StreamXSpacing.sm),
            children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(
                StreamXSpacing.screenMargin,
                StreamXSpacing.sm,
                StreamXSpacing.screenMargin,
                StreamXSpacing.sm,
              ),
              child: Row(
                children: [
                  StreamXLogo(size: StreamXLogoSize.medium),
                  Spacer(),
                  _HomeHeaderActions(),
                ],
              ),
            ),
            const SizedBox(height: StreamXSpacing.sm),
            // Category chips: All / Anime / Donghua / Movies / Series.
            SizedBox(
              height: 42,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(
                  horizontal: StreamXSpacing.screenMargin,
                ),
                children: [
                  for (final (_HomeCategory, String) chip in const [
                    (_HomeCategory.all, 'All'),
                    (_HomeCategory.anime, 'Anime'),
                    (_HomeCategory.donghua, 'Donghua'),
                    (_HomeCategory.movies, 'Movies'),
                    (_HomeCategory.series, 'Series'),
                  ])
                    Padding(
                      padding: const EdgeInsets.only(right: StreamXSpacing.sm),
                      child: StreamXFilterChip(
                        label: chip.$2,
                        selected: _category == chip.$1,
                        onSelected: (_) =>
                            setState(() => _category = chip.$1),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: StreamXSpacing.sm),
            if (!backendReady) ...[
              const _BackendBanner(),
              const SizedBox(height: StreamXSpacing.lg),
              // External catalog browsing stays available without a
              // Supabase project: the content-source layer is independent.
              ..._externalOnlyRails(),
              const SizedBox(height: StreamXSpacing.lg),
            ],
            if (backendReady) ...[
              // Hero banner (Play / My List) — every category shows it.
              const _HeroBannerSection(),
              const SizedBox(height: StreamXSpacing.md),
              // Gold VIP banner → Premium pass.
              const _VipBanner(),
              const SizedBox(height: StreamXSpacing.lg),
              const ContinueWatchingRow(title: 'Continue Watching'),
              const SizedBox(height: StreamXSpacing.lg),
              ...switch (_category) {
                _HomeCategory.all => const [
                    _TrendingTodayRow(),
                    _Top10InIndiaRow(),
                    _ExternalRow(
                      shelf: ContentShelf.trending,
                      title: 'Trending Now',
                      subtitle: 'TRENDING NOW',
                    ),
                    _ExternalRow(
                      shelf: ContentShelf.hollywood,
                      title: 'Hollywood Hits',
                      subtitle: 'HOLLYWOOD',
                    ),
                    _ExternalRow(
                      shelf: ContentShelf.bollywood,
                      title: 'Bollywood Blockbusters',
                      subtitle: 'BOLLYWOOD',
                    ),
                    _ExternalRow(
                      shelf: ContentShelf.tollywood,
                      title: 'South Indian Cinema',
                      subtitle: 'SOUTH INDIAN',
                    ),
                    _ExternalRow(
                      shelf: ContentShelf.kdrama,
                      title: 'Popular K-Dramas',
                      subtitle: 'KOREAN WAVE',
                    ),
                    _ExternalRow(
                      shelf: ContentShelf.cdrama,
                      title: 'C-Dramas',
                      subtitle: 'CHINESE DRAMAS',
                    ),
                    _ExternalRow(
                      shelf: ContentShelf.realityTv,
                      title: 'Reality TV',
                      subtitle: 'LIVE SHOWS',
                    ),
                    _ExternalRow(
                      shelf: ContentShelf.anime,
                      title: 'Anime Spotlight',
                      subtitle: 'ANIME',
                    ),
                    _ExternalRow(
                      shelf: ContentShelf.donghua,
                      title: 'Trending Donghua',
                      subtitle: 'CHINESE ANIMATION',
                    ),
                    _WebSeriesRow(),
                    _NewReleasesRow(),
                    _PremiumPicksRow(),
                  ],
                _HomeCategory.anime => const [
                    _TrendingTodayRow(),
                    _ExternalRow(
                      shelf: ContentShelf.anime,
                      title: 'Anime Spotlight',
                      subtitle: 'ANIME',
                    ),
                    _ExternalRow(
                      shelf: ContentShelf.donghua,
                      title: 'Trending Donghua',
                      subtitle: 'CHINESE ANIMATION',
                    ),
                  ],
                _HomeCategory.donghua => const [
                    _ExternalRow(
                      shelf: ContentShelf.donghua,
                      title: 'Trending Donghua',
                      subtitle: 'CHINESE ANIMATION',
                    ),
                  ],
                _HomeCategory.movies => const [
                    _Top10InIndiaRow(),
                    _ExternalRow(
                      shelf: ContentShelf.hollywood,
                      title: 'Hollywood Hits',
                      subtitle: 'HOLLYWOOD',
                    ),
                    _ExternalRow(
                      shelf: ContentShelf.bollywood,
                      title: 'Bollywood Blockbusters',
                      subtitle: 'BOLLYWOOD',
                    ),
                    _ExternalRow(
                      shelf: ContentShelf.tollywood,
                      title: 'South Indian Cinema',
                      subtitle: 'SOUTH INDIAN',
                    ),
                    _PremiumPicksRow(),
                  ],
                _HomeCategory.series => const [
                    _WebSeriesRow(),
                    _ExternalRow(
                      shelf: ContentShelf.kdrama,
                      title: 'Popular K-Dramas',
                      subtitle: 'KOREAN WAVE',
                    ),
                    _ExternalRow(
                      shelf: ContentShelf.cdrama,
                      title: 'C-Dramas',
                      subtitle: 'CHINESE DRAMAS',
                    ),
                    _ExternalRow(
                      shelf: ContentShelf.series,
                      title: 'Web Series on 4Movie',
                      subtitle: 'WEB SERIES',
                    ),
                    _NewReleasesRow(),
                  ],
              },
              const SizedBox(height: StreamXSpacing.lg),
            ],
          ],
        ),
        ),
      ),
    );
  }

  /// External rails shown when Supabase is not configured, filtered by
  /// the selected chip. Keeps the external catalog browsable on its own.
  List<Widget> _externalOnlyRails() {
    return switch (_category) {
      _HomeCategory.all => const [
          _ExternalRow(
            shelf: ContentShelf.trending,
            title: 'Trending on 4Movie',
            subtitle: 'TRENDING NOW',
          ),
          _ExternalRow(
            shelf: ContentShelf.hollywood,
            title: 'Hollywood Hits',
            subtitle: 'HOLLYWOOD',
          ),
          _ExternalRow(
            shelf: ContentShelf.bollywood,
            title: 'Bollywood Blockbusters',
            subtitle: 'BOLLYWOOD',
          ),
          _ExternalRow(
            shelf: ContentShelf.tollywood,
            title: 'South Indian Cinema',
            subtitle: 'SOUTH INDIAN',
          ),
          _ExternalRow(
            shelf: ContentShelf.anime,
            title: 'Anime Spotlight',
            subtitle: 'ANIME',
          ),
        ],
      _HomeCategory.anime => const [
          _ExternalRow(
            shelf: ContentShelf.anime,
            title: 'Anime Spotlight',
            subtitle: 'ANIME',
          ),
        ],
      _HomeCategory.donghua => const [
          _ExternalRow(
            shelf: ContentShelf.donghua,
            title: 'Trending Donghua',
            subtitle: 'CHINESE ANIMATION',
          ),
        ],
      _HomeCategory.movies => const [
          _ExternalRow(
            shelf: ContentShelf.hollywood,
            title: 'Hollywood Hits',
            subtitle: 'HOLLYWOOD',
          ),
          _ExternalRow(
            shelf: ContentShelf.bollywood,
            title: 'Bollywood Blockbusters',
            subtitle: 'BOLLYWOOD',
          ),
          _ExternalRow(
            shelf: ContentShelf.tollywood,
            title: 'South Indian Cinema',
            subtitle: 'SOUTH INDIAN',
          ),
        ],
      _HomeCategory.series => const [
          _ExternalRow(
            shelf: ContentShelf.series,
            title: 'Web Series on 4Movie',
            subtitle: 'WEB SERIES',
          ),
        ],
    };
  }
}

/// Search + notifications (Stitch header actions). Notifications has the
/// violet dot indicator like the design.
class _HomeHeaderActions extends ConsumerWidget {
  const _HomeHeaderActions();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Row(
      children: [
        IconButton(
          tooltip: 'Search',
          icon: const Icon(
            Icons.search_rounded,
            color: StreamXColors.onSurface,
          ),
          onPressed: () => context.go(StreamXRouter.search),
        ),
        Stack(
          clipBehavior: Clip.none,
          children: [
            IconButton(
              tooltip: 'Notifications',
              icon: const Icon(
                Icons.notifications_outlined,
                color: StreamXColors.onSurface,
              ),
              onPressed: () => context.push(StreamXRouter.notifications),
            ),
            const Positioned(
              top: 9,
              right: 9,
              child: CircleAvatar(
                radius: 4,
                backgroundColor: StreamXColors.violet,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Hero banner: full-bleed artwork, badges row, title, meta line and the
/// Play (gradient) + My List (glass) actions from the Stitch feed.
class _HeroBannerSection extends ConsumerWidget {
  const _HeroBannerSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<ContentItem?> featured =
        ref.watch(featuredContentProvider(null));

    if (featured.isLoading && featured.value == null) {
      return const Padding(
        padding: EdgeInsets.symmetric(horizontal: StreamXSpacing.screenMargin),
        child: BannerSkeleton(height: 420),
      );
    }
    final ContentItem? content = featured.value;
    if (content == null) return const SizedBox.shrink();

    final String? artwork = content.bannerUrl ?? content.posterUrl;
    final String meta = <String>[
      if (content.releaseYear != null) '${content.releaseYear}',
      ...content.categories.take(3).map((c) => c.name),
    ].join(' · ');

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: StreamXSpacing.screenMargin),
      child: ClipRRect(
        borderRadius: const BorderRadius.all(Radius.circular(StreamXRadius.card)),
        child: SizedBox(
          height: 420,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (artwork != null)
                CachedNetworkImage(
                  imageUrl: artwork,
                  fit: BoxFit.cover,
                  errorWidget: (_, _, _) => const _HeroFallback(),
                  placeholder: (_, _) => const _HeroFallback(),
                )
              else
                const _HeroFallback(),
              const Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.bottomCenter,
                      end: Alignment(0, 0.1),
                      colors: [
                        Color(0xF50A0A10),
                        Color(0xB80A0A10),
                        Colors.transparent,
                      ],
                      stops: [0.0, 0.42, 0.9],
                    ),
                  ),
                ),
              ),
              Positioned(
                left: StreamXSpacing.md,
                right: StreamXSpacing.md,
                bottom: StreamXSpacing.md,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const StreamXBadge(
                          text: 'EXCLUSIVE PREMIERE',
                          filled: true,
                        ),
                        const SizedBox(width: StreamXSpacing.sm),
                        _RatingPill(rating: content.rating),
                        const SizedBox(width: StreamXSpacing.sm),
                        ImdbRatingPill(
                          contentId: content.id,
                          title: content.title,
                          year: content.releaseYear,
                        ),
                      ],
                    ),
                    const SizedBox(height: StreamXSpacing.sm),
                    Text(
                      content.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: StreamXTypography.headlineMedium.copyWith(
                        color: StreamXColors.onSurface,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    if (meta.isNotEmpty) ...[
                      const SizedBox(height: StreamXSpacing.xs),
                      Text(
                        meta,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: StreamXTypography.bodySmall.copyWith(
                          color: StreamXColors.onSurfaceVariant,
                        ),
                      ),
                    ],
                    const SizedBox(height: StreamXSpacing.md),
                    Row(
                      children: [
                        Expanded(
                          child: _GradientPlayButton(
                            label: 'Play',
                            onTap: () {
                              if (content.type == ContentType.movie) {
                                StreamXRouter.goWatch(context, content.id);
                              } else {
                                context.push(
                                  StreamXRouter.detailsRoute(content.id),
                                );
                              }
                            },
                          ),
                        ),
                        const SizedBox(width: StreamXSpacing.sm),
                        _GlassPillButton(
                          icon: Icons.add_rounded,
                          label: 'My List',
                          onTap: () => context.push(
                            StreamXRouter.detailsRoute(content.id),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HeroFallback extends StatelessWidget {
  const _HeroFallback();

  @override
  Widget build(BuildContext context) {
    return Container(
      color: StreamXColors.surface,
      alignment: Alignment.center,
      child: const Icon(
        Icons.image_outlined,
        size: 40,
        color: StreamXColors.surfaceContainerHigh,
      ),
    );
  }
}

class _RatingPill extends StatelessWidget {
  const _RatingPill({this.rating});

  final double? rating;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: StreamXSpacing.sm, vertical: 3),
      decoration: BoxDecoration(
        color: StreamXColors.glassSurface,
        borderRadius: const BorderRadius.all(Radius.circular(999)),
        border: Border.fromBorderSide(
          const BorderSide(color: StreamXColors.glassBorder),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.star_rounded, size: 14, color: StreamXColors.primaryBright),
          const SizedBox(width: 3),
          Text(
            rating?.toStringAsFixed(1) ?? '—',
            style: StreamXTypography.labelMedium.copyWith(
              color: StreamXColors.onSurface,
            ),
          ),
        ],
      ),
    );
  }
}

class _GradientPlayButton extends StatelessWidget {
  const _GradientPlayButton({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: Ink(
        decoration: BoxDecoration(
          gradient: StreamXColors.primaryGradient,
          borderRadius: const BorderRadius.all(
            Radius.circular(StreamXRadius.pill),
          ),
          boxShadow: const [
            BoxShadow(
              color: StreamXColors.primaryGlow,
              blurRadius: 18,
              offset: Offset(0, 6),
            ),
          ],
        ),
        child: InkWell(
          borderRadius: const BorderRadius.all(
            Radius.circular(StreamXRadius.pill),
          ),
          onTap: onTap,
          child: Container(
            height: 48,
            alignment: Alignment.center,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.play_arrow_rounded,
                    color: StreamXColors.onPrimary),
                const SizedBox(width: StreamXSpacing.xs),
                Text(
                  label,
                  style: StreamXTypography.titleSmall.copyWith(
                    color: StreamXColors.onPrimary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _GlassPillButton extends StatelessWidget {
  const _GlassPillButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: Ink(
        decoration: BoxDecoration(
          color: StreamXColors.glassSurface,
          borderRadius: const BorderRadius.all(
            Radius.circular(StreamXRadius.pill),
          ),
          border: Border.fromBorderSide(
            const BorderSide(color: StreamXColors.glassBorder),
          ),
        ),
        child: InkWell(
          borderRadius: const BorderRadius.all(
            Radius.circular(StreamXRadius.pill),
          ),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: StreamXSpacing.md,
            ),
            child: SizedBox(
              height: 48,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 20, color: StreamXColors.onSurface),
                  const SizedBox(width: StreamXSpacing.xs),
                  Text(
                    label,
                    style: StreamXTypography.titleSmall.copyWith(
                      color: StreamXColors.onSurface,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Gold VIP banner from the Stitch feed ("Go Premium VIP / Claim VIP").
class _VipBanner extends StatelessWidget {
  const _VipBanner();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: StreamXSpacing.screenMargin,
      ),
      child: Container(
        padding: const EdgeInsets.all(StreamXSpacing.md),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0x33F5C451), Color(0x14FFD166)],
          ),
          borderRadius: const BorderRadius.all(
            Radius.circular(StreamXRadius.md),
          ),
          border: Border.all(color: const Color(0x66F5C451)),
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [Color(0xFFF5C451), Color(0xFFFFD166)],
                ),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.workspace_premium_rounded,
                color: Color(0xFF1A1204),
              ),
            ),
            const SizedBox(width: StreamXSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Go Premium VIP',
                    style: StreamXTypography.titleMedium.copyWith(
                      color: StreamXColors.onSurface,
                    ),
                  ),
                  Text(
                    'Unlock 4K HDR & 1-Hour Simuls.',
                    style: StreamXTypography.bodySmall.copyWith(
                      color: StreamXColors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            Material(
              color: Colors.transparent,
              child: Ink(
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFFF5C451), Color(0xFFFFD166)],
                  ),
                  borderRadius: const BorderRadius.all(
                    Radius.circular(StreamXRadius.pill),
                  ),
                ),
                child: InkWell(
                  borderRadius: const BorderRadius.all(
                    Radius.circular(StreamXRadius.pill),
                  ),
                  onTap: () => context.push(StreamXRouter.premium),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: StreamXSpacing.md,
                      vertical: 10,
                    ),
                    child: Text(
                      'Claim VIP',
                      style: StreamXTypography.labelMedium.copyWith(
                        color: const Color(0xFF1A1204),
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// External (non-Supabase) shelf backed by the content-source registry.
/// Uses the same empty/error retry handling as every DB shelf.
class _ExternalRow extends ConsumerWidget {
  const _ExternalRow({
    required this.shelf,
    required this.title,
    required this.subtitle,
  });

  final ContentShelf shelf;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<ContentItem>> row = ref.watch(externalShelfProvider(shelf));
    return _Shelf(
      title: title,
      subtitle: subtitle,
      row: row,
      onRetry: () => ref.invalidate(externalShelfProvider(shelf)),
    );
  }
}

class _TrendingTodayRow extends ConsumerWidget {
  const _TrendingTodayRow();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<ContentItem>> row = ref.watch(trendingTodayProvider);
    return _Shelf(
      title: 'Trending Today',
      subtitle: 'UPDATED WEEKLY',
      row: row,
      onRetry: () => ref.invalidate(trendingTodayProvider),
    );
  }
}

class _Top10InIndiaRow extends ConsumerWidget {
  const _Top10InIndiaRow();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<ContentItem>> row =
        ref.watch(top10InIndiaProvider);
    return _NumberedShelf(
      title: 'Top 10 In India',
      subtitle: 'RANKED TODAY',
      row: row,
      onRetry: () => ref.invalidate(top10InIndiaProvider),
    );
  }
}

class _WebSeriesRow extends ConsumerWidget {
  const _WebSeriesRow();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<ContentItem>> row = ref.watch(webSeriesRowProvider);
    return _Shelf(
      title: 'Binge-Worthy Web Series',
      subtitle: 'HIGH-QUALITY',
      row: row,
      onRetry: () => ref.invalidate(webSeriesRowProvider),
    );
  }
}

class _NewReleasesRow extends ConsumerWidget {
  const _NewReleasesRow();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<ContentItem>> row = ref.watch(newReleasesProvider);
    return _Shelf(
      title: 'New Releases',
      subtitle: 'CALENDAR',
      row: row,
      onRetry: () => ref.invalidate(newReleasesProvider),
    );
  }
}

class _PremiumPicksRow extends ConsumerWidget {
  const _PremiumPicksRow();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<ContentItem>> row = ref.watch(premiumPicksProvider);
    return _Shelf(
      title: 'Premium Picks',
      subtitle: 'VIP-ONLY ACCESS',
      row: row,
      onRetry: () => ref.invalidate(premiumPicksProvider),
    );
  }
}

/// Shelf that hides when data is empty, shows ContentRow otherwise.
class _Shelf extends StatelessWidget {
  const _Shelf({
    required this.title,
    required this.subtitle,
    required this.row,
    required this.onRetry,
  });

  final String title;
  final String subtitle;
  final AsyncValue<List<ContentItem>> row;
  final VoidCallback onRetry;

  /// Titles blocked from public home rails (adult / NSFW content).
  /// shortcut: title-based blocklist; upgrade to an `is_nsfw` DB column
  ///   when admin panel supports it.
  static const Set<String> _blockedTitles = <String>{
    'overflow',
  };

  static List<ContentItem> _filterAdult(List<ContentItem> items) {
    return items
        .where((ContentItem item) =>
            !_blockedTitles.contains(item.title.toLowerCase()))
        .toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    final List<ContentItem>? items = row.value != null
        ? _filterAdult(row.value!)
        : row.value;
    if (!row.isLoading && row.error == null && (items == null || items.isEmpty)) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: StreamXSpacing.lg),
      child: ContentRow(
        title: title,
        subtitle: subtitle,
        items: items ?? const [],
        isLoading: row.isLoading,
        error: row.error,
        onRetry: onRetry,
      ),
    );
  }
}

/// Numbered Top-10 rail: big rank digits overlapping the poster, exactly
/// like the Stitch "Top 10 In India" treatment.
class _NumberedShelf extends StatelessWidget {
  const _NumberedShelf({
    required this.title,
    required this.subtitle,
    required this.row,
    required this.onRetry,
  });

  final String title;
  final String subtitle;
  final AsyncValue<List<ContentItem>> row;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final List<ContentItem>? items = row.value;
    if (!row.isLoading && row.error == null && (items == null || items.isEmpty)) {
      return const SizedBox.shrink();
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: StreamXSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: StreamXSpacing.screenMargin,
            ),
            child: StreamXSectionHeader(title: title, subtitle: subtitle),
          ),
          const SizedBox(height: StreamXSpacing.sm),
          if (row.isLoading)
            const PosterSkeletonRow()
          else if (row.hasError)
            SizedBox(
              height: 240,
              child: Center(
                child: Text(
                  'Could not load this row',
                  style: StreamXTypography.bodySmall.copyWith(
                    color: StreamXColors.textMuted,
                  ),
                ),
              ),
            )
          else
            SizedBox(
              height: 250,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(
                  horizontal: StreamXSpacing.screenMargin,
                ),
                itemCount: items!.length,
                separatorBuilder: (_, _) =>
                    const SizedBox(width: StreamXSpacing.sm),
                itemBuilder: (BuildContext context, int index) =>
                    _Top10Card(rank: index + 1, content: items[index]),
              ),
            ),
        ],
      ),
    );
  }
}

class _Top10Card extends StatelessWidget {
  const _Top10Card({required this.rank, required this.content});

  final int rank;
  final ContentItem content;

  @override
  Widget build(BuildContext context) {
    final String? artwork = content.posterUrl ?? content.bannerUrl;

    return InkWell(
      borderRadius: const BorderRadius.all(Radius.circular(StreamXRadius.md)),
      onTap: () => context.push(StreamXRouter.detailsRoute(content.id)),
      child: SizedBox(
        width: 150,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              left: 0,
              top: 28,
              child: ClipRRect(
                borderRadius: const BorderRadius.all(
                  Radius.circular(StreamXRadius.md),
                ),
                child: SizedBox(
                  width: 130,
                  height: 190,
                  child: artwork == null
                      ? Container(
                          color: StreamXColors.surface,
                          alignment: Alignment.center,
                          child: const Icon(Icons.local_movies_outlined),
                        )
                      : CachedNetworkImage(
                          imageUrl: artwork,
                          fit: BoxFit.cover,
                          errorWidget: (_, _, _) => Container(
                            color: StreamXColors.surface,
                          ),
                        ),
                ),
              ),
            ),
            Positioned(
              left: -6,
              bottom: 96,
              child: Text(
                '$rank',
                style: StreamXTypography.displayLarge.copyWith(
                  fontSize: 88,
                  fontWeight: FontWeight.w900,
                  color: StreamXColors.onSurface,
                  height: 1,
                ),
              ),
            ),
            Positioned(
              left: 12,
              right: 4,
              bottom: 0,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    content.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: StreamXTypography.labelMedium.copyWith(
                      color: StreamXColors.onSurface,
                    ),
                  ),
                  if (content.rating != null)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.star_rounded,
                          size: 12,
                          color: StreamXColors.primaryBright,
                        ),
                        const SizedBox(width: 2),
                        Text(
                          content.rating!.toStringAsFixed(1),
                          style: StreamXTypography.labelSmall.copyWith(
                            color: StreamXColors.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(width: 4),
                        ImdbRatingPill(
                          contentId: content.id,
                          title: content.title,
                          year: content.releaseYear,
                          compact: true,
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BackendBanner extends StatelessWidget {
  const _BackendBanner();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(
        horizontal: StreamXSpacing.screenMargin,
      ),
      child: StreamXCard(
        padding: EdgeInsets.all(StreamXSpacing.md),
        child: Row(
          children: [
            Icon(
              Icons.cloud_off_outlined,
              color: StreamXColors.primaryBright,
              size: 20,
            ),
            SizedBox(width: StreamXSpacing.sm),
            Expanded(
              child: Text(
                'Backend not configured: add SUPABASE_URL and '
                'SUPABASE_ANON_KEY to .env to load the catalog.',
                style: StreamXTypography.bodySmall,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
