import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../feedback/feedback_settings.dart';
import '../theme/motion.dart';

/// One-shot entrance animation for a shelf item: fade + small slide-up,
/// staggered by [delay]. Used by [ContentRow] so every home rail animates
/// in without each screen reimplementing it.
///
/// Respects the "Reduce animations" setting and the platform accessibility
/// flag — reduced motion renders the child immediately.
class StreamXReveal extends ConsumerStatefulWidget {
  const StreamXReveal({
    super.key,
    required this.child,
    this.delay = Duration.zero,
  });

  final Widget child;
  final Duration delay;

  @override
  ConsumerState<StreamXReveal> createState() => _StreamXRevealState();
}

class _StreamXRevealState extends ConsumerState<StreamXReveal>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: StreamXMotion.reveal,
  );

  late final Animation<double> _fade = CurvedAnimation(
    parent: _controller,
    curve: StreamXMotion.enter,
  );

  late final Animation<Offset> _slide = Tween<Offset>(
    begin: const Offset(0, 0.08),
    end: Offset.zero,
  ).animate(_fade);

  @override
  void initState() {
    super.initState();
    Future<void>.delayed(widget.delay, () {
      if (mounted) _controller.forward();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bool reduceAnimations =
        ref.watch(feedbackSettingsProvider).reduceAnimations ||
            MediaQuery.disableAnimationsOf(context);
    if (reduceAnimations) return widget.child;

    return FadeTransition(
      opacity: _fade,
      child: SlideTransition(position: _slide, child: widget.child),
    );
  }
}
