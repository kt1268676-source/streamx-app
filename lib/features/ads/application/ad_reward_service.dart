import '../domain/ad_models.dart';
import 'ad_reward_repository.dart';

/// Service-layer abstraction for rewarded-ad rewards.
///
/// This interface is the DI seam: UI controllers depend ONLY on it, so
/// tests inject a fake (no SupabaseClient, no backend configured).
abstract interface class AdRewardService {
  /// Rewards-tab snapshot (limits + cooldown + balance).
  Future<AdRewardStatus> getAdRewardStatus();

  /// Opens a server-side session; returns the no-op verdicts the server
  /// sends when limits/cooldowns block a new ad.
  Future<AdSessionTicket> startAdSession();

  /// Claims the reward AFTER the device-side ad completed — the server
  /// still validates the session before crediting anything.
  Future<AdRewardClaimResult> claimAdReward(String sessionId);
}

/// Supabase-backed implementation — thin pass-through over the
/// repository (which owns the raw RPC calls).
class SupabaseAdRewardService implements AdRewardService {
  SupabaseAdRewardService(this._repository);

  final AdRewardRepository _repository;

  @override
  Future<AdRewardStatus> getAdRewardStatus() =>
      _repository.fetchAdRewardStatus();

  @override
  Future<AdSessionTicket> startAdSession() => _repository.startAdSession();

  @override
  Future<AdRewardClaimResult> claimAdReward(String sessionId) =>
      _repository.claimAdReward(sessionId);
}
