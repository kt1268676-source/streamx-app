import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../app/router/streamx_router.dart';
import '../app/theme/streamx_colors.dart';
import '../app/theme/streamx_typography.dart';
import '../models/content_item.dart';
import '../core/constants/app_constants.dart';
import '../core/widgets/pressable_scale.dart';
import '../core/widgets/streamx_chips.dart';
import 'imdb_rating_pill.dart';

/// Portrait poster card used in every shelf (trending rows, search grid).
/// Dark vignette + VIP badge + title metadata per the Stitch media cards.
class MediaCard extends StatelessWidget {
  const MediaCard({
    super.key,
    required this.content,
    this.width = 132,
    this.onTap,
    this.flexible = false,
  });

  final ContentItem content;
  final double width;
  final VoidCallback? onTap;

  /// When true (grid usage), the poster flexes to the bounded cell
  /// height instead of forcing `width * 3/2` — prevents RenderFlex
  /// overflow that painted posters over their neighbours.
  final bool flexible;

  void _defaultOpen(BuildContext context) {
    context.push(StreamXRouter.detailsRoute(content.id));
  }

  String? get _image => content.posterUrl ?? content.bannerUrl;

  Widget _buildPoster(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        if (_image != null)
          CachedNetworkImage(
            imageUrl: _image!,
            fit: BoxFit.cover,
            errorWidget: (_, _, _) =>
                _PlaceholderTile(initial: content.title),
            placeholder: (_, _) =>
                _PlaceholderTile(initial: content.title),
          )
        else
          _PlaceholderTile(initial: content.title),
        // Bottom vignette hosting metadata.
        const Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.bottomCenter,
                end: Alignment.center,
                colors: [Color(0xD9000000), Colors.transparent],
              ),
            ),
          ),
        ),
        if (content.isVip)
          const Positioned(
            top: StreamXSpacing.sm,
            right: StreamXSpacing.sm,
            child: StreamXBadge(
              text: 'VIP',
              style: StreamXBadgeStyle.violet,
              filled: true,
            ),
          ),
        Positioned(
          left: StreamXSpacing.sm,
          bottom: StreamXSpacing.xs,
          right: StreamXSpacing.xs,
          child: Text(
            content.releaseYear == null
                ? content.type.name.toUpperCase()
                : '${content.releaseYear}',
            style: StreamXTypography.labelSmall.copyWith(
              color: StreamXColors.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final double height = width * 3 / 2;
    const BorderRadius posterRadius = BorderRadius.all(
      Radius.circular(StreamXRadius.md),
    );

    return PressableScale(
      onTap: onTap ?? () => _defaultOpen(context),
      child: SizedBox(
        width: width,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Expanded must be a direct child of the Column: nesting it
            // inside ClipRRect throws `ParentData is not a subtype of
            // FlexParentData` and the grid paints grey tiles.
            if (flexible)
              Expanded(
                child: ClipRRect(
                  borderRadius: posterRadius,
                  child: _buildPoster(context),
                ),
              )
            else
              ClipRRect(
                borderRadius: posterRadius,
                child: SizedBox(
                  width: width,
                  height: height,
                  child: _buildPoster(context),
                ),
              ),
            const SizedBox(height: StreamXSpacing.xs),
            Text(
              content.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: StreamXTypography.labelMedium.copyWith(
                color: StreamXColors.onSurface,
              ),
            ),
            Row(
              children: [
                const Icon(
                  Icons.star_rounded,
                  size: 12,
                  color: StreamXColors.primaryBright,
                ),
                const SizedBox(width: 2),
                Text(
                  content.rating?.toStringAsFixed(2) ?? 'New',
                  style: StreamXTypography.labelSmall.copyWith(
                    color: StreamXColors.textMuted,
                  ),
                ),
              ],
            ),
            // IMDb aggregate rating, when resolvable. Renders nothing
            // otherwise, keeping the existing badge layout intact.
            ImdbRatingPill(
              contentId: content.id,
              title: content.title,
              year: content.releaseYear,
              compact: true,
            ),
          ],
        ),
      ),
    );
  }
}

class _PlaceholderTile extends StatelessWidget {
  const _PlaceholderTile({required this.initial});

  /// First letter of the title — keeps a failed/missing poster visibly
  /// branded instead of an anonymous grey rectangle.
  final String initial;

  @override
  Widget build(BuildContext context) {
    final String letter = initial.isNotEmpty ? initial.substring(0, 1) : '?';
    return Container(
      color: StreamXColors.surface,
      alignment: Alignment.center,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.movie_outlined,
            color: StreamXColors.surfaceContainerHigh,
          ),
          const SizedBox(height: StreamXSpacing.xs),
          Text(
            letter.toUpperCase(),
            style: StreamXTypography.headlineLarge.copyWith(
              color: StreamXColors.surfaceContainerHigh,
            ),
          ),
        ],
      ),
    );
  }
}
