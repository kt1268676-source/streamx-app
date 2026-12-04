import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/streamx_router.dart';
import '../../../app/theme/streamx_colors.dart';
import '../../../app/theme/streamx_typography.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/providers/backend_providers.dart';
import '../../../core/widgets/state_views.dart';
import '../../../core/widgets/streamx_buttons.dart';
import '../../../core/widgets/streamx_card.dart';
import '../../../core/widgets/streamx_chips.dart';
import '../../../models/content_item.dart';
import '../../../models/episode.dart';
import '../../../models/external_content.dart';
import '../../../models/season.dart';
import '../../../models/video_source.dart';
import '../../../shared_widgets/episode_list_item.dart';
import '../../../shared_widgets/imdb_rating_pill.dart';
import '../../../shared_widgets/source_badge_row.dart';
import '../../community/presentation/comments_section.dart';
import '../../../core/providers/ads_providers.dart';
import '../../ads/presentation/ad_presentation.dart';
import '../../../services/video/video_provider.dart';
import '../../auth/application/auth_controller.dart';
import '../../auth/domain/user_profile.dart';
import '../application/content_providers.dart';
import '../application/vip_access.dart';

/// Current signed-in profile (or null for guests) — convenience for
/// the VIP-lock checks on this screen.
UserProfile? _authProfile(WidgetRef ref) {
  final AuthStatus auth = ref.watch(authControllerProvider);
  return auth is AuthSignedIn ? auth.profile : null;
}

/// Media details: poster/banners, title metadata, description and the
/// season/episode selector (anime) or straight Watch Now (movies).
/// Data is fully driven by the Phase 4 repositories.
class DetailsScreen extends ConsumerWidget {
  const DetailsScreen({super.key, required this.contentId});

  final String contentId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bool backendReady = ref.watch(backendReadyProvider);
    final bool isExternal = ExternalContentRef.tryParse(contentId) != null;
    final AsyncValue<ContentItem?> detail =
        ref.watch(contentDetailProvider(contentId));

    if (!backendReady && !isExternal) {
      return Scaffold(
        backgroundColor: StreamXColors.canvas,
        appBar: AppBar(),
        body: const SafeArea(
          child: SingleChildScrollView(
            padding: EdgeInsets.all(StreamXSpacing.screenMargin),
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
                      'SUPABASE_ANON_KEY to .env to load details.',
                      style: StreamXTypography.bodySmall,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    if (detail.isLoading && !detail.hasValue) {
      return Scaffold(
        backgroundColor: StreamXColors.canvas,
        appBar: AppBar(),
        body: const LoadingView(title: 'Loading details'),
      );
    }

    if (detail.hasError) {
      return Scaffold(
        backgroundColor: StreamXColors.canvas,
        appBar: AppBar(),
        body: SafeArea(
          child: ErrorView(
            title: 'Could not load this title',
            subtitle: describeError(detail.error),
            onRetry: () => ref.invalidate(contentDetailProvider(contentId)),
          ),
        ),
      );
    }

    final ContentItem? content = detail.value;
    if (content == null) {
      return Scaffold(
        backgroundColor: StreamXColors.canvas,
        appBar: AppBar(),
        body: SafeArea(
          child: EmptyView(
            icon: Icons.local_movies_outlined,
            title: 'Title not found',
            subtitle: 'It may be unpublished or removed.',
            actionLabel: 'Back to Home',
            onAction: () => context.go(StreamXRouter.home),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: StreamXColors.canvas,
      appBar: AppBar(),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.only(
            bottom: StreamXSpacing.xl,
          ),
          children: [
            _PosterHero(content: content),
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: StreamXSpacing.screenMargin,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: StreamXSpacing.md),
                  Text(
                    content.title,
                    style: StreamXTypography.headlineMedium.copyWith(
                      color: StreamXColors.onSurface,
                    ),
                  ),
                  const SizedBox(height: StreamXSpacing.xs),
                  Row(
                    children: [
                      StreamXBadge(text: content.type.name.toUpperCase()),
                      const SizedBox(width: StreamXSpacing.sm),
                      _GlassMetaChip(
                        label: content.releaseYear?.toString() ?? '—',
                        icon: Icons.calendar_month_outlined,
                      ),
                      const SizedBox(width: StreamXSpacing.sm),
                      _GlassMetaChip(
                        label: content.rating?.toStringAsFixed(1) ?? '—',
                        icon: Icons.star_rounded,
                      ),
                      const SizedBox(width: StreamXSpacing.sm),
                      ImdbRatingPill(
                        contentId: content.id,
                        title: content.title,
                        year: content.releaseYear,
                      ),
                    ],
                  ),
                  if (content.description != null &&
                      content.description!.isNotEmpty) ...[
                    const SizedBox(height: StreamXSpacing.md),
                    Text(
                      content.description!,
                      style: StreamXTypography.bodyMedium.copyWith(
                        color: StreamXColors.onSurfaceVariant,
                      ),
                    ),
                  ],
                  if (content.categories.isNotEmpty) ...[
                    const SizedBox(height: StreamXSpacing.md),
                    Wrap(
                      spacing: StreamXSpacing.xs,
                      runSpacing: StreamXSpacing.xs,
                      children: [
                        for (final category in content.categories)
                          StreamXBadge(text: category.name),
                      ],
                    ),
                  ],
                  const SizedBox(height: StreamXSpacing.md),
                  content.isVip
                      ? const Row(
                          children: [
                            StreamXBadge(
                              text: 'VIP CONTENT',
                              style: StreamXBadgeStyle.violet,
                              filled: true,
                            ),
                          ],
                        )
                      : const Row(
                          children: [
                            StreamXBadge(text: 'FREE'),
                          ],
                        ),
                  const SizedBox(height: StreamXSpacing.lg),
                  _BodySection(content: content),
                  const SizedBox(height: StreamXSpacing.md),
                  CommentsSection(contentId: content.id),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PosterHero extends StatelessWidget {
  const _PosterHero({required this.content});

  final ContentItem content;

  String? get _artwork => content.bannerUrl ?? content.posterUrl;

  @override
  Widget build(BuildContext context) {
    // Full-bleed immersive hero: artwork runs edge-to-edge under the
    // app bar zone and fades into the canvas so the title flows
    // directly out of the poster (Stitch details screen treatment).
    return SizedBox(
      height: 260,
      width: double.infinity,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (_artwork != null)
            CachedNetworkImage(
              imageUrl: _artwork!,
              fit: BoxFit.cover,
              errorWidget: (_, _, _) => const _HeroFallback(),
              placeholder: (_, _) => const _HeroFallback(),
            )
          else
            const _HeroFallback(),
          // Bottom fade into the canvas.
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.bottomCenter,
                  end: Alignment(0, 0.1),
                  colors: const [
                    StreamXColors.canvas,
                    Color(0xB80A0A10),
                    Colors.transparent,
                  ],
                  stops: const [0.0, 0.35, 0.9],
                ),
              ),
            ),
          ),
          // Top fade so the app bar zone blends with the artwork.
          const Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: 72,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [StreamXColors.canvas, Colors.transparent],
                ),
              ),
            ),
          ),
        ],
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
        Icons.local_movies_outlined,
        size: 48,
        color: StreamXColors.surfaceContainerHigh,
      ),
    );
  }
}

/// Small glass metadata pill (Stitch details chips): translucent fill,
/// structural rim, optional leading icon.
class _GlassMetaChip extends StatelessWidget {
  const _GlassMetaChip({required this.label, this.icon});

  final String label;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: StreamXSpacing.sm,
        vertical: 3,
      ),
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
          if (icon != null) ...[
            Icon(icon, size: 12, color: StreamXColors.primaryBright),
            const SizedBox(width: 3),
          ],
          Text(
            label,
            style: StreamXTypography.labelMedium.copyWith(
              color: StreamXColors.onSurface,
            ),
          ),
        ],
      ),
    );
  }
}

/// Episode selector (anime) or video-source preview (movies).
class _BodySection extends ConsumerWidget {
  const _BodySection({required this.content});

  final ContentItem content;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ExternalContentRef? externalRef = ExternalContentRef.tryParse(content.id);
    final bool externalMovie = externalRef?.isMovie ?? false;

    // Movies (DB or external) get the movie-style Watch Now card.
    if (content.type == ContentType.movie || externalMovie) {
      return _MovieSection(content: content);
    }
    // External SERIES (K-Drama / C-Drama / web series via 4movie, KissKH,
    // …) get the full upstream episode list — every season of the series,
    // or just the single episode when that is all the source has.
    if (externalRef != null) {
      return _ExternalSeriesSection(contentId: content.id);
    }
    // DB web series: load and show ALL episodes of the title.
    if (content.type == ContentType.webSeries) {
      return _AllEpisodesSection(contentId: content.id);
    }
    // DB anime: season chips + per-season episode list.
    return _SeasonEpisodeSection(content: content);
  }
}

/// External series details body: the upstream episode list for the title
/// (all seasons, or the single available episode).
class _ExternalSeriesSection extends ConsumerWidget {
  const _ExternalSeriesSection({required this.contentId});

  final String contentId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<Episode>> episodes = ref.watch(allEpisodesProvider(contentId));

    return StreamXCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Episodes',
            style: StreamXTypography.titleMedium.copyWith(
              color: StreamXColors.onSurface,
            ),
          ),
          const SizedBox(height: StreamXSpacing.sm),
          episodes.when(
            loading: () => const Padding(
              padding: EdgeInsets.all(StreamXSpacing.md),
              child: Center(
                child: SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            ),
            error: (Object error, StackTrace _) => ErrorView(
              title: 'Could not load episodes',
              subtitle: describeError(error),
              onRetry: () => ref.invalidate(allEpisodesProvider(contentId)),
            ),
            data: (List<Episode> list) => list.isEmpty
                ? EmptyView(
                    icon: Icons.smart_display_outlined,
                    title: 'No episodes available yet',
                    subtitle: 'New episodes are added by the catalog sources.',
                  )
                : Column(
                    children: [
                      for (final Episode episode in list)
                        EpisodeListItem(episode: episode),
                    ],
                  ),
          ),
          const SizedBox(height: StreamXSpacing.md),
        ],
      ),
    );
  }
}

/// DB web-series details body: flat list of ALL episodes for the title
/// (multiple seasons included, oldest→newest).
class _AllEpisodesSection extends ConsumerWidget {
  const _AllEpisodesSection({required this.contentId});

  final String contentId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<Episode>> episodes = ref.watch(allEpisodesProvider(contentId));

    return StreamXCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Episodes',
            style: StreamXTypography.titleMedium.copyWith(
              color: StreamXColors.onSurface,
            ),
          ),
          const SizedBox(height: StreamXSpacing.sm),
          episodes.when(
            loading: () => const Padding(
              padding: EdgeInsets.all(StreamXSpacing.md),
              child: Center(
                child: SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            ),
            error: (Object error, StackTrace _) => ErrorView(
              title: 'Could not load episodes',
              subtitle: describeError(error),
              onRetry: () => ref.invalidate(allEpisodesProvider(contentId)),
            ),
            data: (List<Episode> list) => list.isEmpty
                ? EmptyView(
                    icon: Icons.smart_display_outlined,
                    title: 'No episodes published yet',
                    subtitle: 'New episodes are added by the admin team.',
                  )
                : Column(
                    children: [
                      for (final Episode episode in list)
                        EpisodeListItem(episode: episode),
                    ],
                  ),
          ),
          const SizedBox(height: StreamXSpacing.md),
        ],
      ),
    );
  }
}

class _MovieSection extends ConsumerWidget {
  const _MovieSection({required this.content});

  final ContentItem content;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<VideoSource>> sources =
        ref.watch(videoSourcesProvider(
      (content.id, null),
    ));
    // Phase 12: convenience gate so a free user never lands in a
    // playback screen the server would refuse. UI-ONLY — the RPC
    // re-validates VIP access authoritatively.
    final bool vipLocked =
        isVipLockedForUser(content, _authProfile(ref));

    return StreamXCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Available Streams',
            style: StreamXTypography.titleMedium.copyWith(
              color: StreamXColors.onSurface,
            ),
          ),
          const SizedBox(height: StreamXSpacing.sm),
          sources.when(
            loading: () => const Padding(
              padding: EdgeInsets.all(StreamXSpacing.md),
              child: Center(
                child: SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            ),
            error: (Object error, StackTrace _) => Text(
              error is VipRequiredException
                  ? 'This title is VIP-locked — unlock it to browse its '
                      'sources.'
                  : 'Could not load stream sources.',
              style: StreamXTypography.bodySmall.copyWith(
                color: error is VipRequiredException
                    ? StreamXColors.textMuted
                    : StreamXColors.error,
              ),
            ),
            data: (List<VideoSource> data) => SourceBadgeRow(sources: data),
          ),
          const SizedBox(height: StreamXSpacing.md),
          if (vipLocked) ...[
            StreamXSecondaryButton(
              label: 'Become VIP',
              icon: Icons.workspace_premium_outlined,
              expand: true,
              onPressed: () => context.go(StreamXRouter.premium),
            ),
            const SizedBox(height: StreamXSpacing.xs),
            Text(
              'This title needs active VIP access to watch.',
              style: StreamXTypography.bodySmall.copyWith(
                color: StreamXColors.textMuted,
              ),
            ),
          ] else
            StreamXPrimaryButton(
              label: 'Watch Now',
              icon: Icons.play_arrow_rounded,
              expand: true,
              onPressed: () async {
                await showInterstitialAdFlow<int>(
                  context: context,
                  service: ref.read(adLinkServiceProvider),
                  onContinue: () async {
                    if (context.mounted) {
                      StreamXRouter.goWatch(context, content.id);
                    }
                    return 1;
                  },
                );
              },
            ),
        ],
      ),
    );
  }
}

class _SeasonEpisodeSection extends ConsumerStatefulWidget {
  const _SeasonEpisodeSection({required this.content});

  final ContentItem content;

  @override
  ConsumerState<_SeasonEpisodeSection> createState() =>
      _SeasonEpisodeSectionState();
}

class _SeasonEpisodeSectionState extends ConsumerState<_SeasonEpisodeSection> {
  String? _selectedSeasonId;

  @override
  void didUpdateWidget(_SeasonEpisodeSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.content.id != widget.content.id) {
      _selectedSeasonId = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final AsyncValue<List<Season>> seasons =
        ref.watch(seasonsProvider(widget.content.id));

    if (seasons.isLoading && !seasons.hasValue) {
      return const Padding(
        padding: EdgeInsets.all(StreamXSpacing.lg),
        child: LoadingView(),
      );
    }

    final List<Season> seasonList = seasons.value ?? const <Season>[];
    if (seasonList.isEmpty) {
      return EmptyView(
        icon: Icons.smart_display_outlined,
        title: 'No seasons published yet',
        subtitle: 'Episodes will appear here after the catalog is filled.',
      );
    }

    // Default to the first season once data arrives or when state is stale.
    final bool seasonExists = seasonList.any((Season s) => s.id == _selectedSeasonId);
    final Season season = seasonExists
        ? seasonList.firstWhere((Season s) => s.id == _selectedSeasonId)
        : seasonList.first;
    
    if (!seasonExists && season.id != _selectedSeasonId) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() => _selectedSeasonId = season.id);
      });
    }

    final AsyncValue<List<Episode>> episodes = ref.watch(
      episodesProvider((widget.content.id, season.id)),
    );

    return StreamXCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Episodes',
            style: StreamXTypography.titleMedium.copyWith(
              color: StreamXColors.onSurface,
            ),
          ),
          // Phase 12: muted note when the title is VIP-locked for the
          // current user. Episode rows stay tappable — the player is
          // the enforcement UX (server remits VipRequiredException and
          // its dedicated panel routes to the VIP tab).
          if (isVipLockedForUser(widget.content, _authProfile(ref))) ...[
            const SizedBox(height: StreamXSpacing.xs),
            Text(
              'This title needs active VIP access — unlocking it in the '
              'VIP tab covers every season and episode.',
              style: StreamXTypography.bodySmall.copyWith(
                color: StreamXColors.textMuted,
              ),
            ),
          ],
          const SizedBox(height: StreamXSpacing.sm),
          // Season selector chips.
          SizedBox(
            height: 40,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: seasonList.length,
              separatorBuilder: (_, _) =>
                  const SizedBox(width: StreamXSpacing.sm),
              itemBuilder: (_, int index) {
                final Season item = seasonList[index];
                final bool selected = item.id == season.id;
                return StreamXFilterChip(
                  label: item.title?.isEmpty == false
                      ? item.title!
                      : 'Season ${item.seasonNumber}',
                  selected: selected,
                  onSelected: (_) =>
                      setState(() => _selectedSeasonId = item.id),
                );
              },
            ),
          ),
          const SizedBox(height: StreamXSpacing.sm),
          episodes.when(
            loading: () => const Padding(
              padding: EdgeInsets.all(StreamXSpacing.md),
              child: LoadingView(),
            ),
            error: (Object error, StackTrace _) => ErrorView(
              title: 'Could not load episodes',
              subtitle: describeError(error),
              onRetry: () => ref.invalidate(
                episodesProvider((widget.content.id, season.id)),
              ),
            ),
            data: (List<Episode> list) => list.isEmpty
                ? EmptyView(
                    icon: Icons.smart_display_outlined,
                    title: 'No episodes in this season yet',
                    subtitle: 'New episodes are added by the admin team.',
                  )
                : Column(
                    children: [
                      for (final Episode episode in list)
                        EpisodeListItem(episode: episode),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}
