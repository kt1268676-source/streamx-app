import 'package:flutter/material.dart';

import '../core/constants/app_constants.dart';
import '../core/theme/motion.dart';
import '../core/widgets/app_motion_helpers.dart';
import '../core/widgets/state_views.dart';
import '../core/widgets/streamx_card.dart';
import '../core/widgets/streamx_skeleton.dart';
import '../models/content_item.dart';
import 'media_card.dart';

/// Horizontal shelf: Stitch section header + responsive scrollable
/// poster cards.
///
/// Handles the loading / error / empty AsyncValue states itself so every
/// screen using it gets consistent state handling for free. Card width
/// scales with the viewport (shared logic with the skeleton row) so the
/// loading → loaded transition is seamless.
class ContentRow extends StatelessWidget {
  const ContentRow({
    super.key,
    required this.title,
    required this.subtitle,
    required this.items,
    this.isLoading = false,
    this.error,
    this.onRetry,
    this.height = 300,
  });

  final String title;
  final String subtitle;
  final List<ContentItem> items;
  final bool isLoading;
  final Object? error;
  final VoidCallback? onRetry;
  final double height;

  double _rowHeight(double cardWidth) {
    // Poster (3:2) plus the year/title/rating meta block below it.
    final double needed = cardWidth * 1.5 + 50;
    return needed > height ? needed : height;
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: StreamXSpacing.screenMargin,
          ),
          child: StreamXSectionHeader(title: title, subtitle: subtitle),
        ),
        const SizedBox(height: StreamXSpacing.sm),
        if (isLoading)
          const PosterSkeletonRow()
        else if (error != null)
          SizedBox(
            height: height,
            child: ErrorView(
              title: 'Could not load this row',
              subtitle: describeError(error),
              onRetry: onRetry,
            ),
          )
        else if (items.isEmpty)
          SizedBox(
            height: height,
            child: EmptyView(
              title: 'Nothing here yet',
              subtitle: 'Catalog items will appear here once published.',
            ),
          )
        else
          LayoutBuilder(
            builder: (BuildContext context, BoxConstraints constraints) {
              final double cardWidth = streamxShelfCardWidth(constraints);
              return SizedBox(
                height: _rowHeight(cardWidth),
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(
                    horizontal: StreamXSpacing.screenMargin,
                  ),
                  itemCount: items.length,
                  separatorBuilder: (_, _) =>
                      const SizedBox(width: StreamXSpacing.sm),
                  itemBuilder: (_, int index) => StreamXReveal(
                    // Stagger only the first few cards; later ones should
                    // not wait seconds for their entrance.
                    delay: StreamXMotion.stagger *
                        (index < 8 ? index : 8),
                    child: MediaCard(
                      content: items[index],
                      width: cardWidth,
                    ),
                  ),
                ),
              );
            },
          ),
      ],
    );
  }
}
