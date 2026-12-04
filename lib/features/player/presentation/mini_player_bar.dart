import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/router/streamx_router.dart';
import '../../../app/theme/streamx_colors.dart';
import '../../../app/theme/streamx_typography.dart';
import '../../../core/constants/app_constants.dart';
import '../../details/application/content_providers.dart';
import '../application/mini_player_provider.dart';

/// Persistent mini-player bar shown by the shell while a playback
/// session exists. Tapping it re-opens the player at the same content
/// (and episode when present); the ✕ clears the bar.
class StreamXMiniPlayerBar extends ConsumerWidget {
  const StreamXMiniPlayerBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final MiniPlayerSession? session = ref.watch(miniPlayerProvider);
    if (session == null) return const SizedBox.shrink();

    final detail = ref.watch(contentDetailProvider(session.contentId));
    final String title = detail.value?.title ?? 'Now playing';

    return Material(
      color: StreamXColors.surfaceHigh,
      child: SafeArea(
        top: false,
        child: InkWell(
          onTap: () => StreamXRouter.goWatch(
            context,
            session.contentId,
            episodeId: session.episodeId,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: StreamXSpacing.screenMargin,
              vertical: StreamXSpacing.sm,
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.play_circle_fill_rounded,
                  color: StreamXColors.primaryBright,
                ),
                const SizedBox(width: StreamXSpacing.md),
                Expanded(
                  child: Text(
                    title,
                    style: StreamXTypography.titleSmall,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded, size: 20),
                  onPressed: () =>
                      ref.read(miniPlayerProvider.notifier).state = null,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
