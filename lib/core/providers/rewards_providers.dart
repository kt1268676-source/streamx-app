import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/rewards/application/reward_claim_controller.dart';
import '../../features/rewards/application/rewards_repository.dart';
import '../../features/rewards/application/rewards_service.dart';
import '../../features/rewards/domain/reward_models.dart';
import 'backend_providers.dart';

/// Daily-reward repository access — raw RPC I/O only.
final Provider<RewardsRepository> rewardsRepositoryProvider =
    Provider<RewardsRepository>((ref) {
  return RewardsRepository(ref.watch(supabaseClientProvider));
});

/// Service abstraction (DI seam): UI code depends on [RewardsService],
/// never on the Supabase client — tests swap in a fake.
final Provider<RewardsService> rewardsServiceProvider =
    Provider<RewardsService>((ref) {
  return SupabaseRewardsService(ref.watch(rewardsRepositoryProvider));
});

/// Today's reward snapshot for the Rewards tab: claim state, streak
/// preview, configured amounts, server balance. First failure surfaces
/// per render (ErrorView with retry via `invalidate`).
final FutureProvider<DailyRewardStatus> rewardStatusProvider =
    FutureProvider<DailyRewardStatus>((ref) {
  return ref.watch(rewardsServiceProvider).getDailyRewardStatus();
});

/// One-shot claim action state (idle → submitting → success/failure).
final NotifierProvider<RewardClaimController, RewardClaimState>
    rewardClaimControllerProvider = NotifierProvider<RewardClaimController,
        RewardClaimState>(RewardClaimController.new);
