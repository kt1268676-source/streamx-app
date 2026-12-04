import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../app/theme/streamx_colors.dart';
import '../../app/theme/streamx_typography.dart';
import '../constants/app_constants.dart';

enum StreamXBadgeStyle { cyan, violet }

/// Micro-pill badge ("SUB", "DUB", "4K", "EP 24") per the Stitch spec:
/// label-sm with wide tracking, tinted fill, crisp lettering.
class StreamXBadge extends StatelessWidget {
  const StreamXBadge({
    super.key,
    required this.text,
    this.style = StreamXBadgeStyle.cyan,
    this.filled = false,
  });

  final String text;
  final StreamXBadgeStyle style;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final Color fill;
    final Color textColor;
    final Color? borderColor;

    switch ((style, filled)) {
      case (StreamXBadgeStyle.cyan, false):
        fill = StreamXColors.badgeCodeFill;
        textColor = StreamXColors.primaryBright;
        borderColor = StreamXColors.primary;
      case (StreamXBadgeStyle.violet, false):
        fill = const Color(0x268B5CF6);
        textColor = const Color(0xFFC4ABFF);
        borderColor = StreamXColors.violet;
      case (_, true):
        fill = style == StreamXBadgeStyle.cyan
            ? StreamXColors.primary
            : StreamXColors.violet;
        textColor = style == StreamXBadgeStyle.cyan
            ? StreamXColors.onPrimary
            : StreamXColors.onViolet;
        borderColor = null;
    }

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 8,
        vertical: 3,
      ),
      decoration: BoxDecoration(
        color: fill,
        borderRadius: const BorderRadius.all(
          Radius.circular(StreamXRadius.pill),
        ),
        border: borderColor == null
            ? null
            : Border.all(color: borderColor),
      ),
      child: Text(
        text,
        style: StreamXTypography.labelSmall.copyWith(color: textColor),
      ),
    );
  }
}

/// Selectable filter chip from the Stitch feed design.
///
/// Unselected: translucent dark glass with muted text. Selected: solid violet
/// with white text.
class StreamXFilterChip extends StatelessWidget {
  const StreamXFilterChip({
    super.key,
    required this.label,
    required this.selected,
    this.onSelected,
    this.avatarUrl,
  });

  final String label;
  final bool selected;
  final ValueChanged<bool>? onSelected;
  final String? avatarUrl;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: Ink(
        decoration: BoxDecoration(
          color: selected
              ? StreamXColors.violet
              : StreamXColors.glassSurfaceHigh,
          borderRadius: const BorderRadius.all(
            Radius.circular(StreamXRadius.pill),
          ),
          border: Border.all(
            color: selected
                ? StreamXColors.violet
                : StreamXColors.glassBorder,
          ),
        ),
        child: InkWell(
          borderRadius: const BorderRadius.all(
            Radius.circular(StreamXRadius.pill),
          ),
          splashColor: const Color(0x2606B6D4),
          onTap: onSelected != null ? () => onSelected!(!selected) : null,
          child: Container(
            padding: const EdgeInsets.symmetric(
              horizontal: StreamXSpacing.md,
              vertical: 8,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (avatarUrl != null && avatarUrl!.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: CachedNetworkImage(
                        imageUrl: avatarUrl!,
                        width: 24,
                        height: 24,
                        fit: BoxFit.cover,
                        errorWidget: (_, _, _) => const SizedBox(
                          width: 24,
                          height: 24,
                        ),
                      ),
                    ),
                  ),
                Text(
                  label,
                  style: StreamXTypography.labelMedium.copyWith(
                    color: selected
                        ? StreamXColors.onViolet
                        : StreamXColors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
