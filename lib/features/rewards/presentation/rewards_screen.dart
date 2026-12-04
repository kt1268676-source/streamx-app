import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/streamx_colors.dart';
import '../../../app/theme/streamx_typography.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/providers/backend_providers.dart';
import '../../../core/providers/rewards_providers.dart';
import '../../../core/providers/ads_providers.dart';
import '../../../core/widgets/state_views.dart';
import '../../../core/widgets/streamx_buttons.dart';
import '../../../core/widgets/streamx_card.dart';
import '../../../core/widgets/streamx_chips.dart';
import '../../../core/widgets/streamx_logo.dart';
import '../../../core/widgets/reward_animations.dart';
import '../../../core/widgets/premium_motion.dart';
import '../../../core/feedback/feedback_service.dart';
import '../../auth/application/auth_controller.dart';
import '../../ads/application/ad_reward_controller.dart';
import '../../ads/domain/ad_models.dart';
import '../application/reward_claim_controller.dart';
import '../domain/reward_models.dart';

/// Rewards tab — daily login rewards.
///
/// State coverage (all server-decided): loading → error (retry) →
/// available (claim button w/ spinner) → already claimed today (with a
/// live countdown to the next UTC-day window). Coin balance is the
/// single source of truth from the signed-in profile, so a successful
/// claim (which calls the auth controller's profile refresh) updates
/// the balance app-wide — including the Profile tab.
class RewardsScreen extends ConsumerStatefulWidget {
  const RewardsScreen({super.key});

  @override
  ConsumerState<RewardsScreen> createState() => _RewardsScreenState();
}

class _RewardsScreenState extends ConsumerState<RewardsScreen> {
  final GlobalKey _balanceKey = GlobalKey();

  void _flyCoinsToBalance() {
    final RenderObject? renderObject =
        _balanceKey.currentContext?.findRenderObject();
    if (renderObject is! RenderBox) return;
    final RenderBox balance = renderObject;

    final Offset target = balance.localToGlobal(
      Offset(balance.size.width * 0.2, balance.size.height / 2),
    );
    final OverlayState overlay = Overlay.of(context);
    final Offset start = target + const Offset(0, 160);
    late OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => CoinFlyOverlay(
        start: start,
        end: target,
        onComplete: () => entry.remove(),
      ),
    );
    overlay.insert(entry);
  }

  @override
  Widget build(BuildContext context) {
    final bool backendReady = ref.watch(backendReadyProvider);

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
            _CoinBalanceCard(anchorKey: _balanceKey),
            const SizedBox(height: StreamXSpacing.md),
            if (!backendReady)
              const _SetupPanel()
            else ...[
              _DailyRewardCard(onClaimed: _flyCoinsToBalance),
              const SizedBox(height: StreamXSpacing.sm),
              const _AdRewardCard(),
              const SizedBox(height: StreamXSpacing.lg),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: StreamXSpacing.screenMargin,
                ),
                child: StreamXSectionHeader(
                  title: 'Redemption Store',
                  subtitle: 'Trade KuroCoins for premium perks',
                ),
              ),
              const _ComingSoonNote(),
            ],
            const SizedBox(height: StreamXSpacing.lg),
          ],
        ),
      ),
    );
  }
}

/// Coin wallet card — reads the signed-in profile so a claim (server
/// credit + auth refresh) is reflected here and on Profile instantly.
class _CoinBalanceCard extends ConsumerWidget {
  const _CoinBalanceCard({this.anchorKey});

  final GlobalKey? anchorKey;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AuthStatus status = ref.watch(authControllerProvider);
    final int? coins = switch (status) {
      AuthSignedIn(:final profile?) => profile.coins,
      _ => null,
    };

    return Padding(
      key: anchorKey,
      padding: const EdgeInsets.symmetric(
        horizontal: StreamXSpacing.screenMargin,
      ),
      // Stitch wallet treatment: glass surface with a cyan→violet aura
      // gradient and the active-strength rim.
      child: Container(
        padding: const EdgeInsets.all(StreamXSpacing.lg),
        decoration: BoxDecoration(
          color: StreamXColors.surface,
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0x2E06B6D4), Color(0x008B5CF6), Color(0x2E8B5CF6)],
          ),
          borderRadius: const BorderRadius.all(
            Radius.circular(StreamXRadius.card),
          ),
          border: Border.all(color: StreamXColors.activeBorder),
          boxShadow: const [
            BoxShadow(
              color: Color(0x3806B6D4),
              blurRadius: 24,
              offset: Offset(0, 8),
              spreadRadius: -8,
            ),
          ],
        ),
        child: Row(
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
              child: const Icon(
                Icons.monetization_on_outlined,
                size: 30,
                color: StreamXColors.onPrimary,
              ),
            ),
            const SizedBox(width: StreamXSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AnimatedCoinCount(value: coins ?? 0),
                  const SizedBox(height: 2),
                  Text(
                    'KuroCoins',
                    style: StreamXTypography.labelMedium.copyWith(
                      color: StreamXColors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Graceful backend-off degradation (no .env yet) — mirrors the profile
/// screen's setup panel so users know exactly what to fix.
class _SetupPanel extends StatelessWidget {
  const _SetupPanel();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: StreamXSpacing.screenMargin,
      ),
      child: StreamXCard(
        padding: const EdgeInsets.all(StreamXSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: const BoxDecoration(
                color: StreamXColors.glassSurfaceHigh,
                shape: BoxShape.circle,
                border: Border.fromBorderSide(
                  BorderSide(color: StreamXColors.glassBorder),
                ),
              ),
              child: const Icon(
                Icons.satellite_alt_outlined,
                size: 28,
                color: StreamXColors.primaryBright,
              ),
            ),
            const SizedBox(height: StreamXSpacing.md),
            Text(
              'Daily rewards need a backend',
              style: StreamXTypography.headlineSmall.copyWith(
                color: StreamXColors.onSurface,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: StreamXSpacing.xs),
            Text(
              'Add SUPABASE_URL and SUPABASE_ANON_KEY to .env, then claim '
              'KuroCoins once every day for streak bonuses.',
              style: StreamXTypography.bodyMedium.copyWith(
                color: StreamXColors.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

/// The daily card: renders the status provider's loading / error /
/// available / claimed states.
class _DailyRewardCard extends ConsumerWidget {
  const _DailyRewardCard({required this.onClaimed});

  final VoidCallback onClaimed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<DailyRewardStatus> reward =
        ref.watch(rewardStatusProvider);

    Widget body;
    if (reward.isLoading && reward.value == null) {
      body = const LoadingView(title: "Checking today's reward");
    } else if (reward.hasError) {
      body = ErrorView(
        title: 'Could not load reward state',
        subtitle: describeError(reward.error),
        onRetry: () => ref.invalidate(rewardStatusProvider),
      );
    } else {
      final DailyRewardStatus status = reward.value!;
      body = status.claimedToday
          ? _ClaimedPanel(status: status)
          : _AvailablePanel(status: status, onClaimed: onClaimed);
    }

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: StreamXSpacing.screenMargin,
      ),
      child: StreamXCard(
        padding: const EdgeInsets.all(StreamXSpacing.lg),
        child: body,
      ),
    );
  }
}

/// "Available to claim" — claim button (with submitting spinner),
/// streak preview and the configurable reward breakdown.
class _AvailablePanel extends ConsumerStatefulWidget {
  const _AvailablePanel({
    required this.status,
    required this.onClaimed,
  });

  final DailyRewardStatus status;
  final VoidCallback onClaimed;

  @override
  ConsumerState<_AvailablePanel> createState() => _AvailablePanelState();
}

class _AvailablePanelState extends ConsumerState<_AvailablePanel> {
  bool _celebrating = false;

  Future<void> _claim(BuildContext context, WidgetRef ref) async {
    final bool success =
        await ref.read(rewardClaimControllerProvider.notifier).claim();
    if (!context.mounted) return;

    if (success) {
      ref.read(feedbackServiceProvider).trigger(FeedbackType.checkIn);
      setState(() => _celebrating = true);
      widget.onClaimed();
    }

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          success
              ? 'Daily reward claimed! Coins added to your wallet.'
              : 'Could not claim right now. Try again in a moment.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final DailyRewardStatus status = widget.status;    final RewardClaimState claim = ref.watch(rewardClaimControllerProvider);
    final bool submitting = claim is RewardClaimSubmitting;
    final String? failureMessage =
        claim is RewardClaimFailure ? claim.message : null;

    return Stack(
      children: [
        Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    "Today's reward is ready",
                style: StreamXTypography.titleMedium.copyWith(
                  color: StreamXColors.onSurface,
                ),
              ),
            ),
            StreamXBadge(
              text: 'STREAK ${status.currentStreak}',
              style: StreamXBadgeStyle.cyan,
            ),
          ],
        ),
        const SizedBox(height: StreamXSpacing.sm),
        Text(
          '${status.nextCoins} KuroCoins',
          style: StreamXTypography.headlineMedium.copyWith(
            color: StreamXColors.primaryBright,
          ),
        ),
        const SizedBox(height: StreamXSpacing.xs),
        Text(
          status.bonusAppliesNext
              ? 'Base ${status.baseCoins} + streak bonus '
                  '${status.streakBonusCoins} (streak >= '
                  '${status.minStreakForBonus} days).'
              : 'Base ${status.baseCoins} coins. Claim daily to keep your '
                  'streak alive.',
          style: StreamXTypography.bodySmall.copyWith(
            color: StreamXColors.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: StreamXSpacing.lg),
        StreamXPrimaryButton(
          label: submitting ? 'Claiming…' : 'Claim ${status.nextCoins} coins',
          icon: submitting ? null : Icons.redeem_outlined,
          onPressed: submitting ? null : () => _claim(context, ref),
          childOverride: submitting
              ? const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: StreamXColors.onPrimary,
                      ),
                    ),
                    SizedBox(width: StreamXSpacing.sm),
                    Text(
                      'Claiming…',
                      style: TextStyle(color: StreamXColors.onPrimary),
                    ),
                  ],
                )
              : null,
        ),
        if (failureMessage != null) ...[
          const SizedBox(height: StreamXSpacing.sm),
          Text(
            failureMessage,
            style: StreamXTypography.bodySmall.copyWith(
              color: StreamXColors.error,
            ),
          ),
        ],
        ],
        ),
        if (_celebrating) CelebrationBurst(playing: _celebrating),
      ],
    );
  }
}

/// "Already claimed today" — confirmation + live countdown to the next
/// server-side (UTC) claim window. Countdown is display-only; the
/// server still gates the actual eligibility.
class _ClaimedPanel extends ConsumerStatefulWidget {
  const _ClaimedPanel({required this.status});

  final DailyRewardStatus status;

  @override
  ConsumerState<_ClaimedPanel> createState() => _ClaimedPanelState();
}

class _ClaimedPanelState extends ConsumerState<_ClaimedPanel> {
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _ticker = null;
    super.dispose();
  }

  String get _countdownText {
    final Duration remaining = widget.status.timeUntilNextReward();
    // Guard against a device-clock drift showing negative seconds
    // (display only — the server still gates the next eligibility).
    final Duration safe = remaining < Duration.zero ? Duration.zero : remaining;
    final int hours = safe.inHours;
    final int minutes = safe.inMinutes % 60;
    final int seconds = safe.inSeconds % 60;
    String two(int value) => value.toString().padLeft(2, '0');
    return '${two(hours)}:${two(minutes)}:${two(seconds)}';
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Claimed today',
                style: StreamXTypography.titleMedium.copyWith(
                  color: StreamXColors.onSurface,
                ),
              ),
            ),
            StreamXBadge(
              text: 'STREAK ${widget.status.currentStreak}',
              style: StreamXBadgeStyle.violet,
            ),
          ],
        ),
        const SizedBox(height: StreamXSpacing.sm),
        Text(
          '${widget.status.nextCoins} KuroCoins were added to your wallet. '
          'Come back tomorrow to keep the streak going.',
          style: StreamXTypography.bodySmall.copyWith(
            color: StreamXColors.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: StreamXSpacing.lg),
        Container(
          padding: const EdgeInsets.all(StreamXSpacing.md),
          decoration: BoxDecoration(
            color: StreamXColors.surfaceHigh,
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0x2E06B6D4), Color(0x00FFFFFF)],
            ),
            borderRadius: const BorderRadius.all(
              Radius.circular(StreamXRadius.md),
            ),
            border: Border.fromBorderSide(
              const BorderSide(color: StreamXColors.glassBorder),
            ),
          ),
          child: Column(
            children: [
              Text(
                'Next reward in',
                style: StreamXTypography.labelMedium.copyWith(
                  color: StreamXColors.onSurfaceVariant,
                  letterSpacing: StreamXTypography.labelSmall.letterSpacing,
                ),
              ),
              const SizedBox(height: StreamXSpacing.xs),
              Text(
                _countdownText,
                style: StreamXTypography.headlineSmall.copyWith(
                  color: StreamXColors.primaryBright,
                  letterSpacing: 2,
                  fontFeatures: const [
                    FontFeature.tabularFigures(),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Redemption store placeholder note (custom store phase later).
class _ComingSoonNote extends StatelessWidget {
  const _ComingSoonNote();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.all(StreamXSpacing.screenMargin),
      child: Center(
        child: StreamXFilterChip(
          label: 'LATER PHASE',
          selected: false,
        ),
      ),
    );
  }
}

/// Rewarded-ads bonus card (Phase 11): watch a rewarded ad → the
/// SERVER validates the session and credits coins (the device's "ad
/// finished" word alone earns nothing). State coverage: loading →
/// error (retry) → availability by daily limit + cooldown → busy
/// states (preparing/claiming) → failure messages → success (snackbar
/// + wallet refresh app-wide).
class _AdRewardCard extends ConsumerStatefulWidget {
  const _AdRewardCard();

  @override
  ConsumerState<_AdRewardCard> createState() => _AdRewardCardState();
}

class _AdRewardCardState extends ConsumerState<_AdRewardCard> {
  bool _showFloating = false;
  int _bonus = 0;

  Future<void> _watch(BuildContext context, WidgetRef ref) async {
    final bool rewarded =
        await ref.read(adRewardControllerProvider.notifier).earnReward();
    if (!context.mounted) return;

    if (rewarded) {
      ref.read(feedbackServiceProvider).trigger(FeedbackType.adReward);
      setState(() {
        _bonus = ref.read(adRewardStatusProvider).value?.coinsPerAd ?? 0;
        _showFloating = true;
      });
    }

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          rewarded
              ? 'Reward granted! Coins added to your wallet.'
              : 'No reward this time — check the message on the card.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final AsyncValue<AdRewardStatus> status =
        ref.watch(adRewardStatusProvider);
    final AdRewardState flow = ref.watch(adRewardControllerProvider);
    final bool busy =
        flow is AdRewardPreparing || flow is AdRewardClaiming;
    final String? failureMessage =
        flow is AdRewardFailure ? flow.message : null;

    Widget body;
    if (status.isLoading && status.value == null) {
      body = const Padding(
        padding: EdgeInsets.all(StreamXSpacing.lg),
        child: LoadingView(title: 'Checking bonus ads'),
      );
    } else if (status.hasError) {
      body = ErrorView(
        title: 'Could not load bonus ads',
        subtitle: describeError(status.error),
        onRetry: () => ref.invalidate(adRewardStatusProvider),
      );
    } else {
      final AdRewardStatus snapshot = status.value!;
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Bonus: Watch Ads',
                  style: StreamXTypography.titleMedium.copyWith(
                    color: StreamXColors.onSurface,
                  ),
                ),
              ),
              StreamXBadge(
                text:
                    '${snapshot.watchedToday}/${snapshot.dailyAdLimit} TODAY',
                style: StreamXBadgeStyle.cyan,
              ),
            ],
          ),
          const SizedBox(height: StreamXSpacing.sm),
          Text(
            'Watch a short ad, the server checks it, and '
            '+${snapshot.coinsPerAd} KuroCoins land in your wallet.',
            style: StreamXTypography.bodySmall.copyWith(
              color: StreamXColors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: StreamXSpacing.md),
          if (snapshot.canWatch) ...[
            StreamXPrimaryButton(
              label:
                  'Watch Ad · +${snapshot.coinsPerAd} coins',
              icon: Icons.play_circle_outline,
              onPressed: busy ? null : () => _watch(context, ref),
              childOverride: busy
                  ? const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            color: StreamXColors.onPrimary,
                          ),
                        ),
                        SizedBox(width: StreamXSpacing.sm),
                        Text(
                          'Working…',
                          style: TextStyle(color: StreamXColors.onPrimary),
                        ),
                      ],
                    )
                  : null,
            ),
          ] else ...[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(StreamXSpacing.sm),
              decoration: const BoxDecoration(
                color: StreamXColors.glassSurfaceHigh,
                borderRadius: BorderRadius.all(
                  Radius.circular(StreamXRadius.md),
                ),
              ),
              child: Text(
                snapshot.adsRemaining <= 0
                    ? 'Daily limit reached '
                        '(${snapshot.watchedToday}/${snapshot.dailyAdLimit}). '
                        'Your bonus ads reset tomorrow.'
                    : 'Next ad available in '
                        '${snapshot.cooldownRemaining} s '
                        '(${snapshot.adsRemaining} left today).',
                style: StreamXTypography.bodySmall.copyWith(
                  color: StreamXColors.onSurfaceVariant,
                ),
              ),
            ),
          ],
          if (failureMessage != null) ...[
            const SizedBox(height: StreamXSpacing.sm),
            Text(
              failureMessage,
              style: StreamXTypography.bodySmall.copyWith(
                color: StreamXColors.error,
              ),
            ),
          ],
        ],
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: StreamXSpacing.screenMargin,
      ),
      child: Stack(
        children: [
          StreamXCard(
            padding: const EdgeInsets.all(StreamXSpacing.lg),
            child: body,
          ),
          if (_showFloating)
            Positioned(
              top: 12,
              right: 20,
              child: FloatingRewardText(
                text: '+$_bonus Coins',
                color: StreamXColors.primaryBright,
              ),
            ),
        ],
      ),
    );
  }
}
