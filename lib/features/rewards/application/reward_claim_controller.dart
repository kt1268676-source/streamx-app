import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/rewards_providers.dart';
import '../../auth/application/auth_controller.dart';
import '../domain/reward_models.dart';
import 'rewards_service.dart';

/// Lifecycle of the daily-reward claim action (one-shot, like the auth
/// submits). Rendered by the claim button; success also drives the
/// app-wide balance refresh.
sealed class RewardClaimState {
  const RewardClaimState();
}

final class RewardClaimIdle extends RewardClaimState {
  const RewardClaimIdle();
}

final class RewardClaimSubmitting extends RewardClaimState {
  const RewardClaimSubmitting();
}

final class RewardClaimSuccess extends RewardClaimState {
  const RewardClaimSuccess({required this.result});

  /// Server verdict — including the `already_claimed` case, which is a
  /// SUCCESS response (server-side dedupe), not an application error.
  final DailyRewardClaimResult result;
}

final class RewardClaimFailure extends RewardClaimState {
  const RewardClaimFailure({required this.message});

  final String message;
}

/// Claims today's daily reward.
///
/// Depends ONLY on the [RewardsService] abstraction (DI seam — tests
/// override the getter with a fake), never on the Supabase client.
/// After a successful claim it invalidates [rewardStatusProvider] and
/// calls the auth controller's profile refresh, so the new coin balance
/// propagates cleanly app-wide (Profile tab included).
class RewardClaimController extends Notifier<RewardClaimState> {
  @override
  RewardClaimState build() => const RewardClaimIdle();

  /// Virtual service accessor — the seam test fakes override.
  RewardsService get rewardsService => ref.read(rewardsServiceProvider);

  Future<bool> claim() async {
    state = const RewardClaimSubmitting();
    try {
      final DailyRewardClaimResult result =
          await rewardsService.claimDailyReward();

      state = RewardClaimSuccess(result: result);

      // Coins changed server-side: refetch the reward snapshot...
      ref.invalidate(rewardStatusProvider);
      // ...and push the new wallet balance everywhere (KuroCoins card,
      // profile tab). The server said `already_claimed`? Nothing
      // changed, but the refresh is harmless & keeps state coherent.
      await ref.read(authControllerProvider.notifier).refreshProfile();
      return true;
    } on StateError {
      state = const RewardClaimFailure(
        message:
            'Supabase is not configured yet. Add your project URL and '
            'anon key to .env first.',
      );
      return false;
    } on Object {
      state = const RewardClaimFailure(
        message:
            'Could not claim the reward. Check your connection and try '
            'again.',
      );
      return false;
    }
  }
}
