import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/streamx_router.dart';
import '../../../app/theme/streamx_colors.dart';
import '../../../app/theme/streamx_typography.dart';
import '../../../core/audio/sfx_service.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/feedback/feedback_service.dart';
import '../../../core/feedback/feedback_settings.dart';
import '../../../core/providers/backend_providers.dart';
import '../../../core/widgets/state_views.dart';
import '../../../core/widgets/streamx_buttons.dart';
import '../../../core/widgets/streamx_card.dart';
import '../../../core/widgets/streamx_chips.dart';
import '../../../core/widgets/streamx_logo.dart';
import '../../../shared_widgets/watch_history_section.dart';
import '../../admin/application/admin_providers.dart';
import '../../auth/application/auth_controller.dart';
import '../../auth/domain/user_profile.dart';
import '../../economy/presentation/economy_sheets.dart';
import 'support_button.dart';
import 'package:url_launcher/url_launcher.dart';

/// Profile tab: account overview + sign out. Watchlist/history/settings
/// (and full profile management) arrive in their own phases — this screen
/// is intentionally a thin account shell for now.
class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  Future<void> _confirmSignOut(BuildContext context, WidgetRef ref) async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text('Sign out of StreamX?'),
        content: const Text(
          'You can sign back in anytime. Watchlist and coins stay on your '
          'account.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Sign out'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;
    try {
      await ref.read(authControllerProvider.notifier).signOut();
      // Auth stream flips state; router redirect exits to /auth.
    } on Object {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not sign out. Try again.'),
          ),
        );
      }
    }
  }

  /// Public DMCA contact (user-specified).
  static const String _dmcaEmail = 'keshavkashyap071h@gmail.com';

  void _showDMCASheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: StreamXColors.glassSurfaceHigh,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(StreamXRadius.card),
        ),
      ),
      builder: (BuildContext sheetContext) {
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(StreamXSpacing.lg),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.gavel_outlined,
                      color: StreamXColors.primary,
                      size: 28,
                    ),
                    const SizedBox(width: StreamXSpacing.sm),
                    Text(
                      'DMCA Notice',
                      style: StreamXTypography.headlineMedium.copyWith(
                        color: StreamXColors.onSurface,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: StreamXSpacing.md),
                Text(
                  'Copyright © 2026 streamx app. All Rights Reserved',
                  style: StreamXTypography.bodyLarge.copyWith(
                    color: StreamXColors.onSurface,
                    fontWeight: FontWeight.w600,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: StreamXSpacing.sm),
                Text(
                  'Disclaimer: This app streamx not store any files on its '
                  'server. All contents are provided by non-affiliated third '
                  'parties.',
                  style: StreamXTypography.bodyMedium.copyWith(
                    color: StreamXColors.textMuted,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: StreamXSpacing.md),
                Container(
                  padding: const EdgeInsets.all(StreamXSpacing.md),
                  decoration: BoxDecoration(
                    color: StreamXColors.glassSurface,
                    borderRadius: BorderRadius.circular(StreamXRadius.card),
                    border: Border.all(color: StreamXColors.glassBorder),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Contact for any problem related to DMCA:',
                        style: StreamXTypography.labelSmall.copyWith(
                          color: StreamXColors.textMuted,
                        ),
                      ),
                      const SizedBox(height: StreamXSpacing.xs),
                      Row(
                        children: [
                          const Icon(
                            Icons.email_outlined,
                            size: 20,
                            color: StreamXColors.primary,
                          ),
                          const SizedBox(width: StreamXSpacing.sm),
                          Expanded(
                            child: Text(
                              _dmcaEmail,
                              style: StreamXTypography.bodyLarge.copyWith(
                                color: StreamXColors.onSurface,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: StreamXSpacing.lg),
                StreamXSecondaryButton(
                  label: 'Send Email',
                  icon: Icons.open_in_new,
                  expand: true,
                  onPressed: () async {
                    final Uri emailUri = Uri(
                      scheme: 'mailto',
                      path: _dmcaEmail,
                      query: 'subject=DMCA Takedown Request',
                    );
                    if (await canLaunchUrl(emailUri)) {
                      await launchUrl(emailUri);
                    }
                  },
                ),
                const SizedBox(height: StreamXSpacing.sm),
                StreamXSecondaryButton(
                  label: 'Close',
                  expand: true,
                  onPressed: () => Navigator.of(sheetContext).pop(),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AuthStatus status = ref.watch(authControllerProvider);
    final bool backendReady = ref.watch(backendReadyProvider);
    final bool isAdmin = status is AuthSignedIn &&
        backendReady &&
        ref.watch(adminAccessProvider).value == true;

    return Scaffold(
      backgroundColor: StreamXColors.canvas,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.symmetric(vertical: StreamXSpacing.sm),
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(
                StreamXSpacing.screenMargin,
                StreamXSpacing.sm,
                StreamXSpacing.screenMargin,
                StreamXSpacing.sm,
              ),
              child: StreamXLogo(size: StreamXLogoSize.medium),
            ),
            const SizedBox(height: StreamXSpacing.sm),
            switch (status) {
              AuthUnknown() => const Padding(
                  padding: EdgeInsets.all(StreamXSpacing.xl),
                  child: LoadingView(),
                ),
              AuthSignedOut() when !backendReady => const _NotConfiguredPanel(),
              AuthSignedOut() => _SignedOutPanel(onSignIn: () {
                  context.go(StreamXRouter.authRoute);
                }),
              AuthSignedIn(:final profile?) => _AccountPanel(
                  profile: profile,
                  isAdmin: isAdmin,
                  onSignOut: () => _confirmSignOut(context, ref),
                ),
              AuthSignedIn() => const Padding(
                  padding: EdgeInsets.all(StreamXSpacing.xl),
                  child: LoadingView(title: 'Loading your profile'),
                ),
            },
            const SizedBox(height: StreamXSpacing.lg),
            const _SoundFeedbackSection(),
            const SizedBox(height: StreamXSpacing.lg),
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: StreamXSpacing.screenMargin,
              ),
              child: StreamXSectionHeader(
                title: 'Watchlist',
                subtitle: 'Saved anime and movies appear here',
              ),
            ),
            const FeaturePlaceholderNote(
              phaseLabel: 'LATER PHASE',
            ),
            const SizedBox(height: StreamXSpacing.lg),
            if (status is AuthSignedIn) ...[
               Padding(
                 padding: const EdgeInsets.symmetric(horizontal: StreamXSpacing.screenMargin),
                 child: StreamXSecondaryButton(
                   label: 'Notifications',
                   icon: Icons.notifications_outlined,
                   expand: true,
                   onPressed: () => context.push('/notifications'),
                 ),
               ),
               const SizedBox(height: StreamXSpacing.sm),
               Padding(
                 padding: const EdgeInsets.symmetric(horizontal: StreamXSpacing.screenMargin),
                 child: StreamXSecondaryButton(
                   label: 'Request Anime / Movie',
                   icon: Icons.add_box_outlined,
                   expand: true,
                   onPressed: () => context.push('/request'),
                 ),
               ),
               const SizedBox(height: StreamXSpacing.sm),
               Padding(
                 padding: const EdgeInsets.symmetric(horizontal: StreamXSpacing.screenMargin),
                 child: StreamXSecondaryButton(
                   label: 'DMCA Contact',
                   icon: Icons.gavel_outlined,
                   expand: true,
                   onPressed: () => _showDMCASheet(context),
                 ),
               ),
               const SizedBox(height: StreamXSpacing.sm),
               Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: StreamXSpacing.screenMargin,
                  ),
                  child: StreamXSecondaryButton(
                    label: 'Report Bugs',
                    icon: Icons.bug_report_outlined,
                    expand: true,
                    onPressed: () async {
                      final Uri tg = Uri.parse(
                        'https://t.me/+xymrE5VQRgA5YTY1',
                      );
                      try {
                        await launchUrl(
                          tg,
                          mode: LaunchMode.externalApplication,
                        );
                      } on Object {
                        // Telegram missing — link stays in the button label.
                      }
                    },
                  ),
                ),
                const SizedBox(height: StreamXSpacing.sm),
                const SupportButton(),
               const SizedBox(height: StreamXSpacing.sm),
             ],
             const WatchHistoryList(
              title: 'Watch History',
            ),
            const SizedBox(height: StreamXSpacing.lg),
          ],
        ),
      ),
    );
  }
}

/// Warns when Supabase env values are missing — replaces the account
/// panel until the backend is configured (graceful degradation).
class _NotConfiguredPanel extends StatelessWidget {
  const _NotConfiguredPanel();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: StreamXSpacing.screenMargin,
      ),
      child: StreamXCard(
        padding: const EdgeInsets.all(StreamXSpacing.md),
        child: Row(
          children: [
            const Icon(
              Icons.cloud_off_outlined,
              color: StreamXColors.primaryBright,
              size: 20,
            ),
            const SizedBox(width: StreamXSpacing.sm),
            Expanded(
              child: Text(
                'Backend not configured: add SUPABASE_URL and '
                'SUPABASE_ANON_KEY to .env to enable accounts.',
                style: StreamXTypography.bodySmall.copyWith(
                  color: StreamXColors.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SignedOutPanel extends StatelessWidget {  const _SignedOutPanel({required this.onSignIn});

  final VoidCallback onSignIn;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: StreamXSpacing.screenMargin,
      ),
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
              child: const Icon(
                Icons.person_outline_rounded,
                size: 32,
                color: StreamXColors.primaryBright,
              ),
            ),
            const SizedBox(height: StreamXSpacing.md),
            Text(
              'Not signed in',
              style: StreamXTypography.headlineMedium.copyWith(
                color: StreamXColors.onSurface,
              ),
            ),
            const SizedBox(height: StreamXSpacing.xs),
            Text(
              'Sign in to sync your watchlist, coins and premium status.',
              style: StreamXTypography.bodyMedium.copyWith(
                color: StreamXColors.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: StreamXSpacing.lg),
            StreamXPrimaryButton(
              label: 'Sign In',
              onPressed: onSignIn,
            ),
          ],
        ),
      ),
    );
  }
}

class _AccountPanel extends StatelessWidget {
  const _AccountPanel({
    required this.profile,
    required this.onSignOut,
    this.isAdmin = false,
  });

  final UserProfile profile;
  final VoidCallback onSignOut;
  final bool isAdmin;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: StreamXSpacing.screenMargin,
      ),
      child: Column(
        children: [
          StreamXCard(
            padding: const EdgeInsets.all(StreamXSpacing.lg),
            child: Column(
              children: [
                Row(
                  children: [
                    Container(
                      width: 56,
                      height: 56,
                      alignment: Alignment.center,
                      decoration: const BoxDecoration(
                        gradient: StreamXColors.primaryGradient,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: StreamXColors.primaryGlow,
                            blurRadius: 16,
                            offset: Offset(0, 4),
                            spreadRadius: -4,
                          ),
                        ],
                      ),
                      child: Text(
                        profile.initials.isEmpty
                            ? '?'
                            : profile.initials,
                        style: StreamXTypography.titleLarge.copyWith(
                          color: StreamXColors.onPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(width: StreamXSpacing.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            profile.displayName?.isEmpty == true ||
                                    profile.displayName == null
                                ? profile.email
                                : profile.displayName!,
                            style: StreamXTypography.headlineSmall.copyWith(
                              color: StreamXColors.onSurface,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            profile.email,
                            style: StreamXTypography.bodySmall.copyWith(
                              color: StreamXColors.textMuted,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: StreamXSpacing.md),
                Row(
                  children: [
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.all(StreamXSpacing.sm),
                        decoration: const BoxDecoration(
                          color: StreamXColors.glassSurfaceHigh,
                          borderRadius: BorderRadius.all(
                            Radius.circular(StreamXRadius.md),
                          ),
                        ),
                        child: Column(
                          children: [
                            Text(
                              '${profile.coins}',
                              style: StreamXTypography.headlineSmall.copyWith(
                                color: StreamXColors.primaryBright,
                              ),
                            ),
                            const SizedBox(height: StreamXSpacing.xs),
                            Text(
                              'KuroCoins',
                              style: StreamXTypography.labelMedium.copyWith(
                                color: StreamXColors.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.all(StreamXSpacing.sm),
                        decoration: const BoxDecoration(
                          color: StreamXColors.glassSurfaceHigh,
                          borderRadius: BorderRadius.all(
                            Radius.circular(StreamXRadius.md),
                          ),
                        ),
                        child: Column(
                          children: [
                            Text(
                              profile.isPremium ? 'VIP' : 'Free',
                              style: StreamXTypography.headlineSmall.copyWith(
                                color: profile.isPremium
                                    ? StreamXColors.primaryBright
                                    : StreamXColors.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: StreamXSpacing.xs),
                            Text(
                              'Plan',
                              style: StreamXTypography.labelMedium.copyWith(
                                color: StreamXColors.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: StreamXSpacing.md),
          Row(
            children: [
              Expanded(
                child: StreamXSecondaryButton(
                  label: 'Redeem Code',
                  icon: Icons.redeem_rounded,
                  onPressed: () => showRedeemSheet(context),
                ),
              ),
              const SizedBox(width: StreamXSpacing.md),
              Expanded(
                child: StreamXSecondaryButton(
                  label: 'Spin Wheel',
                  icon: Icons.casino_rounded,
                  onPressed: () => showSpinWheelSheet(context),
                ),
              ),
            ],
          ),
          const SizedBox(height: StreamXSpacing.md),
          StreamXSecondaryButton(
            label: 'Daily Check-In',
            icon: Icons.calendar_month_rounded,
            expand: true,
            onPressed: () => showCheckInSheet(context),
          ),
          const SizedBox(height: StreamXSpacing.md),
          if (isAdmin) ...[
            StreamXPrimaryButton(
              label: 'Admin Console',
              icon: Icons.admin_panel_settings_outlined,
              expand: true,
              onPressed: () => context.go(StreamXRouter.admin),
            ),
            const SizedBox(height: StreamXSpacing.md),
          ],
          StreamXSecondaryButton(
            label: 'Sign Out',
            icon: Icons.logout_rounded,
            expand: true,
            onPressed: onSignOut,
          ),
        ],
      ),
    );
  }
}

/// v5.7 Sound & Feedback — the four master-rule settings, persisted
/// instantly via [feedbackSettingsProvider].
class _SoundFeedbackSection extends ConsumerWidget {
  const _SoundFeedbackSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final FeedbackSettings feedback = ref.watch(feedbackSettingsProvider);
    final FeedbackSettingsController controller =
        ref.read(feedbackSettingsProvider.notifier);

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: StreamXSpacing.screenMargin,
      ),
      child: StreamXCard(
        padding: const EdgeInsets.all(StreamXSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Sound & Feedback',
              style: StreamXTypography.titleMedium.copyWith(
                color: StreamXColors.onSurface,
              ),
            ),
            const SizedBox(height: StreamXSpacing.xs),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              dense: true,
              activeTrackColor: StreamXColors.primaryBright,
              secondary: Icon(
                Icons.graphic_eq_rounded,
                size: 20,
                color: feedback.soundEffects
                    ? StreamXColors.primaryBright
                    : StreamXColors.textMuted,
              ),
              title: Text(
                'Sound effects',
                style: StreamXTypography.bodyMedium.copyWith(
                  color: StreamXColors.onSurface,
                ),
              ),
              subtitle: Text(
                'Soft UI sounds (glassy clicks, gentle chimes)',
                style: StreamXTypography.bodySmall.copyWith(
                  color: StreamXColors.textMuted,
                ),
              ),
              value: feedback.soundEffects,
              onChanged: (bool value) {
                controller.setSoundEffects(value);
                ref.read(feedbackServiceProvider).trigger(
                      FeedbackType.tap,
                      toggleOn: value,
                    );
              },
            ),
            Row(
              children: [
                Icon(
                  Icons.volume_down_rounded,
                  size: 20,
                  color: feedback.soundEffects
                      ? StreamXColors.textMuted
                      : StreamXColors.border,
                ),
                Expanded(
                  child: Slider(
                    value: feedback.volume.clamp(0.0, 1.0),
                    min: 0,
                    max: 1,
                    divisions: 20,
                    label: '${(feedback.volume * 100).round()}%',
                    activeColor: StreamXColors.primaryBright,
                    inactiveColor: StreamXColors.border,
                    onChanged: feedback.soundEffects
                        ? (double value) {
                            controller.setVolume(value);
                            ref.read(sfxServiceProvider).applyVolume(value);
                          }
                        : null,
                  ),
                ),
                Icon(
                  Icons.volume_up_rounded,
                  size: 20,
                  color: feedback.soundEffects
                      ? StreamXColors.textMuted
                      : StreamXColors.border,
                ),
              ],
            ),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              dense: true,
              activeTrackColor: StreamXColors.primaryBright,
              secondary: Icon(
                Icons.vibration_rounded,
                size: 20,
                color: feedback.haptics
                    ? StreamXColors.primaryBright
                    : StreamXColors.textMuted,
              ),
              title: Text(
                'Haptic feedback',
                style: StreamXTypography.bodyMedium.copyWith(
                  color: StreamXColors.onSurface,
                ),
              ),
              subtitle: Text(
                'Light vibrations on taps and confirmations',
                style: StreamXTypography.bodySmall.copyWith(
                  color: StreamXColors.textMuted,
                ),
              ),
              value: feedback.haptics,
              onChanged: (bool value) => controller.setHaptics(value),
            ),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              dense: true,
              activeTrackColor: StreamXColors.primaryBright,
              secondary: Icon(
                Icons.animation_rounded,
                size: 20,
                color: feedback.reduceAnimations
                    ? StreamXColors.primaryBright
                    : StreamXColors.textMuted,
              ),
              title: Text(
                'Reduce animations',
                style: StreamXTypography.bodyMedium.copyWith(
                  color: StreamXColors.onSurface,
                ),
              ),
              subtitle: Text(
                'Fewer, faster movements (also honors system setting)',
                style: StreamXTypography.bodySmall.copyWith(
                  color: StreamXColors.textMuted,
                ),
              ),
              value: feedback.reduceAnimations,
              onChanged: (bool value) => controller.setReduceAnimations(value),
            ),
          ],
        ),
      ),
    );
  }
}

/// Watchlist/shelf area placeholder note for later phases.
class FeaturePlaceholderNote extends StatelessWidget {
  const FeaturePlaceholderNote({super.key, required this.phaseLabel});

  final String phaseLabel;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(StreamXSpacing.screenMargin),
      child: Center(
        child: StreamXFilterChip(
          label: phaseLabel,
          selected: false,
        ),
      ),
    );
  }
}
