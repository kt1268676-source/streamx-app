import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../app/router/streamx_router.dart';
import '../app/theme/streamx_colors.dart';
import '../app/theme/streamx_typography.dart';
import '../core/constants/app_constants.dart';
import '../core/widgets/streamx_chips.dart';
import '../core/widgets/streamx_buttons.dart';
import '../models/content_item.dart';
import 'imdb_rating_pill.dart';

/// Hero banner for the Home screen: full-bleed artwork with gradient
/// scrim, metadata badges and the primary Watch Now action.
class FeaturedBanner extends StatelessWidget {
  const FeaturedBanner({super.key, required this.content, this.onPlay});

  final ContentItem content;
  final VoidCallback? onPlay;

  String? get _artwork => content.bannerUrl ?? content.posterUrl;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: StreamXSpacing.screenMargin,
      ),
      child: ClipRRect(
        borderRadius: const BorderRadius.all(
          Radius.circular(StreamXRadius.card),
        ),
        child: SizedBox(
          height: 260,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (_artwork != null)
                CachedNetworkImage(
                  imageUrl: _artwork!,
                  fit: BoxFit.cover,
                  errorWidget: (_, _, _) => const _BannerFallback(),
                  placeholder: (_, _) => const _BannerFallback(),
                )
              else
                const _BannerFallback(),
              // Stitch vignette: deep obsidian anchor at the bottom that
              // melts into transparent over the artwork's midsection.
              const Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.bottomCenter,
                      end: Alignment(0, -0.2),
                      colors: [
                        Color(0xF50A0A10),
                        Color(0xB80A0A10),
                        Colors.transparent,
                      ],
                      stops: [0.0, 0.38, 0.85],
                    ),
                  ),
                ),
              ),
              // Structural glass rim per the Stitch active-card state.
              const Positioned.fill(
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.all(
                        Radius.circular(StreamXRadius.card),
                      ),
                      border: Border.fromBorderSide(
                        BorderSide(color: StreamXColors.glassBorder),
                      ),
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
                        StreamXBadge(
                          text: content.type.name.toUpperCase(),
                          filled: true,
                        ),
                        const SizedBox(width: StreamXSpacing.sm),
                        if (content.isVip)
                          const StreamXBadge(
                            text: 'VIP 4K',
                            style: StreamXBadgeStyle.violet,
                            filled: true,
                          ),
                        const Spacer(),
                        // Rating in a glass pill (Stitch metadata chips).
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: StreamXSpacing.sm,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: StreamXColors.glassSurface,
                            borderRadius:
                                const BorderRadius.all(Radius.circular(999)),
                            border: Border.fromBorderSide(
                              const BorderSide(
                                color: StreamXColors.glassBorder,
                              ),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.star_rounded,
                                size: 14,
                                color: StreamXColors.primaryBright,
                              ),
                              const SizedBox(width: 3),
                              Text(
                                content.rating?.toStringAsFixed(1) ?? '—',
                                style: StreamXTypography.labelMedium.copyWith(
                                  color: StreamXColors.onSurface,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: StreamXSpacing.sm),
                        ImdbRatingPill(
                          contentId: content.id,
                          title: content.title,
                          year: content.releaseYear,
                          compact: true,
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
                      ),
                    ),
                    const SizedBox(height: StreamXSpacing.md),
                    StreamXPrimaryButton(
                      label: content.type == ContentType.movie
                          ? 'Watch Now'
                          : 'Details & Episodes',
                      icon: content.type == ContentType.movie
                          ? Icons.play_arrow_rounded
                          : Icons.info_outline_rounded,
                      height: 48,
                      expand: true,
                      onPressed: () {
                        if (content.type == ContentType.movie) {
                          StreamXRouter.goWatch(context, content.id);
                        } else {
                          context.push(StreamXRouter.detailsRoute(content.id));
                        }
                      },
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

class _BannerFallback extends StatelessWidget {
  const _BannerFallback();

  @override
  Widget build(BuildContext context) {
    return Container(
      color: StreamXColors.surface,
      alignment: Alignment.center,
      padding: const EdgeInsets.all(StreamXSpacing.lg),
      child: const Icon(
        Icons.image_outlined,
        size: 40,
        color: StreamXColors.surfaceContainerHigh,
      ),
    );
  }
}
