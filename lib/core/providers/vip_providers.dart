import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/vip/application/vip_redeem_controller.dart';
import '../../features/vip/application/vip_repository.dart';
import '../../features/vip/application/vip_service.dart';
import '../../features/vip/domain/vip_models.dart';
import 'backend_providers.dart';

/// VIP repository access — raw queries + redeem RPC only.
final Provider<VipRepository> vipRepositoryProvider = Provider<VipRepository>((
  ref,
) {
  return VipRepository(ref.watch(supabaseClientProvider));
});

/// Service abstraction (DI seam): UI depends on [VipService], never on
/// the Supabase client — tests swap in a fake.
final Provider<VipService> vipServiceProvider = Provider<VipService>((ref) {
  return SupabaseVipService(ref.watch(vipRepositoryProvider));
});

/// Active redemption catalog for the Premium tab. RLS shows active
/// rows; admin-side config changes appear on next refresh.
final FutureProvider<List<VipPackage>> vipPackagesProvider =
    FutureProvider<List<VipPackage>>((ref) {
      return ref.watch(vipServiceProvider).getVipPackages();
    });

/// One-shot redeem action state (idle → submitting → success/failure).
final NotifierProvider<VipRedeemController, VipRedeemState>
vipRedeemControllerProvider =
    NotifierProvider<VipRedeemController, VipRedeemState>(
      VipRedeemController.new,
    );
