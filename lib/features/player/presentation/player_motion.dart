import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:video_player/video_player.dart';

import '../../../app/theme/streamx_colors.dart';
import '../../../app/theme/streamx_typography.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/feedback/feedback_service.dart';
import '../../../core/feedback/feedback_settings.dart';
import '../../../core/theme/motion.dart';

/// v5.7 Motion + SFX layer — Chewie overlay that adds StreamX motion on top
/// of the platform decoder: auto-fading controls, double-tap skip ripple,
/// and a morphing play/pause button with tiny tick sounds.
///
/// All audio goes through [FeedbackService]; SfxService mutes everything
/// except the player-safe events while this screen is active.
class PlayerMotionOverlay extends ConsumerStatefulWidget {
  const PlayerMotionOverlay({
    super.key,
    required this.controller,
    required this.child,
  });

  final VideoPlayerController controller;
  final Widget child;

  @override
  ConsumerState<PlayerMotionOverlay> createState() =>
      _PlayerMotionOverlayState();
}

class _PlayerMotionOverlayState extends ConsumerState<PlayerMotionOverlay>
    with SingleTickerProviderStateMixin {
  bool _controlsVisible = true;
  bool _locked = false;
  Timer? _hideTimer;

  /// Ripple shown after a double-tap skip.
  Offset? _ripple;
  bool _rippleForward = false;

  late final AnimationController _morph = AnimationController(
    vsync: this,
    duration: StreamXMotion.toggle,
  );
  late final AnimationController _rippleController = AnimationController(
    vsync: this,
    duration: StreamXMotion.reward,
  );

  @override
  void initState() {
    super.initState();
    _syncMorph();
    widget.controller.addListener(_onVideoUpdate);
    _armHideTimer();
  }

  @override
  void didUpdateWidget(PlayerMotionOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onVideoUpdate);
      widget.controller.addListener(_onVideoUpdate);
    }
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    widget.controller.removeListener(_onVideoUpdate);
    _morph.dispose();
    _rippleController.dispose();
    super.dispose();
  }

  void _onVideoUpdate() => _syncMorph();

  void _syncMorph() {
    final bool playing = widget.controller.value.isPlaying;
    if (playing && _morph.value != 1) {
      _morph.forward();
    } else if (!playing && _morph.value != 0) {
      _morph.reverse();
    }
  }

  void _armHideTimer() {
    _hideTimer?.cancel();
    if (!_controlsVisible) return;
    _hideTimer = Timer(const Duration(seconds: 3), () {
      if (!mounted) return;
      setState(() => _controlsVisible = false);
    });
  }

  void _revealControls() {
    if (!mounted) return;
    setState(() => _controlsVisible = true);
    _armHideTimer();
  }

  void _skipBy(double seconds, TapDownDetails details) {
    final VideoPlayerValue value = widget.controller.value;
    final Duration target = value.position + Duration(seconds: seconds.round());
    final Duration clamped = target < Duration.zero
        ? Duration.zero
        : (target > value.duration ? value.duration : target);
    widget.controller.seekTo(clamped);

    setState(() {
      _ripple = details.localPosition;
      _rippleForward = seconds > 0;
    });
    _rippleController
      ..reset()
      ..forward();
    _revealControls();
  }

  Future<void> _toggleLock() async {
    await ref.read(feedbackServiceProvider).trigger(FeedbackType.tap);
    setState(() => _locked = !_locked);
    _revealControls();
  }

  @override
  Widget build(BuildContext context) {
    final bool reduced = ref.watch(feedbackSettingsProvider).reduceAnimations ||
        MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.orientationOf(context) == Orientation.landscape;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _locked ? null : _revealControls,
      onDoubleTapDown: _locked ? null : (details) {
        final double width = context.size?.width ?? 0;
        _skipBy(details.localPosition.dx < width / 2 ? -10 : 10, details);
      },
      child: Stack(
        fit: StackFit.expand,
        children: [
          widget.child,
          if (_ripple != null && !reduced)
            AnimatedBuilder(
              animation: _rippleController,
              builder: (context, _) {
                final double t = Curves.easeOutCubic.transform(
                  _rippleController.value,
                );
                return Positioned(
                  left: _ripple!.dx - 36,
                  top: _ripple!.dy - 36,
                  child: Opacity(
                    opacity: (1 - t) * 0.7,
                    child: Container(
                      width: 72 + t * 64,
                      height: 72 + t * 64,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: StreamXColors.primaryBright,
                          width: 2,
                        ),
                      ),
                      child: Center(
                        child: Icon(
                          _rippleForward
                              ? Icons.forward_10_rounded
                              : Icons.replay_10_rounded,
                          color: StreamXColors.primaryBright,
                          size: 22,
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          // Controls fade in/out; landscape mutes them entirely per rules.
          if (!reduced)
            AnimatedOpacity(
              opacity: _controlsVisible ? 1 : 0,
              duration: StreamXMotion.tabSwitch,
              child: IgnorePointer(
                ignoring: !_controlsVisible,
                child: _buildControls(),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildControls() {
    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned(
          top: 8,
          right: 8,
          child: _ControlPill(
            icon: _locked ? Icons.lock_rounded : Icons.lock_open_rounded,
            label: _locked ? 'Locked' : 'Lock',
            onTap: _toggleLock,
          ),
        ),
      ],
    );
  }
}

class _ControlPill extends StatelessWidget {
  const _ControlPill({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: StreamXColors.glassSurfaceHigh,
          borderRadius: BorderRadius.all(
            Radius.circular(StreamXRadius.pill),
          ),
          border: Border.all(color: StreamXColors.glassBorder),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 18, color: StreamXColors.onSurface),
            const SizedBox(width: 4),
            Text(
              label,
              style: StreamXTypography.labelSmall.copyWith(
                color: StreamXColors.onSurface,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

