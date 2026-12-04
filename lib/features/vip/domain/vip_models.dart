/// VIP / premium redemption domain models (Phase 10).
///
/// Mirrors the jsonb emitted by the `redeem_vip` Supabase RPC and the
/// `vip_packages` catalog rows. Every decisive value (cost, duration,
/// balance, expiry) is produced SERVER-SIDE; these models only mirror
/// the server's verdict — the client can never influence redemption
/// math, only request a package id.
library;

/// One redeemable VIP package (admin-configured in `vip_packages`).
class VipPackage {
  const VipPackage({
    required this.id,
    required this.title,
    required this.coinCost,
    required this.vipDays,
    required this.sortOrder,
    required this.isActive,
  });

  final String id;
  final String title;

  /// Coins charged for [vipDays] of premium access.
  final int coinCost;
  final int vipDays;

  final int sortOrder;
  final bool isActive;

  factory VipPackage.fromMap(Map<String, dynamic> map) {
    final Object? id = map['id'];
    if (id is! String || id.isEmpty) {
      throw ArgumentError.value(id, 'id', 'VIP package id missing.');
    }

    return VipPackage(
      id: id,
      title: (map['title'] as String?) ?? id,
      coinCost: _readPositiveInt(map['coin_cost'], 'coin_cost'),
      vipDays: _readPositiveInt(map['vip_days'], 'vip_days'),
      sortOrder: (map['sort_order'] as num?)?.toInt() ?? 0,
      isActive: map['is_active'] as bool? ?? false,
    );
  }
}

/// Server verdict of an atomic `redeem_vip(package_id)` call. The two
/// outcomes share one parser so a duplicate race or an insufficient
/// wallet can never be misread as a success.
class VipRedeemResult {
  const VipRedeemResult._({
    required this.redeemed,
    required this.packageId,
    this.title,
    this.coinsSpent,
    this.vipDays,
    this.newBalance,
    this.premiumUntil,
    this.missingCoins,
  });

  /// `true` only when the server debited coins and extended the VIP
  /// expiry. Everything else is a safe no-op.
  final bool redeemed;

  final String packageId;
  final String? title;

  // Filled when redeemed == true.
  final int? coinsSpent;
  final int? vipDays;

  /// Wallet balance after the server-side debit.
  final int? newBalance;

  /// THE VIP expiry after the extension (profiles.premium_until).
  final DateTime? premiumUntil;

  // Filled when redeemed == false (insufficient coins).
  final int? missingCoins;

  bool get insufficientCoins => !redeemed;

  factory VipRedeemResult.fromMap(Map<String, dynamic> map) {
    final String status = map['status'] as String? ?? '';
    switch (status) {
      case 'redeemed':
        final Object? premiumUntil = map['premium_until'];
        return VipRedeemResult._(
          redeemed: true,
          packageId: map['package_id'] as String? ?? '',
          title: map['title'] as String?,
          coinsSpent: _readPositiveInt(map['coins_spent'], 'coins_spent'),
          vipDays: _readPositiveInt(map['vip_days'], 'vip_days'),
          newBalance: _readInt(map['new_balance']),
          premiumUntil:
              premiumUntil is String ? DateTime.tryParse(premiumUntil) : null,
        );
      case 'insufficient_coins':
        return VipRedeemResult._(
          redeemed: false,
          packageId: map['package_id'] as String? ?? '',
          newBalance: _readInt(map['new_balance']),
          missingCoins: _readPositiveInt(map['missing_coins'], 'missing_coins'),
        );
      case '':
        throw ArgumentError.value(
          map,
          'status',
          'redeem_vip payload had no status field.',
        );
      default:
        throw ArgumentError.value(status, 'status', 'Unknown VIP status.');
    }
  }
}

int _readInt(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) {
    final int? parsed = int.tryParse(value);
    if (parsed != null) return parsed;
  }
  throw ArgumentError.value(value, 'vip number', 'Not a valid integer.');
}

int _readPositiveInt(Object? value, String field) {
  final int parsed = _readInt(value);
  if (parsed <= 0) {
    throw ArgumentError.value(value, field, 'Must be a positive integer.');
  }
  return parsed;
}
