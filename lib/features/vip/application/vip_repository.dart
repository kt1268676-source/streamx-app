import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/vip_models.dart';

/// Raw Supabase I/O for the VIP redemption feature.
///
/// Security notes mirrored from the SQL draft (005_vip_redemption.sql):
///  * The client sends ONLY a package id — the RPC derives the user
///    from `auth.uid()` and reads cost/duration from `vip_packages`.
///  * The RPC is the sole write path to coins / `premium_until`; a
///    wallet or VIP expiry can never be forged from Flutter (RLS +
///    column grants from 001).
class VipRepository {
  VipRepository(this._client);

  final SupabaseClient _client;

  /// Active redemption catalog (RLS shows active rows to everyone,
  /// everything to admins; ordered admin-controlled).
  Future<List<VipPackage>> getVipPackages() async {
    final List<Map<String, dynamic>> rows = await _client
        .from('vip_packages')
        .select()
        .eq('is_active', true)
        .order('sort_order', ascending: true);

    final List<VipPackage> packages =
        rows.map(VipPackage.fromMap).toList(growable: false);
    return packages;
  }

  /// Atomically redeems [packageId] via the `redeem_vip` RPC. A racing
  /// double-redeem or empty wallet comes back as a safe jsonb verdict —
  /// coins are debited at most once.
  Future<VipRedeemResult> redeemVip(String packageId) async {
    final Object? payload = await _client.rpc(
      'redeem_vip',
      params: <String, dynamic>{'p_package_id': packageId},
    );
    return VipRedeemResult.fromMap(_asJson(payload));
  }

  static Map<String, dynamic> _asJson(Object? payload) {
    if (payload is Map<String, dynamic>) return payload;
    throw StateError(
      'Unexpected redeem_vip RPC payload: ${payload.runtimeType}. '
      'Is schema 005_vip_redemption.sql applied?',
    );
  }
}
