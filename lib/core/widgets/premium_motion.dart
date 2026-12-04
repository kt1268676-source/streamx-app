import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme/streamx_colors.dart';
import '../constants/app_constants.dart';
import '../feedback/feedback_settings.dart';
import '../theme/motion.dart';

/// v5.7 Motion + SFX layer — Premium screen motion primitives, built with
/// the Flutter SDK only (no Lottie package). Each widget respects the
/// reduce-animations setting and MediaQuery.disableAnimations.

/// Slowly floating crown with a soft gold glow — the idle "premium" accent.
class CrownFloat extends ConsumerStatefulWidget {
  const CrownFloat({super.key, required this.size, this.child});

  final double size;
  final Widget? child;

  @override
  ConsumerState<CrownFloat> createState() => _CrownFloatState();
}

class _CrownFloatState extends ConsumerState<CrownFloat>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  );

  late final Widget _content;

  @override
  void initState() {
    super.initState();
    _content = Container(
      width: widget.size,
      height: widget.size,
      decoration: const BoxDecoration(
        gradient: StreamXColors.primaryGradient,
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: Color(0x80FFD166),
            blurRadius: 24,
            spreadRadius: -4,
          ),
        ],
      ),
      alignment: Alignment.center,
      child: widget.child ??
          const Icon(
            Icons.workspace_premium_rounded,
            color: StreamXColors.onPrimary,
            size: 28,
          ),
    );
    final bool reduced = ref.read(feedbackSettingsProvider).reduceAnimations;
    if (!reduced) {
      _controller.repeat(reverse: true);
    }
  }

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
      if (_controller.isAnimating) _controller.stop();
      return _content;
    }
    if (!_controller.isAnimating) _controller.repeat(reverse: true);

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final double dy =
            (Curves.easeInOut.transform(_controller.value) - 0.5) * 8;
        return Transform.translate(
          offset: Offset(0, dy),
          child: child,
        );
      },
      child: _content,
    );
  }
}

/// Gold shimmer sweep over plan cards. Uses the shared [StreamXShimmer]-
/// style gradient transform but tuned to a warm premium palette.
class GoldShimmer extends ConsumerStatefulWidget {
  const GoldShimmer({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<GoldShimmer> createState() => _GoldShimmerState();
}

class _GoldShimmerState extends ConsumerState<GoldShimmer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2200),
  );

  @override
  void initState() {
    super.initState();
    final bool reduced = ref.read(feedbackSettingsProvider).reduceAnimations;
    if (!reduced) {
      _controller.repeat();
    }
  }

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
      if (_controller.isAnimating) _controller.stop();
      return widget.child;
    }
    if (!_controller.isAnimating) _controller.repeat();

    return AnimatedBuilder(
      animation: _controller,
      child: widget.child,
      builder: (context, child) {
        return ShaderMask(
          blendMode: BlendMode.srcATop,
          shaderCallback: (Rect bounds) {
            return LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: const [
                Color(0x00FFD166),
                Color(0x80FFD166),
                Color(0x00FFD166),
              ],
              stops: const [0.35, 0.5, 0.65],
              transform:
                  _GoldSlide(slidePercent: _controller.value),
            ).createShader(bounds);
          },
          child: child,
        );
      },
    );
  }
}

class _GoldSlide extends GradientTransform {
  const _GoldSlide({required this.slidePercent});

  final double slidePercent;

  @override
  Matrix4? transform(Rect bounds, {TextDirection? textDirection}) {
    if (!bounds.width.isFinite) return null;
    final double dx = bounds.width * 2 * (slidePercent - 0.5);
    return Matrix4.translationValues(dx, 0, 0);
  }
}

/// "Premium Activated" badge that pops in and holds — shown after a
/// successful redemption.
class PremiumActivatedBadge extends ConsumerStatefulWidget {
  const PremiumActivatedBadge({super.key, required this.label});

  final String label;

  @override
  ConsumerState<PremiumActivatedBadge> createState() =>
      _PremiumActivatedBadgeState();
}

class _PremiumActivatedBadgeState extends ConsumerState<PremiumActivatedBadge>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: StreamXMotion.reward,
  )..forward();

  late final Widget _badge;

  @override
  void initState() {
    super.initState();
    _badge = Container(
      padding:
          const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFFF5C451), Color(0xFFFFD166)],
        ),
        borderRadius: BorderRadius.all(
          Radius.circular(StreamXRadius.pill),
        ),
      ),
      child: Text(
        widget.label,
        style: const TextStyle(
          color: Color(0xFF1A1204),
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bool reduced = ref.watch(feedbackSettingsProvider).reduceAnimations ||
        MediaQuery.disableAnimationsOf(context);

    if (reduced) return _badge;

    return ScaleTransition(
      scale: Tween<double>(begin: 0.6, end: 1.0).animate(
        CurvedAnimation(parent: _controller, curve: StreamXMotion.tapPop),
      ),
      child: FadeTransition(
        opacity: CurvedAnimation(parent: _controller, curve: StreamXMotion.enter),
        child: _badge,
      ),
    );
  }
}

/// Confetti burst for reward/premium celebrations: a small grid of dots
/// that fly outward and fade. Purely transform + opacity, no rebuilds.
class CelebrationBurst extends ConsumerStatefulWidget {
  const CelebrationBurst({super.key, required this.playing});

  final bool playing;

  @override
  ConsumerState<CelebrationBurst> createState() => _CelebrationBurstState();
}

class _CelebrationBurstState extends ConsumerState<CelebrationBurst>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  @override
  void didUpdateWidget(CelebrationBurst oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.playing && !oldWidget.playing) {
      _controller
        ..reset()
        ..forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bool reduced = ref.watch(feedbackSettingsProvider).reduceAnimations ||
        MediaQuery.disableAnimationsOf(context);
    if (reduced || !widget.playing) return const SizedBox.shrink();

    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          return CustomPaint(
            painter: _ConfettiPainter(progress: _controller.value),
            size: Size.infinite,
          );
        },
      ),
    );
  }
}

class _ConfettiPainter extends CustomPainter {
  const _ConfettiPainter({required this.progress});

  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final Offset center = Offset(size.width / 2, size.height / 2);
    final double travelled =
        size.shortestSide * 0.42 * Curves.easeOutCubic.transform(progress);
    final Paint paint = Paint()..style = PaintingStyle.fill;

    for (int i = 0; i < 18; i++) {
      final double angle = (i / 18) * 6.283185307179586;
      final double distance = travelled * (0.6 + (i % 5) * 0.1);
      final Offset point = center + Offset(
          distance * math.cos(angle),
          distance * math.sin(angle) - travelled * 0.15,
        );
      paint.color = Color.fromARGB(
        (255 * (1 - progress)).round(),
        255,
        209 - (i * 7) % 90,
        102 + (i * 11) % 80,
      );
      canvas.drawCircle(point, 3.5, paint);
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter oldDelegate) =>
      oldDelegate.progress != progress;
}