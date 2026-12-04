import 'package:flutter/material.dart';

import '../app/theme/streamx_colors.dart';
import '../app/theme/streamx_typography.dart';
import '../core/constants/app_constants.dart';
import '../core/widgets/streamx_chips.dart';
import '../models/video_source.dart';

/// Renders provider-neutral playback targets as language tags.
/// Deliberately shows NO URLs and NO provider ids (master rule): the
/// player/details UI only ever sees quality + audio language.
///
/// One chip per language (rows arrive sort_order-ordered, so the
/// prioritized stream row wins its language's chip). Chips are tappable
/// when [onSourceSelected] is provided — the player wires it so tapping a
/// language tag re-resolves playback for that row. Without the callback
/// (details preview) the chips stay informational badges.
class SourceBadgeRow extends StatelessWidget {
  const SourceBadgeRow({
    super.key,
    required this.sources,
    this.selectedSourceId,
    this.onSourceSelected,
  });

  final List<VideoSource> sources;

  /// Source row currently driving playback (highlighted chip).
  final String? selectedSourceId;

  /// Language-tag tap callback. Null → informational badges (no gesture).
  final ValueChanged<VideoSource>? onSourceSelected;

  @override
  Widget build(BuildContext context) {
    if (sources.isEmpty) {
      return Text(
        'No active source for this item yet.',
        style: StreamXTypography.bodySmall.copyWith(
          color: StreamXColors.textMuted,
        ),
      );
    }

    // First row per language — duplicates (same language across
    // provider rows) collapse into a single tappable tag.
    final List<VideoSource> tags = <VideoSource>[];
    final Set<String> seenLanguages = <String>{};
    for (final VideoSource source in sources) {
      if (seenLanguages.add(source.language)) {
        tags.add(source);
      }
    }

    return Wrap(
      spacing: StreamXSpacing.sm,
      runSpacing: StreamXSpacing.xs,
      children: [
        for (final VideoSource source in tags)
          GestureDetector(
            onTap: onSourceSelected == null
                ? null
                : () => onSourceSelected!(source),
            child: StreamXBadge(
              text: '${source.quality} · ${source.language}',
              style: source.language == 'japanese'
                  ? StreamXBadgeStyle.violet
                  : StreamXBadgeStyle.cyan,
              filled: source.id == selectedSourceId,
            ),
          ),
      ],
    );
  }
}
