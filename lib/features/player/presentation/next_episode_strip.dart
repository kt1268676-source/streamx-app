import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/router/streamx_router.dart';
import '../../../app/theme/streamx_colors.dart';
import '../../../app/theme/streamx_typography.dart';
import '../../../core/constants/app_constants.dart';
import '../../../models/episode.dart';
import '../../details/application/content_providers.dart';

class NextEpisodeStrip extends ConsumerWidget {
  const NextEpisodeStrip({super.key, required this.contentId, this.currentEpisodeId});

  final String contentId;
  final String? currentEpisodeId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final episodes = ref.watch(allEpisodesProvider(contentId));
    return episodes.when(
      loading: () => const SizedBox.shrink(),
      error: (_, _) => const SizedBox.shrink(),
      data: (items) {
        if (items.isEmpty) return const SizedBox.shrink();
        // V4.2 fix: the strip previously walked the flat episode list
        // across every season (episode_number ordering interleaves
        // seasons). Scope it to the CURRENT episode's season so "next"
        // always means next chronological episode of the same season.
        final List<Episode> seasonItems = currentEpisodeId == null
            ? items
            : () {
                final int currentIndex =
                    items.indexWhere((e) => e.id == currentEpisodeId);
                if (currentIndex < 0) return items;
                final String seasonId = items[currentIndex].seasonId;
                return items.where((e) => e.seasonId == seasonId).toList();
              }();
        final int index =
            seasonItems.indexWhere((e) => e.id == currentEpisodeId);
        final List<Episode> visible = index >= 0
            ? seasonItems.skip(index + 1).take(12).toList()
            : seasonItems.take(12).toList();
        if (visible.isEmpty) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Next Episodes', style: StreamXTypography.titleMedium),
            const SizedBox(height: StreamXSpacing.sm),
            SizedBox(
              height: 104,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: visible.length,
                separatorBuilder: (_, _) => const SizedBox(width: StreamXSpacing.sm),
                itemBuilder: (_, i) {
                  final Episode e = visible[i];
                  return InkWell(
                    onTap: () => StreamXRouter.goWatch(context, contentId, episodeId: e.id),
                    child: SizedBox(
                      width: 150,
                      child: DecoratedBox(
                        decoration: BoxDecoration(color: StreamXColors.surface, borderRadius: BorderRadius.circular(StreamXRadius.md)),
                        child: Padding(
                          padding: const EdgeInsets.all(StreamXSpacing.xs),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(child: e.thumbnailUrl == null ? const Icon(Icons.play_circle_outline) : Image.network(e.thumbnailUrl!, fit: BoxFit.cover, width: double.infinity)),
                              Text('EP ${e.episodeNumber}', style: StreamXTypography.labelSmall),
                            ],
                          ),
                        ),
                      ),
                    ),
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
