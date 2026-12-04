import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/ad_models.dart';

/// Raw Supabase I/O for rewarded-ad rewards.
///
/// Security notes mirrored from the SQL draft (006_rewarded_ads.sql):
///  * The client sends NEVER an amount or a limit — the RPCs derive
///    everything from `ad_config`, `auth.uid()` and server `now()`.
///  * `claim_ad_reward` is the sole path that credits coins for ads;
///    "the ad finished on device" alone earns nothing (session validity,
///    TTL window, sanity floor and daily limits are all re-validated
///    server-side and atomically).
class AdRewardRepository {
  AdRewardRepository(this._client);

  final SupabaseClient _client;

  /// Rewards-tab snapshot (limits + cooldown + balance).
  Future<AdRewardStatus> fetchAdRewardStatus() async {
    final Object? payload = await _client.rpc('ad_reward_status');
    return AdRewardStatus.fromMap(_asJson(payload));
  }

  /// Opens a server-side ad session (rejects via jsonb when the daily
  /// limit is closed or the cooldown runs).
  Future<AdSessionTicket> startAdSession() async {
    final Object? payload = await _client.rpc('start_ad_session');
    return AdSessionTicket.fromMap(_asJson(payload));
  }

  /// Claims the reward for a completed session. Duplicate/racing or
  /// expired claims come back as safe jsonb verdicts, never double
  /// credits.
  Future<AdRewardClaimResult> claimAdReward(String sessionId) async {
    final Object? payload = await _client.rpc(
      'claim_ad_reward',
      params: <String, dynamic>{'p_session_id': sessionId},
    );
    return AdRewardClaimResult.fromMap(_asJson(payload));
  }

  static Map<String, dynamic> _asJson(Object? payload) {
    if (payload is Map<String, dynamic>) return payload;
    throw StateError(
      'Unexpected ad-reward RPC payload: ${payload.runtimeType}. '
      'Is schema 006_rewarded_ads.sql applied?',
    );
  }
}
