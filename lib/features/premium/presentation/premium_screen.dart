import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/streamx_colors.dart';
import '../../../app/theme/streamx_typography.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/providers/ads_providers.dart';
import '../../../core/providers/backend_providers.dart';
import '../../ads/presentation/ad_presentation.dart';
import '../../../core/providers/vip_providers.dart';
import '../../../core/widgets/state_views.dart';
import '../../../core/widgets/streamx_buttons.dart';
import '../../../core/widgets/streamx_card.dart';
import '../../../core/widgets/streamx_chips.dart';
import '../../../core/widgets/streamx_logo.dart';
import '../../../core/widgets/premium_motion.dart';
import '../../../core/widgets/reward_animations.dart';
import '../../../core/feedback/feedback_service.dart';
import '../../auth/application/auth_controller.dart';
import '../../auth/domain/user_profile.dart';
import '../../vip/application/vip_redeem_controller.dart';
import '../../vip/domain/vip_models.dart';

/// Premium tab — coins → VIP redemption store.
///
/// State coverage: loading → error (retry) → packages (each with an
/// affordable/disabled redeem action + submitting spinner) → success
/// (snackbar + app-wide profile refresh so balance AND the VIP window
/// update everywhere, Profile tab included). With backend off it
/// degrades to a setup panel. Security: the client only ever requests
/// a package id — the server RPC does all balance/expiry math.
class PremiumScreen extends ConsumerWidget {
  const PremiumScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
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
            const _VipStatusCard(),
            const SizedBox(height: StreamXSpacing.md),
            if (!backendReady)
              const _SetupPanel()
            else
              const _PackagesSection(),
            const SizedBox(height: StreamXSpacing.lg),
          ],
        ),
      ),
    );
  }
}

/// Wallet + VIP window card. Reads the signed-in profile so a
/// redemption's server-side debit/extension is reflected instantly
/// (auth controller refresh on success).
class _VipStatusCard extends ConsumerStatefulWidget {
  const _VipStatusCard();

  @override
  ConsumerState<_VipStatusCard> createState() => _VipStatusCardState();
}

class _VipStatusCardState extends ConsumerState<_VipStatusCard> {
  String _formatDate(DateTime date) {
    final DateTime utc = date.toUtc();
    String two(int value) => value.toString().padLeft(2, '0');
    return '${utc.year}-${two(utc.month)}-${two(utc.day)}';
  }

  @override
  Widget build(BuildContext context) {
    final AuthStatus status = ref.watch(authControllerProvider);
    final UserProfile? profile = switch (status) {
      AuthSignedIn(:final profile?) => profile,
      _ => null,
    };

    final int? coins = profile?.coins;
    final bool isVip = profile?.isPremium ?? false;
    final DateTime? vipUntil = profile?.premiumUntil;

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: StreamXSpacing.screenMargin,
      ),
      // Stitch VIP wallet treatment: glass surface with a violet→cyan
      // aura gradient and the active-strength rim.
      child: Container(
        padding: const EdgeInsets.all(StreamXSpacing.lg),
        decoration: BoxDecoration(
          color: StreamXColors.surface,
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0x2E8B5CF6), Color(0x0006B6D4), Color(0x2E06B6D4)],
          ),
          borderRadius: const BorderRadius.all(
            Radius.circular(StreamXRadius.card),
          ),
          border: Border.all(color: StreamXColors.activeBorder),
          boxShadow: const [
            BoxShadow(
              color: Color(0x408B5CF6),
              blurRadius: 24,
              offset: Offset(0, 8),
              spreadRadius: -8,
            ),
          ],
        ),
        child: Stack(
          children: [
            GoldShimmer(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      CrownFloat(size: 56),
                      const SizedBox(width: StreamXSpacing.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            AnimatedCoinCount(
                              value: coins ?? 0,
                              color: StreamXColors.primaryBright,
                            ),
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
                      StreamXBadge(
                        text: isVip ? 'VIP ACTIVE' : 'FREE PLAN',
                        style: isVip
                            ? StreamXBadgeStyle.violet
                            : StreamXBadgeStyle.cyan,
                        filled: true,
                      ),
                    ],
                  ),
                  if (isVip && vipUntil != null) ...[
                    const SizedBox(height: StreamXSpacing.sm),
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
                        'Premium access active until '
                        '${_formatDate(vipUntil)} (UTC). Redeeming again adds '
                        'more days from that date.',
                        style: StreamXTypography.bodySmall.copyWith(
                          color: StreamXColors.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                  if (isVip) ...[
                    const SizedBox(height: StreamXSpacing.sm),
                    PremiumActivatedBadge(label: 'PREMIUM ACTIVATED'),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Graceful backend-off degradation (no .env yet).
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
                Icons.workspace_premium_outlined,
                size: 28,
                color: StreamXColors.primaryBright,
              ),
            ),
            const SizedBox(height: StreamXSpacing.md),
            Text(
              'VIP needs a connected backend',
              style: StreamXTypography.headlineSmall.copyWith(
                color: StreamXColors.onSurface,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: StreamXSpacing.xs),
            Text(
              'Add SUPABASE_URL and SUPABASE_ANON_KEY to .env, then trade '
              'KuroCoins for premium access in complete packages.',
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

/// The redemption catalog section: packages provider state coverage.
class _PackagesSection extends ConsumerWidget {
  const _PackagesSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<VipPackage>> packages = ref.watch(
      vipPackagesProvider,
    );

    Widget body;
    if (packages.isLoading && packages.value == null) {
      body = const LoadingView(title: 'Loading VIP packages');
    } else if (packages.hasError) {
      body = ErrorView(
        title: 'Could not load VIP packages',
        subtitle: describeError(packages.error),
        onRetry: () => ref.invalidate(vipPackagesProvider),
      );
    } else {
      final List<VipPackage> items = packages.value ?? const <VipPackage>[];
      if (items.isEmpty) {
        body = const EmptyView(
          icon: Icons.card_giftcard_outlined,
          title: 'No packages right now',
          subtitle: 'The catalog is empty — check back soon.',
        );
      } else {
        body = Column(
          children: [
            for (final VipPackage package in items) ...[
              _PackageCard(package: package),
              const SizedBox(height: StreamXSpacing.sm),
            ],
          ],
        );
      }
    }

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: StreamXSpacing.screenMargin,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          StreamXSectionHeader(
            title: 'Redeem VIP',
            subtitle: 'Trade KuroCoins for premium access',
          ),
          const SizedBox(height: StreamXSpacing.sm),
          body,
        ],
      ),
    );
  }
}

/// One redeemable package with its atomic redeem action.
class _PackageCard extends ConsumerStatefulWidget {
  const _PackageCard({required this.package});

  final VipPackage package;

  @override
  ConsumerState<_PackageCard> createState() => _PackageCardState();
}

class _PackageCardState extends ConsumerState<_PackageCard> {
  bool _celebrating = false;

  Future<void> _redeem(BuildContext context, WidgetRef ref) async {
    final bool? redeemed = await showInterstitialAdFlow<bool>(
      context: context,
      service: ref.read(adLinkServiceProvider),
      onContinue: () => ref
          .read(vipRedeemControllerProvider.notifier)
          .redeem(widget.package.id),
    );
    if (redeemed == null || !context.mounted) return;

    if (redeemed) {
      ref.read(feedbackServiceProvider).trigger(FeedbackType.premiumUnlock);
      setState(() => _celebrating = true);
    }

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          redeemed
              ? 'VIP unlocked! ${widget.package.vipDays} premium days added to '
                  'your account.'
              : 'Redemption not completed. No coins were spent.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final VipPackage package = widget.package;
    final VipRedeemState redeemState = ref.watch(vipRedeemControllerProvider);
    final bool submitting = redeemState is VipRedeemSubmitting;
    final String? failureMessage =
        redeemState is VipRedeemFailure ? redeemState.message : null;

    final AuthStatus authStatus = ref.watch(authControllerProvider);
    final UserProfile? profile = switch (authStatus) {
      AuthSignedIn(:final profile?) => profile,
      _ => null,
    };
    final int? coins = profile?.coins;
    final bool affordable = coins != null && coins >= package.coinCost;

    return Stack(
      children: [
        Container(
          padding: const EdgeInsets.all(StreamXSpacing.md),
          decoration: BoxDecoration(
            color: StreamXColors.surface,
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color(0x2E8B5CF6),
                Color(0x00FFFFFF),
                Color(0x1A06B6D4),
              ],
            ),
            borderRadius: const BorderRadius.all(
              Radius.circular(StreamXRadius.card),
            ),
            border: Border.fromBorderSide(
              const BorderSide(color: StreamXColors.glassBorder),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      package.title,
                      style: StreamXTypography.titleMedium.copyWith(
                        color: StreamXColors.onSurface,
                      ),
                    ),
                  ),
                  StreamXBadge(
                    text: '${package.vipDays} DAYS',
                    style: StreamXBadgeStyle.cyan,
                  ),
                ],
              ),
              const SizedBox(height: StreamXSpacing.sm),
              Text(
                '${package.coinCost} KuroCoins · ${package.vipDays} days of '
                'premium access',
                style: StreamXTypography.bodySmall.copyWith(
                  color: StreamXColors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: StreamXSpacing.md),
              StreamXPrimaryButton(
                label: 'Redeem for ${package.coinCost} coins',
                icon: Icons.workspace_premium_outlined,
                onPressed: affordable && !submitting
                    ? () => _redeem(context, ref)
                    : null,
              ),
              if (!affordable && coins != null) ...[
                const SizedBox(height: StreamXSpacing.xs),
                Text(
                  'Need ${package.coinCost - coins} more KuroCoins — claim your '
                  'daily reward in the Rewards tab.',
                  style: StreamXTypography.bodySmall.copyWith(
                    color: StreamXColors.textMuted,
                  ),
                ),
              ],
              if (failureMessage != null) ...[
                const SizedBox(height: StreamXSpacing.xs),
                Text(
                  failureMessage,
                  style: StreamXTypography.bodySmall.copyWith(
                    color: StreamXColors.error,
                  ),
                ),
              ],
            ],
          ),
        ),
        if (_celebrating)
          Builder(
            builder: (context) {
              // Celebration burst is positioned absolutely but needs a
              // bounded parent. Stack with Positioned.fill ensures the
              // CustomPainter has valid bounds.
              return Positioned.fill(
                child: CelebrationBurst(playing: _celebrating),
              );
            },
          ),
      ],
    );
  }
}
