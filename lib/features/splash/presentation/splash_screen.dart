import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/streamx_router.dart';
import '../../../app/theme/streamx_colors.dart';
import '../../../app/theme/streamx_typography.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/feedback/feedback_service.dart';
import '../../../core/feedback/feedback_settings.dart';
import '../../../core/widgets/streamx_logo.dart';

/// Branding splash: obsidian canvas, glowing gradient glyph, Outfit
/// wordmark and tagline, then routes to the bottom-nav shell.
///
/// The real auth-aware routing decision lands here in Phase 2; for now
/// every launch lands on Home.
class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key});

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen>
    with SingleTickerProviderStateMixin {
  static const Duration _brandDuration = Duration(milliseconds: 1200);
  static const Duration _holdDuration = Duration(milliseconds: 900);

  late final AnimationController _controller;
  late final Animation<double> _fade;
  late final Animation<double> _scale;
  bool _navigated = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: _brandDuration);
    _fade = CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic);
    _scale = Tween<double>(begin: 0.85, end: 1.0).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOutBack),
    );

    final bool reduced = ref.read(feedbackSettingsProvider).reduceAnimations;
    if (reduced) {
      _controller.value = 1;
    } else {
      _controller.forward();
      // v5.7: brand reveal pairs with the splash chime (silent placeholder
      // until a real asset is added).
      ref.read(feedbackServiceProvider).trigger(FeedbackType.splash);
    }

    Future<void>.delayed(_brandDuration + _holdDuration, _goToHome);
  }

  void _goToHome() {
    if (!mounted || _navigated || !context.mounted) return;
    _navigated = true;
    context.go(StreamXRouter.home);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: StreamXColors.canvas,
      body: Center(
        child: FadeTransition(
          opacity: _fade,
          child: ScaleTransition(
            scale: _scale,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const StreamXLogo(size: StreamXLogoSize.large),
                const SizedBox(height: StreamXSpacing.md),
                Text(
                  AppConstants.appTagline.toUpperCase(),
                  style: StreamXTypography.labelMedium.copyWith(
                    color: StreamXColors.textMuted,
                    letterSpacing: 3.0,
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
