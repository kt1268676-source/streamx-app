import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme/streamx_colors.dart';
import '../constants/app_constants.dart';
import '../feedback/feedback_settings.dart';

/// Phase 14 — Stitch-style shimmer skeleton loaders.
///
/// Placeholder shapes that pulse with a soft cyan-tinted highlight sweep
/// while shelves and banners load, matching the KuroStream design's
/// "content loading" treatment. Pure presentation — no state, no timers
/// beyond a disposed animation controller, so widget tests stay clean.

/// Responsive poster-card width for horizontal shelves, derived from the
/// available width. Shared by shelves and their skeletons so loading and
/// loaded states never jump in size.
double streamxShelfCardWidth(BoxConstraints constraints) {
  final double width = constraints.maxWidth;
  if (width < 360) {
    return 124;
  } else if (width < 600) {
    return 136;
  } else if (width < 900) {
    return 154;
  }
  return 176;
}

/// Base shimmer surface: a rounded skeleton shape with the Level-1
/// glass styling the sweep highlight animates over.
class StreamXSkeletonBox extends StatelessWidget {
  const StreamXSkeletonBox({
    super.key,
    this.width,
    this.height,
    this.borderRadius = const BorderRadius.all(
      Radius.circular(StreamXRadius.md),
    ),
  });

  final double? width;
  final double? height;
  final BorderRadius borderRadius;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: StreamXColors.surfaceHigh,
        borderRadius: borderRadius,
        border: Border.fromBorderSide(
          const BorderSide(color: StreamXColors.glassBorder),
        ),
      ),
    );
  }
}

/// Repeating diagonal highlight sweep (Shader Mask) over skeleton shapes.
class StreamXShimmer extends ConsumerStatefulWidget {
  const StreamXShimmer({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<StreamXShimmer> createState() => _StreamXShimmerState();
}

class _StreamXShimmerState extends ConsumerState<StreamXShimmer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bool reduced = ref.watch(feedbackSettingsProvider).reduceAnimations ||
        MediaQuery.disableAnimationsOf(context);
    if (reduced) {
      // Non-essential shimmer is disabled — stop the repeating controller
      // to avoid needless repaint frames on 2GB devices.
      if (_controller.isAnimating) _controller.stop();
      return widget.child;
    }
    if (!_controller.isAnimating) _controller.repeat();

    return AnimatedBuilder(
      animation: _controller,
      child: widget.child,
      builder: (BuildContext context, Widget? child) {
        return ShaderMask(
          blendMode: BlendMode.srcATop,
          shaderCallback: (Rect bounds) {
            return LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: const [
                StreamXColors.surfaceHigh,
                StreamXColors.surfaceContainerHighest,
                StreamXColors.surfaceHigh,
              ],
              stops: const [0.4, 0.55, 0.7],
              transform: _SlideGradientTransform(
                slidePercent: _controller.value,
              ),
            ).createShader(bounds);
          },
          child: child,
        );
      },
    );
  }
}

/// Slides the highlight band across the gradient bounds.
class _SlideGradientTransform extends GradientTransform {
  const _SlideGradientTransform({required this.slidePercent});

  final double slidePercent;

  @override
  Matrix4? transform(Rect bounds, {TextDirection? textDirection}) {
    // Unbounded shader bounds make dx infinite and the layer logs
    // "invalid matrix".
    if (!bounds.width.isFinite) return null;
    final double dx = bounds.width * 2 * (slidePercent - 0.5);
    return Matrix4.translationValues(dx, 0, 0);
  }
}

/// One placeholder poster tile (3:2 portrait, radius `md`).
class PosterSkeleton extends StatelessWidget {
  const PosterSkeleton({super.key, this.width = 132});

  final double width;

  @override
  Widget build(BuildContext context) {
    final double height = width * 3 / 2;
    return StreamXShimmer(
      child: StreamXSkeletonBox(
        width: width,
        height: height,
      ),
    );
  }
}

/// Horizontal shelf skeleton: poster placeholders at the shared
/// responsive width, matching `ContentRow`'s loaded layout.
class PosterSkeletonRow extends StatelessWidget {
  const PosterSkeletonRow({super.key, this.minHeight = 300});

  final double minHeight;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: StreamXSpacing.screenMargin,
      ),
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          final double cardWidth = streamxShelfCardWidth(constraints);
          final double rowHeight = cardWidth * 1.5 + 50;
          return SizedBox(
            height: rowHeight < minHeight ? minHeight : rowHeight,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              physics: const NeverScrollableScrollPhysics(),
              padding: EdgeInsets.zero,
              itemCount: 4,
              separatorBuilder: (_, _) =>
                  const SizedBox(width: StreamXSpacing.sm),
              itemBuilder: (_, _) => PosterSkeleton(width: cardWidth),
            ),
          );
        },
      ),
    );
  }
}

/// Hero banner skeleton: full-width glass panel with the shimmer sweep.
class BannerSkeleton extends StatelessWidget {
  const BannerSkeleton({super.key, this.height = 260});

  final double height;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: StreamXSpacing.screenMargin,
      ),
      child: StreamXShimmer(
        child: StreamXSkeletonBox(
          height: height,
          borderRadius: const BorderRadius.all(
            Radius.circular(StreamXRadius.card),
          ),
        ),
      ),
    );
  }
}
