import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/router/streamx_router.dart';
import '../core/providers/ads_providers.dart';
import '../features/ads/presentation/ad_presentation.dart';
import '../app/theme/streamx_colors.dart';
import '../app/theme/streamx_typography.dart';
import '../core/constants/app_constants.dart';
import '../models/episode.dart';

/// Row for an episode: thumbnail, EP number, title and duration. Tapping
/// routes to the player container for that episode.
class EpisodeListItem extends ConsumerWidget {
  const EpisodeListItem({super.key, required this.episode});

  final Episode episode;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Padding(
      padding: const EdgeInsets.only(bottom: StreamXSpacing.sm),
      child: StreamXEpisodeCard(
        episode: episode,
        onTap: () async {
          await showInterstitialAdFlow<int>(
            context: context,
            service: ref.read(adLinkServiceProvider),
            onContinue: () async {
              if (context.mounted) {
                StreamXRouter.goWatch(
                  context,
                  episode.contentId,
                  episodeId: episode.id,
                );
              }
              return 1;
            },
          );
        },
      ),
    );
  }
}

/// Extracted card (no navigation baked in) so the admin panel (Phase 7)
/// can reuse it without routing side effects.
class StreamXEpisodeCard extends StatelessWidget {
  const StreamXEpisodeCard({
    super.key,
    required this.episode,
    this.onTap,
  });

  final Episode episode;
  final VoidCallback? onTap;

  String get _durationLabel {
    final int? seconds = episode.durationSeconds;
    if (seconds == null) {
      return '—';
    }
    final int minutes = seconds ~/ 60;
    if (minutes >= 60) {
      return '${minutes ~/ 60}h ${minutes % 60}m';
    }
    return '$minutes min';
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: StreamXColors.surface,
      borderRadius: const BorderRadius.all(
        Radius.circular(StreamXRadius.md),
      ),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.all(
          Radius.circular(StreamXRadius.md),
        ),
        side: const BorderSide(color: StreamXColors.glassBorder),
      ),
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          height: 84,
          child: Row(
            children: [
              Container(
                width: 132,
                height: 84,
                color: StreamXColors.surfaceContainerLow,
                child: episode.thumbnailUrl == null
                    ? const Icon(
                        Icons.smart_display_outlined,
                        color: StreamXColors.surfaceContainerHighest,
                      )
                    : Image.network(
                        episode.thumbnailUrl!,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => const Icon(
                          Icons.smart_display_outlined,
                          color: StreamXColors.surfaceContainerHighest,
                        ),
                      ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(StreamXSpacing.sm),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Episode ${episode.episodeNumber}',
                        style: StreamXTypography.labelSmall.copyWith(
                          color: StreamXColors.primaryBright,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Expanded(
                        child: Text(
                          episode.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: StreamXTypography.titleSmall.copyWith(
                            color: StreamXColors.onSurface,
                          ),
                        ),
                      ),
                      Text(
                        _durationLabel,
                        style: StreamXTypography.bodySmall.copyWith(
                          color: StreamXColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const Padding(
                padding: EdgeInsets.all(StreamXSpacing.sm),
                child: Icon(
                  Icons.play_circle_outline_rounded,
                  size: 26,
                  color: StreamXColors.primaryBright,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
