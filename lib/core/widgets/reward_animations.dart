import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme/streamx_typography.dart';
import '../../core/feedback/feedback_service.dart';
import '../../core/feedback/feedback_settings.dart';
import '../../core/theme/motion.dart';

/// Coin balance that rolls from its old value to the new one when the
/// wallet changes, playing one soft `coinCount` tick when it goes up.
class AnimatedCoinCount extends ConsumerStatefulWidget {
  const AnimatedCoinCount({
    super.key,
    required this.value,
    this.color,
  });

  final int value;
  final Color? color;

  @override
  ConsumerState<AnimatedCoinCount> createState() => _AnimatedCoinCountState();
}

class _AnimatedCoinCountState extends ConsumerState<AnimatedCoinCount>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: StreamXMotion.reward,
  );

  late Animation<int> _count = IntTween(begin: 0, end: widget.value).animate(
    CurvedAnimation(parent: _controller, curve: StreamXMotion.enter),
  );

  @override
  void initState() {
    super.initState();
    _controller.forward();
  }

  @override
  void didUpdateWidget(AnimatedCoinCount oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value == widget.value) return;

    final bool increased = widget.value > oldWidget.value;
    final int begin = increased ? oldWidget.value : 0;
    _count = IntTween(begin: begin, end: widget.value).animate(
      CurvedAnimation(parent: _controller, curve: StreamXMotion.enter),
    );
    _controller
      ..reset()
      ..forward();

    if (increased) {
      // A single tick per increment (SfxService already rate-limits).
      ref.read(feedbackServiceProvider).trigger(FeedbackType.coinCount);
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

    return AnimatedBuilder(
      animation: _count,
      builder: (BuildContext context, Widget? child) {
        return Text(
          '${reduced ? widget.value : _count.value}',
          style: StreamXTypography.headlineMedium.copyWith(
            color: widget.color,
            fontWeight: FontWeight.w700,
          ),
        );
      },
    );
  }
}

/// Coins that fly from a source point to a destination (e.g. claim button
/// to balance), then call [onComplete]. Animated purely with transform +
/// opacity; rate-limited sound is handled by the caller.
class CoinFlyOverlay extends ConsumerStatefulWidget {
  const CoinFlyOverlay({
    super.key,
    required this.start,
    required this.end,
    required this.onComplete,
  });

  final Offset start;
  final Offset end;
  final VoidCallback onComplete;

  @override
  ConsumerState<CoinFlyOverlay> createState() => _CoinFlyOverlayState();
}

class _CoinFlyOverlayState extends ConsumerState<CoinFlyOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: StreamXMotion.reward,
  );

  @override
  void initState() {
    super.initState();
    _controller.addStatusListener((status) {
      if (status == AnimationStatus.completed) widget.onComplete();
    });
    _controller.forward();
  }

  static const int _coinCount = 5;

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
      WidgetsBinding.instance.addPostFrameCallback((_) => widget.onComplete());
      return const SizedBox.shrink();
    }

    return Stack(
      children: [
        for (int i = 0; i < _coinCount; i++)
          AnimatedBuilder(
            animation: _controller,
            builder: (context, _) {
              final double t = Curves.easeInOut.transform(
                ((_controller.value - i * 0.06) / (1 - 0.06 * 4)).clamp(0.0, 1.0),
              );
              final Offset pos = Offset.lerp(widget.start, widget.end, t)!;
              final double arc = 40 * (1 - (2 * t - 1) * (2 * t - 1));
              return Positioned(
                left: pos.dx,
                top: pos.dy - arc,
                child: Opacity(
                  opacity: 1 - t * t,
                  child: const Icon(
                    Icons.monetization_on_rounded,
                    color: Color(0xFFFFD166),
                    size: 18,
                  ),
                ),
              );
            },
          ),
      ],
    );
  }
}

/// A floating "+5 Coins" style label that drifts up and fades out.
class FloatingRewardText extends ConsumerStatefulWidget {
  const FloatingRewardText({
    super.key,
    required this.text,
    required this.color,
  });

  final String text;
  final Color color;

  @override
  ConsumerState<FloatingRewardText> createState() =>
      _FloatingRewardTextState();
}

class _FloatingRewardTextState extends ConsumerState<FloatingRewardText>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: StreamXMotion.reward,
  )..forward();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bool reduced = ref.watch(feedbackSettingsProvider).reduceAnimations ||
        MediaQuery.disableAnimationsOf(context);

    Widget label = Text(
      widget.text,
      style: StreamXTypography.labelLarge.copyWith(
        color: widget.color,
        fontWeight: FontWeight.w800,
      ),
    );

    if (reduced) return label;

    return FadeTransition(
      opacity: CurvedAnimation(parent: _controller, curve: StreamXMotion.exit),
      child: SlideTransition(
        position: Tween<Offset>(
          begin: Offset.zero,
          end: const Offset(0, -0.6),
        ).animate(CurvedAnimation(parent: _controller, curve: StreamXMotion.enter)),
        child: label,
      ),
    );
  }
}
