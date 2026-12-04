import 'package:supabase_flutter/supabase_flutter.dart';

/// V4.2 economy RPC I/O. Every mutation lives in server-side
/// SECURITY DEFINER Postgres functions — the client can only call the
/// RPC, never inflate balances or bypass daily caps.
class EconomyRepository {
  const EconomyRepository(this._client);

  final SupabaseClient _client;

  /// Validates a redeem code. Server grants 3-day premium (99%) or
  /// lifetime access (1%) and logs the redemption.
  Future<Map<String, dynamic>> redeemCode(String code) async {
    final Object? result = await _client.rpc(
      'redeem_code',
      params: <String, dynamic>{'p_code': code},
    );
    return Map<String, dynamic>.from(result as Map<dynamic, dynamic>);
  }

  /// Server-side spin: max 5/day, weighted profit-first matrix,
  /// cost mode 'coins' (20 KuroCoins) or 'ad' (recent verified claim).
  ///
  /// `p_fallback` is sent explicitly: two `spin_wheel` overloads exist in
  /// Postgres (1-arg and 2-arg) and PostgREST otherwise cannot pick one,
  /// failing the call before the function runs.
  Future<Map<String, dynamic>> spinWheel(String costMode) async {
    final Object? result = await _client.rpc(
      'spin_wheel',
      params: <String, dynamic>{
        'p_cost_mode': costMode,
        'p_fallback': false,
      },
    );
    if (result == null) {
      return <String, dynamic>{'error': 'rpc_unavailable'};
    }
    return Map<String, dynamic>.from(result as Map<dynamic, dynamic>);
  }

  /// 7-day streak check-in (Day 1: 5 coins … Day 7: 100 coins).
  Future<Map<String, dynamic>> dailyCheckin() async {
    final Object? result = await _client.rpc('daily_checkin');
    return Map<String, dynamic>.from(result as Map<dynamic, dynamic>);
  }

  /// Spins already used today (client display only — the server still
  /// enforces the hard cap).
  Future<int> spinsToday() async {
    final DateTime midnight = DateTime.now();
    final DateTime start = DateTime(
      midnight.year,
      midnight.month,
      midnight.day,
    );
    final List<dynamic> rows = await _client
        .from('spin_history')
        .select('id')
        .gte('created_at', start.toIso8601String());
    return rows.length;
  }

  /// Today's check-in row (null when not checked in yet).
  Future<Map<String, dynamic>?> todayCheckin() async {
    final DateTime now = DateTime.now();
    final String today =
        '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    final List<dynamic> rows = await _client
        .from('daily_checkins')
        .select('streak_day, coins')
        .eq('checkin_date', today)
        .limit(1);
    if (rows.isEmpty) return null;
    return Map<String, dynamic>.from(rows.first as Map<dynamic, dynamic>);
  }
}
