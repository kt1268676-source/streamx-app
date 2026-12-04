import 'package:flutter/material.dart';

import '../../app/theme/streamx_colors.dart';
import '../../app/theme/streamx_typography.dart';
import '../constants/app_constants.dart';

/// Glassmorphic media card base for StreamX.
///
/// Base: `#12111A` surface with a 1px structural border. When [highlight]
/// is true the card uses the Level-2 surface (`#181622`) and the cyan
/// active border, per the Stitch active-card state.
class StreamXCard extends StatelessWidget {
  const StreamXCard({
    super.key,
    required this.child,
    this.onTap,
    this.padding,
    this.highlight = false,
  });

  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry? padding;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: Ink(
        decoration: BoxDecoration(
          color: highlight
              ? StreamXColors.surfaceHigh
              : StreamXColors.surface,
          borderRadius: const BorderRadius.all(
            Radius.circular(StreamXRadius.card),
          ),
          border: Border.all(
            color: highlight
                ? StreamXColors.activeBorder
                : StreamXColors.glassBorder,
          ),
          boxShadow: highlight ? const [BoxShadow(color: Color(0x99000000), offset: Offset(0, 12), blurRadius: 32, spreadRadius: -8)] : null,
        ),
        child: InkWell(
          borderRadius: const BorderRadius.all(
            Radius.circular(StreamXRadius.card),
          ),
          splashColor: const Color(0x2606B6D4),
          onTap: onTap,
          child: Padding(
            padding: padding ??
                const EdgeInsets.symmetric(
                  horizontal: StreamXSpacing.md,
                  vertical: StreamXSpacing.md,
                ),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// Section header matching the Stitch feed headers ("Trending Now"/"See All").
class StreamXSectionHeader extends StatelessWidget {
  const StreamXSectionHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.actionLabel,
    this.onAction,
  });

  final String title;
  final String? subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: StreamXTypography.headlineSmall.copyWith(
                  color: StreamXColors.onSurface,
                ),
              ),
              if (subtitle != null) ...[
                const SizedBox(height: 2),
                Text(
                  subtitle!,
                  style: StreamXTypography.bodySmall.copyWith(
                    color: StreamXColors.textMuted,
                  ),
                ),
              ],
            ],
          ),
        ),
        if (actionLabel != null)
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onAction,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: StreamXSpacing.sm,
                vertical: StreamXSpacing.xs,
              ),
              child: Row(
                children: [
                  Text(
                    actionLabel!,
                    style: StreamXTypography.labelMedium.copyWith(
                      color: StreamXColors.primaryBright,
                    ),
                  ),
                  const SizedBox(width: 2),
                  const Icon(
                    Icons.chevron_right,
                    size: 14,
                    color: StreamXColors.primaryBright,
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// Lightweight section header (avoids importing the full widgets barrel).
class StreamXSectionHeaderMini extends StatelessWidget {
  const StreamXSectionHeaderMini({
    super.key,
    required this.title,
    required this.subtitle,
  });

  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: StreamXTypography.headlineSmall.copyWith(
            color: StreamXColors.onSurface,
          ),
        ),
        Text(
          subtitle,
          style: StreamXTypography.bodySmall.copyWith(
            color: StreamXColors.textMuted,
          ),
        ),
      ],
    );
  }
}
