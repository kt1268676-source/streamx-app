/// Rewarded-ad domain models (Phase 11).
library;

/// jsonb mirrors of the `ad_reward_status` / `start_ad_session` /
/// `claim_ad_reward` RPC payloads. Every decisive value (reward sizes,
/// daily limits, cooldowns, session validity) is PRODUCED SERVER-SIDE;
/// these models only mirror what the server says — a client's word that
/// an ad finished can never credit coins.

/// Rewards-tab snapshot from `ad_reward_status`.
class AdRewardStatus {
  const AdRewardStatus({
    required this.canWatch,
    required this.coinsPerAd,
    required this.dailyAdLimit,
    required this.watchedToday,
    required this.adsRemaining,
    required this.cooldownRemaining,
    required this.newBalance,
  });

  /// `false` = daily limit reached or inside the cooldown window.
  final bool canWatch;

  final int coinsPerAd;
  final int dailyAdLimit;
  final int watchedToday;
  final int adsRemaining;

  /// Seconds until the cooldown window opens (0 when not cooling).
  final int cooldownRemaining;

  final int newBalance;

  factory AdRewardStatus.fromMap(Map<String, dynamic> map) {
    return AdRewardStatus(
      canWatch: map['can_watch'] as bool? ?? false,
      coinsPerAd: _readInt(map['coins_per_ad']),
      dailyAdLimit: _readInt(map['daily_ad_limit']),
      watchedToday: _readInt(map['watched_today']),
      adsRemaining: _readInt(map['ads_remaining']),
      cooldownRemaining: _readInt(map['cooldown_remaining']),
      newBalance: _readInt(map['new_balance']),
    );
  }
}

/// Result of `start_ad_session`. Anything but `ready` is a terminal
/// no-op verdict (the server closed today's quota or is cooling down).
class AdSessionTicket {
  const AdSessionTicket({
    required this.ready,
    required this.status,
    required this.coinsPerAd,
    required this.dailyAdLimit,
    required this.watchedToday,
    required this.newBalance,
    this.sessionId,
    this.ttlSeconds,
    this.retryAfterSeconds,
  });

  final bool ready;
  final String status;

  /// Server-generated session id (only when ready).
  final String? sessionId;
  final int? ttlSeconds;
  final int? retryAfterSeconds;

  final int coinsPerAd;
  final int dailyAdLimit;
  final int watchedToday;
  final int newBalance;

  factory AdSessionTicket.fromMap(Map<String, dynamic> map) {
    final String status = map['status'] as String? ?? '';
    switch (status) {
      case 'ready':
      case 'cooldown':
      case 'limit_reached':
        break;
      case '':
        throw ArgumentError.value(
          map,
          'status',
          'start_ad_session payload had no status field.',
        );
      default:
        throw ArgumentError.value(
          status,
          'status',
          'Unknown ad-session status.',
        );
    }

    final bool ready = status == 'ready';
    final Object? sessionId = map['session_id'];
    if (ready && (sessionId is! String || sessionId.isEmpty)) {
      throw ArgumentError.value(
        sessionId,
        'session_id',
        'A ready ad session must carry a server-generated id.',
      );
    }

    return AdSessionTicket(
      ready: ready,
      status: status,
      sessionId: sessionId as String?,
      ttlSeconds: _readOptionalInt(map['ttl_seconds']),
      retryAfterSeconds: _readOptionalInt(map['retry_after_seconds']),
      coinsPerAd: _readInt(map['coins_per_ad']),
      dailyAdLimit: _readInt(map['daily_ad_limit']),
      watchedToday: _readInt(map['watched_today']),
      newBalance: _readInt(map['new_balance']),
    );
  }
}

/// Result of `claim_ad_reward`. `rewarded` is true ONLY for the server
/// verdict `rewarded` — the wallet credit happened inside that RPC.
class AdRewardClaimResult {
  const AdRewardClaimResult({
    required this.rewarded,
    required this.status,
    required this.newBalance,
    this.coinsAwarded,
    this.watchedToday,
    this.dailyAdLimit,
  });

  final bool rewarded;
  final String status;

  /// Coins credited server-side (null unless rewarded).
  final int? coinsAwarded;
  final int? watchedToday;
  final int? dailyAdLimit;

  final int newBalance;

  factory AdRewardClaimResult.fromMap(Map<String, dynamic> map) {
    final String status = map['status'] as String? ?? '';
    switch (status) {
      case 'rewarded':
      case 'already_claimed':
      case 'limit_reached':
      case 'session_expired':
      case 'invalid_session':
      case 'too_fast':
        break;
      case '':
        throw ArgumentError.value(
          map,
          'status',
          'claim_ad_reward payload had no status field.',
        );
      default:
        throw ArgumentError.value(
          status,
          'status',
          'Unknown ad-claim status.',
        );
    }

    return AdRewardClaimResult(
      rewarded: status == 'rewarded',
      status: status,
      coinsAwarded: _readOptionalInt(map['coins_awarded']),
      watchedToday: _readOptionalInt(map['watched_today']),
      dailyAdLimit: _readOptionalInt(map['daily_ad_limit']),
      newBalance: _readInt(map['new_balance']),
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
  throw ArgumentError.value(value, 'ad number', 'Not a valid integer.');
}

int? _readOptionalInt(Object? value) {
  if (value == null) return null;
  return _readInt(value);
}
