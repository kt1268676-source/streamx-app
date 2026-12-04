import 'package:flutter/material.dart';

import '../../../app/theme/streamx_colors.dart';
import '../../../app/theme/streamx_typography.dart';
import '../../../core/constants/app_constants.dart';
import '../infrastructure/ad_link_service.dart';

/// Dismissible sponsor dialog shown before an action.
///
/// When ads are disabled or the flow is cooling down, the action runs
/// immediately with no dialog — cooldown protects the user, not the feature.
Future<T?> showInterstitialAdFlow<T>({
  required BuildContext context,
  required AdLinkService service,
  required Future<T?> Function() onContinue,
  String title = 'Support StreamX',
}) async {
  if (!service.adsAllowed || service.isCoolingDown('interstitial')) {
    return onContinue();
  }

  final NavigatorState navigator = Navigator.of(context, rootNavigator: true);
  final bool? confirmed = await showDialog<bool>(
    context: context,
    barrierDismissible: true,
    builder: (BuildContext dialogContext) => AlertDialog(
      backgroundColor: StreamXColors.surface,
      title: Text(title, style: StreamXTypography.titleMedium),
      content: Text(
        'A quick sponsor keeps StreamX free for everyone.',
        style: StreamXTypography.bodyMedium,
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => navigator.pop(false),
          child: const Text('Skip'),
        ),
        FilledButton(
          onPressed: () => navigator.pop(true),
          child: const Text('Open Sponsor & Continue'),
        ),
      ],
    ),
  );

  if (confirmed != true) return null;
  await service.showInterstitialAdFlow(flow: 'interstitial');
  return onContinue();
}

/// Rewarded unlock sheet. The link opens externally; after returning, the
/// user waits [AdLinkConfig.minAdSeconds] before claiming. The server still
/// verifies timing and TTL through `claim_ad_reward`.
Future<bool> showRewardedAdFlow({
  required BuildContext context,
  required AdLinkService service,
  required Future<bool> Function() onRewardEarned,
  Future<void> Function(Duration duration)? waitForAd,
}) async {
  if (!service.adsAllowed) return onRewardEarned();

  final NavigatorState navigator = Navigator.of(context, rootNavigator: true);
  bool waiting = false;
  bool claimed = false;

  await showModalBottomSheet<bool>(
    context: context,
    isDismissible: true,
    backgroundColor: StreamXColors.surface,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(StreamXRadius.sheet),
      ),
    ),
    builder: (BuildContext sheetContext) => StatefulBuilder(
      builder: (BuildContext context, StateSetter setState) {
        Future<void> openAd() async {
          if (waiting) return;
          setState(() => waiting = true);
          await service.showRewardedAdFlow(flow: 'rewarded');
          final Future<void> Function(Duration) wait =
              waitForAd ?? Future<void>.delayed;
          await wait(Duration(seconds: service.config.minAdSeconds));
          if (context.mounted) setState(() {});
        }

        Future<void> claim() async {
          if (!waiting || claimed) return;
          claimed = true;
          navigator.pop(true);
          await onRewardEarned();
        }

        return Padding(
          padding: const EdgeInsets.all(StreamXSpacing.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                'Watch / Open Ad to Unlock',
                style: StreamXTypography.titleMedium,
              ),
              const SizedBox(height: StreamXSpacing.sm),
              Text(
                waiting
                    ? 'Come back after the ad, then claim your reward.'
                    : 'Open the sponsor link to unlock this reward.',
                style: StreamXTypography.bodyMedium,
              ),
              const SizedBox(height: StreamXSpacing.lg),
              ElevatedButton(
                key: const Key('ad_open_button'),
                onPressed: waiting ? null : openAd,
                child: const Text('Open Ad to Unlock'),
              ),
              const SizedBox(height: StreamXSpacing.sm),
              ElevatedButton(
                key: const Key('ad_claim_button'),
                onPressed: waiting && !claimed ? claim : null,
                child: const Text('Claim reward'),
              ),
              const SizedBox(height: StreamXSpacing.sm),
              TextButton(
                onPressed: () => navigator.pop(false),
                child: const Text('Not now'),
              ),
            ],
          ),
        );
      },
    ),
  );

  return claimed;
}
