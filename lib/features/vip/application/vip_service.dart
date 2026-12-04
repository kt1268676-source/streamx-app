import '../domain/vip_models.dart';
import 'vip_repository.dart';

/// Service-layer abstraction for the VIP feature.
///
/// This interface is the DI seam: UI controllers depend ONLY on it, so
/// tests inject a fake (no SupabaseClient, no backend configured).
abstract interface class VipService {
  /// Active VIP packages (configurable admin-side).
  Future<List<VipPackage>> getVipPackages();

  /// Atomically redeems a package; the server decides everything.
  Future<VipRedeemResult> redeemVip(String packageId);
}

/// Supabase-backed implementation — thin pass-through over the
/// repository (which owns the raw queries and RPC calls).
class SupabaseVipService implements VipService {
  SupabaseVipService(this._repository);

  final VipRepository _repository;

  @override
  Future<List<VipPackage>> getVipPackages() => _repository.getVipPackages();

  @override
  Future<VipRedeemResult> redeemVip(String packageId) =>
      _repository.redeemVip(packageId);
}
