import '../domain/reward_models.dart';
import 'rewards_repository.dart';

/// Service-layer abstraction for the rewards feature.
///
/// This interface is the DI seam: UI controllers depend ONLY on it, so
/// tests inject a fake (no SupabaseClient, no backend configured).
abstract interface class RewardsService {
  /// Today's reward snapshot (claim state + streak preview + amounts).
  Future<DailyRewardStatus> getDailyRewardStatus();

  /// Atomically claims today's reward; the server decides everything.
  Future<DailyRewardClaimResult> claimDailyReward();
}

/// Supabase-backed implementation — a thin pass-through over the
/// repository (which owns the raw RPC calls).
class SupabaseRewardsService implements RewardsService {
  SupabaseRewardsService(this._repository);

  final RewardsRepository _repository;

  @override
  Future<DailyRewardStatus> getDailyRewardStatus() =>
      _repository.fetchDailyRewardStatus();

  @override
  Future<DailyRewardClaimResult> claimDailyReward() =>
      _repository.claimDailyReward();
}
