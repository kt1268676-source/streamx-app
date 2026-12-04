import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/streamx_colors.dart';
import '../../../app/theme/streamx_typography.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/feedback/feedback_settings.dart';
import '../../../core/theme/motion.dart';

/// v5.7 Motion + SFX layer — manga reader motion primitives:
///  - page turn slide transition paired with the `pageTurn` SFX
///  - auto-fading toolbar
///  - next-chapter card that slides up when a chapter ends
class MangaPageTurn extends ConsumerStatefulWidget {
  const MangaPageTurn({
    super.key,
    required this.pageKey,
    required this.forward,
    required this.child,
  });

  /// Changes whenever the visible page/chapter changes, driving the
  /// slide transition.
  final Object pageKey;
  final bool forward;
  final Widget child;

  @override
  ConsumerState<MangaPageTurn> createState() => _MangaPageTurnState();
}

class _MangaPageTurnState extends ConsumerState<MangaPageTurn>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: StreamXMotion.pageTransition,
  );

  @override
  void didUpdateWidget(MangaPageTurn oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.pageKey != widget.pageKey) {
      _controller.forward(from: 0);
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
    if (reduced) return widget.child;

    final Offset begin = widget.forward
        ? const Offset(0.12, 0)
        : const Offset(-0.12, 0);
    return ClipRect(
      child: SlideTransition(
        position: Tween<Offset>(begin: begin, end: Offset.zero).animate(
          CurvedAnimation(parent: _controller, curve: StreamXMotion.transition),
        ),
        child: FadeTransition(
          opacity: Tween<double>(begin: 0.6, end: 1).animate(_controller),
          child: widget.child,
        ),
      ),
    );
  }
}

/// Toolbar that fades with the reader chrome (transform/opacity only).
class MangaChromeFade extends ConsumerWidget {
  const MangaChromeFade({
    super.key,
    required this.visible,
    required this.child,
  });

  final bool visible;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bool reduced = ref.watch(feedbackSettingsProvider).reduceAnimations ||
        MediaQuery.disableAnimationsOf(context);
    final Widget content = AnimatedOpacity(
      opacity: visible ? 1 : 0,
      duration: reduced ? Duration.zero : StreamXMotion.tabSwitch,
      curve: StreamXMotion.enter,
      child: child,
    );
    return IgnorePointer(ignoring: !visible, child: content);
  }
}

/// "Next chapter" card that slides up from the bottom edge.
class NextChapterCard extends ConsumerStatefulWidget {
  const NextChapterCard({
    super.key,
    required this.label,
    required this.onTap,
  });

  final String label;
  final VoidCallback onTap;

  @override
  ConsumerState<NextChapterCard> createState() => _NextChapterCardState();
}

class _NextChapterCardState extends ConsumerState<NextChapterCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: StreamXMotion.sheetEnter,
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

    final Widget card = GestureDetector(
      onTap: widget.onTap,
      child: Container(
        margin: const EdgeInsets.all(StreamXSpacing.lg),
        padding: const EdgeInsets.all(StreamXSpacing.md),
        decoration: BoxDecoration(
          color: StreamXColors.surface,
          borderRadius: BorderRadius.all(
            Radius.circular(StreamXRadius.card),
          ),
          border: Border.all(color: StreamXColors.activeBorder),
        ),
        child: Row(
          children: [
            const Icon(
              Icons.auto_stories_rounded,
              color: StreamXColors.primaryBright,
            ),
            const SizedBox(width: StreamXSpacing.md),
            Expanded(
              child: Text(
                widget.label,
                style: StreamXTypography.titleMedium.copyWith(
                  color: StreamXColors.onSurface,
                ),
              ),
            ),
            const Icon(Icons.arrow_forward_rounded),
          ],
        ),
      ),
    );

    if (reduced) return card;

    return SlideTransition(
      position: Tween<Offset>(begin: const Offset(0, 1), end: Offset.zero)
          .animate(
            CurvedAnimation(parent: _controller, curve: StreamXMotion.enter),
          ),
      child: card,
    );
  }
}
