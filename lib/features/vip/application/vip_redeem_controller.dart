import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/vip_providers.dart';
import '../../auth/application/auth_controller.dart';
import '../domain/vip_models.dart';
import 'vip_service.dart';

/// Lifecycle of one VIP redemption action (one-shot). Rendered by the
/// redeem buttons; success drives the app-wide profile refresh.
sealed class VipRedeemState {
  const VipRedeemState();
}

final class VipRedeemIdle extends VipRedeemState {
  const VipRedeemIdle();
}

final class VipRedeemSubmitting extends VipRedeemState {
  const VipRedeemSubmitting();
}

final class VipRedeemSuccess extends VipRedeemState {
  const VipRedeemSuccess({required this.result});

  /// Server verdict with the new balance + extended VIP expiry.
  final VipRedeemResult result;
}

final class VipRedeemFailure extends VipRedeemState {
  const VipRedeemFailure({required this.message});

  final String message;
}

/// Redeems coins for VIP access.
///
/// Depends ONLY on the [VipService] abstraction (DI seam — tests inject
/// a fake), never on the Supabase client. After a successful redemption
/// it calls the auth controller's profile refresh, so the new coin
/// balance AND the extended VIP window propagate cleanly app-wide
/// (Profile tab included).
class VipRedeemController extends Notifier<VipRedeemState> {
  @override
  VipRedeemState build() => const VipRedeemIdle();

  /// Virtual service accessor — the seam test fakes override.
  VipService get vipService => ref.read(vipServiceProvider);

  Future<bool> redeem(String packageId) async {
    state = const VipRedeemSubmitting();
    try {
      final VipRedeemResult result = await vipService.redeemVip(packageId);

      if (result.insufficientCoins) {
        // Server-side guardrail verdict (the UI also disables packages
        // the user cannot afford, this is the atomic backstop).
        final int missing = result.missingCoins ?? 0;
        state = VipRedeemFailure(
          message: 'You need $missing more KuroCoins for this package.',
        );
        return false;
      }

      state = VipRedeemSuccess(result: result);

      // Coins + VIP expiry changed SERVER-SIDE: push both app-wide via
      // the auth profile refresh (no direct client state writes).
      ref.invalidate(vipPackagesProvider);
      await ref.read(authControllerProvider.notifier).refreshProfile();
      return true;
    } on StateError {
      state = const VipRedeemFailure(
        message:
            'Supabase is not configured yet. Add your project URL and '
            'anon key to .env first.',
      );
      return false;
    } on Object {
      state = const VipRedeemFailure(
        message:
            'Redemption failed. Check your connection and try again — no '
            'coins were spent.',
      );
      return false;
    }
  }
}
