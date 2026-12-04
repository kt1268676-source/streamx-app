import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:streamx/core/providers/vip_providers.dart';
import 'package:streamx/features/auth/application/auth_controller.dart';
import 'package:streamx/features/auth/domain/user_profile.dart';
import 'package:streamx/features/vip/application/vip_redeem_controller.dart';
import 'package:streamx/features/vip/application/vip_service.dart';
import 'package:streamx/features/vip/domain/vip_models.dart';

VipPackage _package({
  String id = 'vip_7',
  int coinCost = 300,
  int vipDays = 7,
  bool active = true,
}) {
  return VipPackage.fromMap(<String, dynamic>{
    'id': id,
    'title': 'VIP Week',
    'coin_cost': coinCost,
    'vip_days': vipDays,
    'sort_order': 1,
    'is_active': active,
  });
}

VipRedeemResult _redeemedResult() {
  return VipRedeemResult.fromMap(<String, dynamic>{
    'status': 'redeemed',
    'package_id': 'vip_7',
    'title': 'VIP Week',
    'coins_spent': 300,
    'vip_days': 7,
    'new_balance': 45,
    'premium_until': '2026-12-14T00:00:00+00:00',
  });
}

VipRedeemResult _insufficientResult() {
  return VipRedeemResult.fromMap(<String, dynamic>{
    'status': 'insufficient_coins',
    'package_id': 'vip_7',
    'coin_cost': 300,
    'missing_coins': 200,
    'new_balance': 100,
  });
}

UserProfile _profile({int coins = 500}) => UserProfile(
      id: 'user-1',
      email: 'keshav@streamx.test',
      displayName: 'Keshav',
      coins: coins,
      createdAt: DateTime(2026, 11, 1),
    );

/// Test double for the service seam (no Supabase client involved).
class _FakeVipService implements VipService {
  _FakeVipService();

  int packageCalls = 0;
  int redeemCalls = 0;
  Object? redeemError;
  VipRedeemResult redeemResult = _redeemedResult();
  List<VipPackage> packages = <VipPackage>[_package()];

  @override
  Future<List<VipPackage>> getVipPackages() async {
    packageCalls++;
    return packages;
  }

  @override
  Future<VipRedeemResult> redeemVip(String packageId) async {
    redeemCalls++;
    final Object? error = redeemError;
    if (error != null) {
      throw error;
    }
    return redeemResult;
  }
}

class _FakeRedeemController extends VipRedeemController {
  _FakeRedeemController(this.service);

  final VipService service;

  @override
  VipService get vipService => service;
}

class _FakeAuthController extends AuthController {
  _FakeAuthController(this.currentProfile);

  UserProfile currentProfile;
  int refreshes = 0;

  @override
  AuthStatus build() => AuthSignedIn(profile: currentProfile);

  @override
  Future<void> refreshProfile() async => refreshes++;
}

void main() {
  group('VipPackage.fromMap', () {
    test('parses an active catalog row', () {
      final VipPackage package = _package();
      expect(package.id, 'vip_7');
      expect(package.title, 'VIP Week');
      expect(package.coinCost, 300);
      expect(package.vipDays, 7);
      expect(package.sortOrder, 1);
      expect(package.isActive, isTrue);
    });

    test('defaults the title to the id and rejects zero cost', () {
      final VipPackage package = VipPackage.fromMap(<String, dynamic>{
        'id': 'vip_3',
        'coin_cost': 150,
        'vip_days': 3,
      });
      expect(package.title, 'vip_3');

      expect(
        () => _package(coinCost: 0),
        throwsArgumentError,
      );
    });

    test('rejects non-positive vip_days', () {
      expect(() => _package(vipDays: 0), throwsArgumentError);
    });
  });

  group('VipRedeemResult.fromMap', () {
    test('parses a successful redemption (debit + extended expiry)', () {
      final VipRedeemResult result = _redeemedResult();

      expect(result.redeemed, isTrue);
      expect(result.insufficientCoins, isFalse);
      expect(result.packageId, 'vip_7');
      expect(result.coinsSpent, 300);
      expect(result.vipDays, 7);
      expect(result.newBalance, 45);
      expect(result.premiumUntil, DateTime.utc(2026, 12, 14));
    });

    test('parses the insufficient_coins guardrail verdict', () {
      final VipRedeemResult result = _insufficientResult();

      expect(result.redeemed, isFalse);
      expect(result.insufficientCoins, isTrue);
      expect(result.missingCoins, 200);
      expect(result.newBalance, 100);
    });

    test('missing status field is rejected', () {
      expect(
        () => VipRedeemResult.fromMap(<String, dynamic>{'coins_spent': 300}),
        throwsArgumentError,
      );
    });
  });

  group('VipRedeemController (against the service seam, no backend)', () {
    test('success redeems, refreshes the catalog and pushes the new '
        'balance/VIP window app-wide', () async {
      final _FakeVipService service = _FakeVipService();
      final _FakeAuthController auth = _FakeAuthController(_profile());

      final ProviderContainer container = ProviderContainer(
        overrides: [
          vipRedeemControllerProvider
              .overrideWith(() => _FakeRedeemController(service)),
          authControllerProvider.overrideWith(() => auth),
          vipPackagesProvider.overrideWith(
            (ref) => service.getVipPackages(),
          ),
        ],
      );
      addTearDown(container.dispose);

      // Load the catalog once — the controller invalidates it later.
      await container.read(vipPackagesProvider.future);
      expect(service.packageCalls, 1);

      final bool redeemed = await container
          .read(vipRedeemControllerProvider.notifier)
          .redeem('vip_7');

      expect(redeemed, isTrue);
      expect(service.redeemCalls, 1);
      expect(
        container.read(vipRedeemControllerProvider),
        isA<VipRedeemSuccess>(),
      );

      // Catalog refreshed → next read hits the service again.
      await container.read(vipPackagesProvider.future);
      expect(service.packageCalls, 2);

      // Balance + premiumUntil refresh happens app-wide.
      expect(auth.refreshes, 1);
    });

    test('server insufficient_coins verdict becomes a clean failure '
        'state without spending coins', () async {
      final _FakeVipService service = _FakeVipService()
        ..redeemResult = _insufficientResult();
      final _FakeAuthController auth = _FakeAuthController(_profile());

      final ProviderContainer container = ProviderContainer(
        overrides: [
          vipRedeemControllerProvider
              .overrideWith(() => _FakeRedeemController(service)),
          authControllerProvider.overrideWith(() => auth),
          vipPackagesProvider.overrideWith(
            (ref) => service.getVipPackages(),
          ),
        ],
      );
      addTearDown(container.dispose);

      final bool redeemed = await container
          .read(vipRedeemControllerProvider.notifier)
          .redeem('vip_7');

      expect(redeemed, isFalse);
      final VipRedeemState state =
          container.read(vipRedeemControllerProvider);
      expect(
        (state as VipRedeemFailure).message,
        contains('200 more KuroCoins'),
      );
      // No catalog/profile refresh — nothing changed server-side.
      expect(service.packageCalls, 0);
      expect(auth.refreshes, 0);
    });

    test('service failure goes to the failure state and never claims a '
        'successful redemption', () async {
      final _FakeVipService service = _FakeVipService()
        ..redeemError = Exception('network gone');
      final _FakeAuthController auth = _FakeAuthController(_profile());

      final ProviderContainer container = ProviderContainer(
        overrides: [
          vipRedeemControllerProvider
              .overrideWith(() => _FakeRedeemController(service)),
          authControllerProvider.overrideWith(() => auth),
          vipPackagesProvider.overrideWith(
            (ref) => service.getVipPackages(),
          ),
        ],
      );
      addTearDown(container.dispose);

      final bool redeemed = await container
          .read(vipRedeemControllerProvider.notifier)
          .redeem('vip_7');

      expect(redeemed, isFalse);
      expect(
        (container.read(vipRedeemControllerProvider) as VipRedeemFailure)
            .message,
        contains('Redemption failed'),
      );
      expect(auth.refreshes, 0);
    });
  });
}
