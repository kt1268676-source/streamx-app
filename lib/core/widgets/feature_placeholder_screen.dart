import 'package:flutter/material.dart';

import '../../app/theme/streamx_colors.dart';
import '../../app/theme/streamx_typography.dart';
import '../constants/app_constants.dart';
import 'streamx_card.dart';
import 'streamx_chips.dart';
import 'streamx_buttons.dart';
import 'streamx_logo.dart';

/// Clean placeholder layout for screens that will be implemented in later
/// phases. Keeps the Stitch look (obsidian canvas, glass card, header) while
/// clearly marking the feature and the phase it ships in.
///
/// Features built on real Stitch screens (home, details, rewards, ...)
/// replace these placeholders in their phases — do not reuse this widget
/// for anything shipping to users.
class FeaturePlaceholderScreen extends StatelessWidget {
  const FeaturePlaceholderScreen({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.phaseLabel,
    this.showHeader = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  /// e.g. "PHASE 3" — tells the tester when this screen goes live.
  final String phaseLabel;

  /// Shell tabs show the Stitch-style top bar; fullscreen routes don't.
  final bool showHeader;

  @override
  Widget build(BuildContext context) {
    final Widget body = Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: StreamXSpacing.screenMargin),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: StreamXCard(
            padding: const EdgeInsets.symmetric(
              horizontal: StreamXSpacing.lg,
              vertical: StreamXSpacing.xl,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 72,
                  height: 72,
                  decoration: BoxDecoration(
                    color: StreamXColors.badgeCodeFill,
                    shape: BoxShape.circle,
                    border: Border.all(color: StreamXColors.activeBorder),
                  ),
                  child: Icon(icon, size: 32, color: StreamXColors.primaryBright),
                ),
                const SizedBox(height: StreamXSpacing.md),
                Text(
                  title,
                  style: StreamXTypography.headlineMedium.copyWith(
                    color: StreamXColors.onSurface,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: StreamXSpacing.sm),
                Text(
                  subtitle,
                  style: StreamXTypography.bodyMedium.copyWith(
                    color: StreamXColors.onSurfaceVariant,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: StreamXSpacing.lg),
                StreamXBadge(text: phaseLabel),
              ],
            ),
          ),
        ),
      ),
    );

    if (!showHeader) {
      return Scaffold(
        backgroundColor: StreamXColors.canvas,
        appBar: AppBar(
          title: Text(
            title,
            style: StreamXTypography.headlineSmall.copyWith(
              color: StreamXColors.onSurface,
            ),
          ),
        ),
        body: body,
      );
    }

    return Scaffold(
      backgroundColor: StreamXColors.canvas,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                StreamXSpacing.screenMargin,
                StreamXSpacing.sm,
                StreamXSpacing.screenMargin,
                StreamXSpacing.sm,
              ),
              child: Row(
                children: [
                  const StreamXLogo(size: StreamXLogoSize.medium),
                  const Spacer(),
                  StreamXGlassIconButton(
                    icon: Icons.search_rounded,
                    semanticLabel: 'Search',
                    onPressed: null,
                  ),
                  const SizedBox(width: StreamXSpacing.sm),
                  StreamXGlassIconButton(
                    icon: Icons.notifications_none_rounded,
                    semanticLabel: 'Notifications',
                    onPressed: null,
                  ),
                ],
              ),
            ),
            Expanded(child: body),
          ],
        ),
      ),
    );
  }
}
