import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/ads_providers.dart';
import '../../auth/application/auth_controller.dart';
import '../domain/ad_models.dart';
import '../infrastructure/adsterra_rewarded_player.dart';
import 'ad_reward_service.dart';

/// Lifecycle of one rewarded-ad → coins round trip.
sealed class AdRewardState {
  const AdRewardState();
}

final class AdRewardIdle extends AdRewardState {
  const AdRewardIdle();
}

/// Server session started (+ ad loading/showing).
final class AdRewardPreparing extends AdRewardState {
  const AdRewardPreparing();
}

/// Ad completed on device; the server claim is in flight.
final class AdRewardClaiming extends AdRewardState {
  const AdRewardClaiming();
}

final class AdRewardSuccess extends AdRewardState {
  const AdRewardSuccess({required this.result});

  /// Server verdict with the credited coins + new balance.
  final AdRewardClaimResult result;
}

final class AdRewardFailure extends AdRewardState {
  const AdRewardFailure({required this.message});

  final String message;
}

/// Orchestrates: server session → device ad → server claim.
///
/// The coins are credited ONLY by the server (`claim_ad_reward` RPC
/// validates the session, limits and cooldown). Flutter's "ad finished"
/// word is nothing more than a trigger for that claim — and even then
/// the server can refuse. Both seams ([adRewardService] and
/// [adPlayer]) are virtual so tests drive every path without a
/// Supabase client or the device-side ad player.
class AdRewardController extends Notifier<AdRewardState> {
  @override
  AdRewardState build() => const AdRewardIdle();

  RewardedAdPlayer get adPlayer => ref.read(rewardedAdPlayerProvider);
  AdRewardService get adRewardService => ref.read(adRewardServiceProvider);

  Future<bool> earnReward() async {
    state = const AdRewardPreparing();
    try {
      // 1) Server-side eligibility gate (daily limit + cooldown).
      final AdSessionTicket ticket = await adRewardService.startAdSession();
      if (!ticket.ready) {
        state = AdRewardFailure(message: _ticketMessage(ticket));
        return false;
      }

      // 2) Device-side ad playback (sandbox test unit in dev).
      final RewardedAdOutcome outcome = await adPlayer.showRewardedAd(
        adUnitId: kTestRewardedAdUnitId,
      );
      if (outcome != RewardedAdOutcome.completed) {
        // No claim: the server session just expires — zero coins.
        state = AdRewardFailure(
          message: switch (outcome) {
            RewardedAdOutcome.dismissed =>
              'The ad was closed early. Watch it to the end to earn '
                  'coins.',
            RewardedAdOutcome.unavailable =>
              'No ad available right now. Try again in a bit.',
            RewardedAdOutcome.failed =>
              'The ad failed to play. Try again in a bit.',
            RewardedAdOutcome.completed => '',
          },
        );
        return false;
      }

      // 3) Server-side claim/validation → coin credit.
      state = const AdRewardClaiming();
      final AdRewardClaimResult result = await adRewardService
          .claimAdReward(ticket.sessionId!);
      if (!result.rewarded) {
        state = AdRewardFailure(message: _claimMessage(result));
        return false;
      }

      state = AdRewardSuccess(result: result);

      // Wallet + limits changed SERVER-SIDE: refresh snapshot + push
      // the new balance app-wide (no client-side coin writes ever).
      ref.invalidate(adRewardStatusProvider);
      await ref.read(authControllerProvider.notifier).refreshProfile();
      return true;
    } on StateError {
      state = const AdRewardFailure(
        message:
            'Supabase is not configured yet. Add your project URL and '
            'anon key to .env first.',
      );
      return false;
    } on Object {
      state = const AdRewardFailure(
        message: 'The reward could not be handed out. No coins were '
            'lost — try again shortly.',
      );
      return false;
    }
  }

  String _ticketMessage(AdSessionTicket ticket) {
    if (ticket.status == 'limit_reached') {
      return 'Daily limit reached '
          '(${ticket.watchedToday}/${ticket.dailyAdLimit} '
          'ads watched today). Come back tomorrow.';
    }
    final int retry = ticket.retryAfterSeconds ?? 0;
    return 'Next ad available in $retry s.';
  }

  String _claimMessage(AdRewardClaimResult result) {
    switch (result.status) {
      case 'already_claimed':
        return 'This ad session was already claimed.';
      case 'limit_reached':
        return 'Daily limit reached — come back tomorrow.';
      case 'session_expired':
        return 'The ad session expired before it was claimed. Watch the '
            'ad again.';
      case 'too_fast':
        return 'This claim looked too fast to have watched an ad.';
      case 'invalid_session':
        return 'The ad session is no longer valid. Watch the ad again.';
      case 'rewarded':
        return '';
      default:
        return 'The reward was not granted. Try again shortly.';
    }
  }
}
