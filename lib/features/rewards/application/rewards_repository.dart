import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/reward_models.dart';

/// Raw Supabase I/O for the daily-reward RPCs.
///
/// Security notes mirrored from the SQL draft (004_rewards.sql):
///  * NO ids, dates or times are ever sent from the client — both RPCs
///    derive the user from `auth.uid()` and the calendar day from server
///    `now()` (anti time-tamper).
///  * The claim RPC is the ONLY write path to coin balances; a wallet
///    can never be forged from client-side logic (RLS + column grants).
class RewardsRepository {
  RewardsRepository(this._client);

  final SupabaseClient _client;

  /// Today's reward snapshot from `daily_reward_status()` jsonb.
  Future<DailyRewardStatus> fetchDailyRewardStatus() async {
    final Object? payload = await _client.rpc('daily_reward_status');
    return DailyRewardStatus.fromMap(_asJson(payload));
  }

  /// Atomically claims today's reward via `claim_daily_reward()`.
  /// Duplicate/racing calls come back as `already_claimed` — never
  /// thrown, never doubled.
  Future<DailyRewardClaimResult> claimDailyReward() async {
    final Object? payload = await _client.rpc('claim_daily_reward');
    return DailyRewardClaimResult.fromMap(_asJson(payload));
  }

  static Map<String, dynamic> _asJson(Object? payload) {
    if (payload is Map<String, dynamic>) return payload;
    throw StateError(
      'Unexpected daily-reward RPC payload: ${payload.runtimeType}. '
      'Is schema 004_rewards.sql applied?',
    );
  }
}
