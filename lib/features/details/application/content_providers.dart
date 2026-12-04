import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/providers/backend_providers.dart';
import '../../../../core/providers/content_providers.dart';
import '../../../../models/content_item.dart';
import '../../../../models/episode.dart';
import '../../../../models/external_content.dart';
import '../../../../models/season.dart';
import '../../../../models/video_source.dart';
import '../../../../services/content/content_source.dart';
import '../../../../services/video/video_provider.dart';

/// Details screen data. Key: content id.
///
/// External ids (`'<sourceId>:<providerReference>'`, e.g.
/// `4movie:movie:1368337`) resolve through the external content registry
/// and never touch Supabase; DB UUIDs keep the existing repository path.
final contentDetailProvider = FutureProvider.family<ContentItem?, String>(
  (ref, String contentId) async {
    final ExternalContentRef? external = ExternalContentRef.tryParse(contentId);
    if (external != null) {
      final ContentSourceAdapter? adapter = ref
          .watch(contentSourceRegistryProvider)
          .adapterFor(external.sourceId);
      if (adapter == null) return null;

      final ExternalContent detail = await adapter.fetchDetail(
        ExternalContent(
          sourceId: external.sourceId,
          externalId: external.externalId,
          title: '',
          type: external.contentType,
        ),
      );
      return detail.toContentItem();
    }

    return ref.watch(contentRepositoryProvider).getContent(contentId);
  },
);

/// Seasons of an anime title. Key: content id.
final seasonsProvider = FutureProvider.family<List<Season>, String>(
  (ref, String contentId) =>
      ref.watch(contentRepositoryProvider).getSeasons(contentId),
);

/// Episodes of one season. Key: (contentId, seasonId).
final episodesProvider = FutureProvider.family<List<Episode>, (String, String)>(
  (ref, ids) async {
    final List<Episode> episodes =
        await ref.watch(contentRepositoryProvider).getEpisodes(
              ids.$1,
              seasonId: ids.$2,
            );
    return _withThumbnailFallback(
      episodes,
      await _titleArtwork(ref, ids.$1),
    );
  },
);

Future<String?> _titleArtwork(Ref ref, String contentId) async {
  final ContentItem? content =
      await ref.read(contentDetailProvider(contentId).future);
  return content?.posterUrl ?? content?.bannerUrl;
}

List<Episode> _withThumbnailFallback(
  List<Episode> episodes,
  String? fallback,
) {
  if (fallback == null || fallback.isEmpty) return episodes;
  return episodes
      .map(
        (Episode e) => e.thumbnailUrl == null || e.thumbnailUrl!.isEmpty
            ? e.copyWith(thumbnailUrl: fallback)
            : e,
      )
      .toList(growable: false);
}

final allEpisodesProvider = FutureProvider.family<List<Episode>, String>(
  (ref, String contentId) async {
    // External series (4movie / kisskh / movieboxonline / 7movies) resolve
    // their episode tree through the content source adapter; DB titles go
    // through the repository. Both paths return EVERY episode of the
    // series — a single-episode series simply yields that one episode.
    final ExternalContentRef? external = ExternalContentRef.tryParse(contentId);
    final List<Episode> episodes;
    String? fallback;
    if (external != null) {
      final ContentSourceAdapter? adapter = ref
          .watch(contentSourceRegistryProvider)
          .adapterFor(external.sourceId);
      if (adapter == null) return const <Episode>[];
      final ExternalContent detail = await adapter.fetchDetail(
        ExternalContent(
          sourceId: external.sourceId,
          externalId: external.catalogId,
          title: '',
          type: external.contentType,
        ),
      );
      episodes = await adapter.fetchEpisodes(detail);
      fallback = detail.posterUrl ?? detail.backdropUrl;
    } else {
      episodes = await ref.watch(contentRepositoryProvider).getEpisodes(contentId);
      fallback = await _titleArtwork(ref, contentId);
    }

    // Every episode card should show a photo. Sources that don't expose a
    // per-episode still (KissKH, some DB rows) fall back to the title's
    // poster/banner so no episode renders an empty placeholder.
    return _withThumbnailFallback(episodes, fallback);
  },
);

/// Active playback targets. Key: (contentId, episodeId?).
///
/// External ids get one synthetic, provider-neutral source: the source id
/// becomes `VideoSource.provider` and the parsed reference is passed to
/// the matching [VideoProvider] untouched. No stream URL is ever stored
/// here — resolution stays in the player/provider layer.
final videoSourcesProvider = FutureProvider.family<
    List<VideoSource>, (String, String?)>(
  (ref, ids) async {
    final ExternalContentRef? external = ExternalContentRef.tryParse(ids.$1);
    if (external != null) {
      final ContentSourceAdapter? adapter = ref
          .watch(contentSourceRegistryProvider)
          .adapterFor(external.sourceId);
      if (adapter == null) {
        throw SourceUnavailableException(
          'No external content source registered for '
          '"${external.sourceId}".',
        );
      }

      return <VideoSource>[
        VideoSource(
          id: 'ext:${external.sourceId}:${external.providerReference}',
          contentId: ids.$1,
          episodeId: ids.$2,
          provider: external.sourceId,
          providerReference: external.providerReference,
          quality: 'Auto',
          language: 'auto',
          status: VideoSourceStatus.active,
        ),
      ];
    }

    return ref.watch(contentRepositoryProvider).getVideoSources(
          contentId: ids.$1,
          episodeId: ids.$2,
        );
  },
);
