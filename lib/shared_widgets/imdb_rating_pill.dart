import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/theme/streamx_colors.dart';
import '../app/theme/streamx_typography.dart';
import '../core/constants/app_constants.dart';
import '../core/providers/imdb_rating_providers.dart';
import '../services/rating/imdb_rating_service.dart';

/// Compact IMDb rating pill: `★ 8.3 (100.9K)`.
///
/// Renders nothing until a rating resolves, so it can be placed beside the
/// existing catalog rating badge without changing layouts or widget tests
/// when IMDb data is unavailable.
class ImdbRatingPill extends ConsumerWidget {
  const ImdbRatingPill({
    super.key,
    required this.contentId,
    required this.title,
    this.year,
    this.imdbId,
    this.compact = false,
  });

  final String contentId;
  final String title;
  final int? year;
  final String? imdbId;

  /// Smaller star/text for dense poster cards and numbered rails.
  final bool compact;

  /// `100859 → 100.9K`, `725181 → 725.2K`, `842 → 842`.
  static String compactVotes(int votes) {
    if (votes >= 1000000) {
      return '${(votes / 1000000).toStringAsFixed(1)}M';
    }
    if (votes >= 1000) {
      return '${(votes / 1000).toStringAsFixed(1)}K';
    }
    return '$votes';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ImdbRating? rating = ref
        .watch(
          imdbRatingProvider(
            ImdbRatingKey(
              contentId: contentId,
              title: title,
              year: year,
              imdbId: imdbId,
            ),
          ),
        )
        .value;

    if (rating == null) return const SizedBox.shrink();

    final TextStyle textStyle = compact
        ? StreamXTypography.labelSmall
        : StreamXTypography.labelMedium;
    final String votes = compactVotes(rating.votes);

    // Narrow poster cards can be tighter than the pill's intrinsic width;
    // scale the whole pill down instead of overflowing the card.
    return Semantics(
      label: 'IMDb ${rating.score.toStringAsFixed(1)} from ${rating.votes} votes',
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Container(
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 6 : StreamXSpacing.sm,
            vertical: compact ? 2 : 3,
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
              Icon(
                Icons.star_rounded,
                size: compact ? 12 : 14,
                color: StreamXColors.primaryBright,
              ),
              const SizedBox(width: 3),
              Text(
                rating.score.toStringAsFixed(1),
                style: textStyle.copyWith(color: StreamXColors.onSurface),
              ),
              const SizedBox(width: 3),
              Text(
                '($votes)',
                style: textStyle.copyWith(color: StreamXColors.textMuted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
