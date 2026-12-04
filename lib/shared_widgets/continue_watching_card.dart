import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../app/router/streamx_router.dart';
import '../app/theme/streamx_colors.dart';
import '../app/theme/streamx_typography.dart';
import '../core/constants/app_constants.dart';
import '../core/widgets/streamx_chips.dart';
import '../models/watch_history_item.dart';

/// Landscape resume card used by the Continue Watching row (Home) and
/// the profile Watch History list. Provider-independent: only ids +
/// progress, resuming routes to the player screen.
class ContinueWatchingCard extends StatelessWidget {
  const ContinueWatchingCard({
    super.key,
    required this.item,
    this.width,
    this.thumbHeight = 112,
    this.showTitle = true,
  });

  final WatchHistoryItem item;

  /// null = fill the parent cross axis (profile list variant).
  final double? width;
  final double thumbHeight;
  final bool showTitle;

  void _defaultOpen(BuildContext context) {
    StreamXRouter.goWatch(
      context,
      item.contentId,
      episodeId: item.episodeId,
    );
  }

  String? get _artwork => item.contentBannerUrl ?? item.contentPosterUrl;

  @override
  Widget build(BuildContext context) {
    final double progress = item.isCompleted
        ? 1.0
        : (item.progressFraction ?? 0.0);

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
        onTap: () => _defaultOpen(context),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              height: thumbHeight,
              width: width,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (_artwork != null)
                    CachedNetworkImage(
                      imageUrl: _artwork!,
                      fit: BoxFit.cover,
                      errorWidget: (_, _, _) => const _HistoryFallback(),
                      placeholder: (_, _) => const _HistoryFallback(),
                    )
                  else
                    const _HistoryFallback(),
                  const Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: <Color>[
                            Colors.transparent,
                            Color(0x99000000),
                          ],
                        ),
                      ),
                    ),
                  ),
                  Center(
                    child: Container(
                      width: 40,
                      height: 40,
                      decoration: const BoxDecoration(
                        color: Color(0x66000000),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.play_arrow_rounded,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  Positioned(
                    top: StreamXSpacing.xs,
                    right: StreamXSpacing.xs,
                    child: StreamXBadge(
                      text: item.isCompleted
                          ? 'COMPLETED'
                          : item.isEpisode && item.episodeNumber != null
                              ? 'EP ${item.episodeNumber}'
                              : 'RESUME',
                      style: item.isCompleted
                          ? StreamXBadgeStyle.violet
                          : StreamXBadgeStyle.cyan,
                      filled: true,
                    ),
                  ),
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: LinearProgressIndicator(
                      value: progress,
                      minHeight: 3,
                      backgroundColor: const Color(0x33000000),
                      valueColor: const AlwaysStoppedAnimation<Color>(
                        StreamXColors.primaryBright,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (showTitle)
              Padding(
                padding: const EdgeInsets.all(StreamXSpacing.sm),
                child: Text(
                  _title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: StreamXTypography.labelMedium.copyWith(
                    color: StreamXColors.onSurface,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  String get _title {
    final String title = item.contentTitle ?? 'Untitled';
    if (item.isEpisode && item.episodeNumber != null) {
      return '$title · Episode ${item.episodeNumber}';
    }
    return title;
  }
}

class _HistoryFallback extends StatelessWidget {
  const _HistoryFallback();

  @override
  Widget build(BuildContext context) {
    return Container(
      color: StreamXColors.surfaceContainerLow,
      alignment: Alignment.center,
      child: const Icon(
        Icons.smart_display_outlined,
        color: StreamXColors.surfaceContainerHigh,
      ),
    );
  }
}
