/// Daily-reward domain models (Phase 9).
///
/// Both are parsed from the jsonb payloads returned by the
/// `daily_reward_status` / `claim_daily_reward` Supabase RPCs. Every
/// value that decides eligibility (calendar day, streak, amounts) is
/// PRODUCED SERVER-SIDE; these models only mirror the server snapshot —
/// the mobile clock is never trusted for reward math.

/// jsonb → [DailyRewardStatus] / [DailyRewardClaimResult] parsers.
library;

/// Snapshot of today's reward state from `daily_reward_status()` —
/// the Rewards tab renders exactly this (all four UI states derive
/// from it: loading / error / claimed / available).
class DailyRewardStatus {
  const DailyRewardStatus({
    required this.claimedToday,
    required this.serverDate,
    required this.currentStreak,
    required this.nextStreak,
    required this.nextCoins,
    required this.baseCoins,
    required this.streakBonusCoins,
    required this.minStreakForBonus,
    required this.newBalance,
    required this.nextClaimAt,
  });

  /// `true` when today's UTC calendar day was already claimed.
  final bool claimedToday;

  /// Server-computed UTC calendar day (`now() at time zone 'utc'`).
  final DateTime serverDate;

  /// Streak that is currently alive (0 if the chain is broken).
  final int currentStreak;

  /// The streak a claim today would produce.
  final int nextStreak;

  /// Coins a claim today would earn (base + streak bonus when earned).
  final int nextCoins;

  // Server-configurable knobs (reward_config, admin-only writes).
  final int baseCoins;
  final int streakBonusCoins;
  final int minStreakForBonus;

  /// Server-known wallet balance — safe fallback for the balance card.
  final int newBalance;

  /// Start of the next UTC day (the next-claim window opening).
  final DateTime nextClaimAt;

  bool get isClaimable => !claimedToday;

  /// Whether the streak bonus is earned by claiming today.
  bool get bonusAppliesNext => nextStreak >= minStreakForBonus;

  /// Display-only countdown to the next claim window. The device clock
  /// is used ONLY to render this timer — server-side rules decide all
  /// eligibility (anti time-tamper contract).
  Duration timeUntilNextReward({DateTime? nowUtc}) {
    return nextClaimAt.difference(nowUtc ?? DateTime.now().toUtc());
  }

  factory DailyRewardStatus.fromMap(Map<String, dynamic> map) {
    final String status = map['status'] as String? ?? '';
    final bool claimed;
    switch (status) {
      case 'available':
        claimed = false;
      case 'already_claimed':
        claimed = true;
      case '':
        throw ArgumentError.value(
          map,
          'status',
          'daily_reward_status payload had no status field.',
        );
      default:
        throw ArgumentError.value(
          status,
          'status',
          'Unknown daily-reward status.',
        );
    }

    return DailyRewardStatus(
      claimedToday: claimed || (map['claimed_today'] as bool? ?? false),
      serverDate: _parseUtcDate(map['server_date']),
      currentStreak: _readInt(map['current_streak']),
      nextStreak: _readInt(map['next_streak']),
      nextCoins: _readInt(map['next_coins']),
      baseCoins: _readInt(map['base_coins']),
      streakBonusCoins: _readInt(map['streak_bonus_coins']),
      minStreakForBonus: _readInt(map['min_streak_for_bonus']),
      newBalance: _readInt(map['new_balance']),
      nextClaimAt: _parseUtcTimestamp(map['next_claim_at']),
    );
  }
}

/// Result of an atomic `claim_daily_reward()` call. The server is the
/// single decider: a client can never claim twice for one day — racing
/// or repeated calls come back as `already_claimed`.
class DailyRewardClaimResult {
  const DailyRewardClaimResult({
    required this.claimed,
    required this.claimDate,
    required this.coinsAwarded,
    required this.streak,
    required this.newBalance,
    required this.nextClaimAt,
  });

  /// `false` when the server reports the day was already claimed.
  final bool claimed;

  final DateTime claimDate;
  final int coinsAwarded;
  final int streak;

  /// Wallet balance AFTER this claim's server-side credit.
  final int newBalance;

  final DateTime nextClaimAt;

  bool get alreadyClaimed => !claimed;

  factory DailyRewardClaimResult.fromMap(Map<String, dynamic> map) {
    final String status = map['status'] as String? ?? '';
    final bool claimed;
    switch (status) {
      case 'claimed':
        claimed = true;
      case 'already_claimed':
        claimed = false;
      case '':
        throw ArgumentError.value(
          map,
          'status',
          'claim_daily_reward payload had no status field.',
        );
      default:
        throw ArgumentError.value(status, 'status', 'Unknown claim status.');
    }

    return DailyRewardClaimResult(
      claimed: claimed,
      claimDate: _parseUtcDate(map['claim_date']),
      coinsAwarded: _readInt(map['coins_awarded']),
      streak: _readInt(map['streak']),
      newBalance: _readInt(map['new_balance']),
      nextClaimAt: _parseUtcTimestamp(map['next_claim_at']),
    );
  }
}

int _readInt(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) {
    final int? parsed = int.tryParse(value);
    if (parsed != null) return parsed;
  }
  throw ArgumentError.value(value, 'reward number', 'Not a valid integer.');
}

/// Server date strings are bare 'YYYY-MM-DD' UTC calendar days. Dart
/// parses date-only strings in the LOCAL timezone — normalize them to
/// that calendar day's UTC midnight so comparisons stay
/// timezone-independent on every device.
DateTime _parseUtcDate(Object? value) {
  final DateTime? parsed = value is String ? DateTime.tryParse(value) : null;
  if (parsed == null) {
    throw ArgumentError.value(value, 'date', 'Not a valid server date.');
  }
  return DateTime.utc(parsed.year, parsed.month, parsed.day);
}

DateTime _parseUtcTimestamp(Object? value) {
  final DateTime? parsed = value is String ? DateTime.tryParse(value) : null;
  if (parsed == null) {
    throw ArgumentError.value(
      value,
      'timestamp',
      'Not a valid server timestamp.',
    );
  }
  return parsed.toUtc();
}
