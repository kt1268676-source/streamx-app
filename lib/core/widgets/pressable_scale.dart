import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../feedback/feedback_service.dart';
import '../feedback/feedback_settings.dart';
import '../theme/motion.dart';

/// v5.7 Motion + SFX + Haptics layer — reusable pressable wrapper that scales
/// down to 0.96 on tap, plays the tap SFX and triggers the configured haptic.
class PressableScale extends ConsumerStatefulWidget {
  const PressableScale({
    super.key,
    required this.child,
    required this.onTap,
    this.feedbackType = FeedbackType.tap,
    this.scaleDown = 0.96,
  });

  final Widget child;

  /// Null disables the interaction (disabled buttons pass null).
  final VoidCallback? onTap;
  final FeedbackType feedbackType;
  final double scaleDown;

  @override
  ConsumerState<PressableScale> createState() => _PressableScaleState();
}

class _PressableScaleState extends ConsumerState<PressableScale>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: StreamXMotion.tap,
    lowerBound: 0.0,
    upperBound: 1.0,
  );

  late final Animation<double> _scaleAnimation = Tween<double>(
    begin: 1.0,
    end: widget.scaleDown,
  ).animate(
    CurvedAnimation(parent: _controller, curve: StreamXMotion.enter),
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onTapDown(TapDownDetails details) {
    _controller.forward();
  }

  void _onTapUp(TapUpDetails details) {
    _controller.reverse();
  }

  void _onTapCancel() {
    _controller.reverse();
  }

  void _handleTap() {
    if (widget.onTap == null) return;
    ref.read(feedbackServiceProvider).trigger(widget.feedbackType);
    widget.onTap!();
  }

  @override
  Widget build(BuildContext context) {
    final bool reduced = ref.watch(feedbackSettingsProvider).reduceAnimations ||
        MediaQuery.disableAnimationsOf(context);

    return GestureDetector(
      onTapDown: widget.onTap == null || reduced ? null : _onTapDown,
      onTapUp: widget.onTap == null || reduced ? null : _onTapUp,
      onTapCancel: widget.onTap == null || reduced ? null : _onTapCancel,
      onTap: _handleTap,
      child: reduced
          ? widget.child
          : ScaleTransition(
              scale: _scaleAnimation,
              child: widget.child,
            ),
    );
  }
}
