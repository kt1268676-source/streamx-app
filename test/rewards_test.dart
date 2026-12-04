import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:streamx/core/providers/rewards_providers.dart';
import 'package:streamx/features/auth/application/auth_controller.dart';
import 'package:streamx/features/auth/domain/user_profile.dart';
import 'package:streamx/features/rewards/application/reward_claim_controller.dart';
import 'package:streamx/features/rewards/application/rewards_service.dart';
import 'package:streamx/features/rewards/domain/reward_models.dart';

DailyRewardStatus _status({bool claimed = false}) {
  return DailyRewardStatus.fromMap(<String, dynamic>{
    'status': claimed ? 'already_claimed' : 'available',
    'claimed_today': claimed,
    'server_date': '2026-11-07',
    'current_streak': claimed ? 3 : 2,
    'next_streak': 3,
    'next_coins': 15,
    'base_coins': 10,
    'streak_bonus_coins': 5,
    'min_streak_for_bonus': 2,
    'new_balance': 115,
    'next_claim_at': '2026-11-08T00:00:00+00:00',
  });
}

DailyRewardClaimResult _claimResult({bool already = false}) {
  return DailyRewardClaimResult.fromMap(<String, dynamic>{
    'status': already ? 'already_claimed' : 'claimed',
    'claim_date': '2026-11-07',
    'coins_awarded': 15,
    'streak': 3,
    'new_balance': 115,
    'next_claim_at': '2026-11-08T00:00:00+00:00',
  });
}

UserProfile _profile() => UserProfile(
      id: 'user-1',
      email: 'keshav@streamx.test',
      displayName: 'Keshav',
      createdAt: DateTime(2026, 11, 1),
    );

/// Test double for the service seam (no Supabase client involved).
class _FakeRewardsService implements RewardsService {
  _FakeRewardsService();

  int statusCalls = 0;
  int claimCalls = 0;

  Object? claimError;
  DailyRewardClaimResult claimResult = _claimResult();

  @override
  Future<DailyRewardStatus> getDailyRewardStatus() async {
    statusCalls++;
    return _status();
  }

  @override
  Future<DailyRewardClaimResult> claimDailyReward() async {
    claimCalls++;
    final Object? error = claimError;
    if (error != null) {
      throw error;
    }
    return claimResult;
  }
}

class _FakeClaimController extends RewardClaimController {
  _FakeClaimController(this.service);

  final RewardsService service;

  @override
  RewardsService get rewardsService => service;
}

class _FakeAuthController extends AuthController {
  _FakeAuthController(UserProfile initialProfile)
      : currentProfile = initialProfile;

  /// Settable so claim-side refresh effects could be observed.
  UserProfile currentProfile;
  int refreshes = 0;

  @override
  AuthStatus build() => AuthSignedIn(profile: currentProfile);

  @override
  Future<void> refreshProfile() async => refreshes++;
}

void main() {
  group('DailyRewardStatus.fromMap', () {
    test('parses the available snapshot from daily_reward_status jsonb', () {
      final DailyRewardStatus status = _status(claimed: false);

      expect(status.claimedToday, isFalse);
      expect(status.isClaimable, isTrue);
      expect(status.serverDate, DateTime.utc(2026, 11, 7));
      expect(status.currentStreak, 2);
      expect(status.nextStreak, 3);
      expect(status.nextCoins, 15);
      expect(status.baseCoins, 10);
      expect(status.streakBonusCoins, 5);
      expect(status.minStreakForBonus, 2);
      expect(status.newBalance, 115);
      expect(status.nextClaimAt, DateTime.utc(2026, 11, 8));
      expect(status.bonusAppliesNext, isTrue);
    });

    test('parses the already-claimed snapshot', () {
      final DailyRewardStatus status = _status(claimed: true);
      expect(status.claimedToday, isTrue);
      expect(status.isClaimable, isFalse);
      expect(status.currentStreak, 3);
    });

    test('countdown is display-only and deterministic against nowUtc', () {
      final DailyRewardStatus status = _status();
      final DateTime now = DateTime.utc(2026, 11, 7, 12);
      expect(
        status.timeUntilNextReward(nowUtc: now),
        const Duration(hours: 12),
      );
    });

    test('missing status field is rejected', () {
      expect(
        () => DailyRewardStatus.fromMap(<String, dynamic>{
          'claimed_today': false,
          'server_date': '2026-11-07',
        }),
        throwsArgumentError,
      );
    });
  });

  group('DailyRewardClaimResult.fromMap', () {
    test('parses a successful claim (coins awarded + new balance)', () {
      final DailyRewardClaimResult result = _claimResult(already: false);
      expect(result.claimed, isTrue);
      expect(result.alreadyClaimed, isFalse);
      expect(result.claimDate, DateTime.utc(2026, 11, 7));
      expect(result.coinsAwarded, 15);
      expect(result.streak, 3);
      expect(result.newBalance, 115);
      expect(result.nextClaimAt, DateTime.utc(2026, 11, 8));
    });

    test('parses the server-side already_claimed verdict', () {
      final DailyRewardClaimResult result = _claimResult(already: true);
      expect(result.claimed, isFalse);
      expect(result.alreadyClaimed, isTrue);
      expect(result.coinsAwarded, 15);
    });

    test('missing status field is rejected', () {
      expect(
        () => DailyRewardClaimResult.fromMap(<String, dynamic>{
          'coins_awarded': 15,
        }),
        throwsArgumentError,
      );
    });
  });

  group('RewardClaimController (against the service seam, no backend)', () {
    test('success claims, invalidates the status snapshot and refreshes '
        'the profile balance app-wide', () async {
      final _FakeRewardsService service = _FakeRewardsService();
      final _FakeAuthController auth = _FakeAuthController(_profile());

      final ProviderContainer container = ProviderContainer(
        overrides: [
          rewardClaimControllerProvider
              .overrideWith(() => _FakeClaimController(service)),
          authControllerProvider.overrideWith(() => auth),
          rewardStatusProvider.overrideWith(
            (ref) => service.getDailyRewardStatus(),
          ),
        ],
      );
      addTearDown(container.dispose);

      // Load the snapshot once — the controller invalidates it later.
      await container.read(rewardStatusProvider.future);
      expect(service.statusCalls, 1);

      final bool claimed = await container
          .read(rewardClaimControllerProvider.notifier)
          .claim();

      expect(claimed, isTrue);
      expect(service.claimCalls, 1);
      expect(
        container.read(rewardClaimControllerProvider),
        isA<RewardClaimSuccess>(),
      );

      // Status invalidated → next read hits the service again.
      await container.read(rewardStatusProvider.future);
      expect(service.statusCalls, 2);

      // KuroCoins updated app-wide via the auth controller refresh.
      expect(auth.refreshes, 1);
    });

    test('server already_claimed verdict is still a success state '
        '(duplicate prevention is server-owned)', () async {
      final _FakeRewardsService service = _FakeRewardsService()
        ..claimResult = _claimResult(already: true);
      final _FakeAuthController auth = _FakeAuthController(_profile());

      final ProviderContainer container = ProviderContainer(
        overrides: [
          rewardClaimControllerProvider
              .overrideWith(() => _FakeClaimController(service)),
          authControllerProvider.overrideWith(() => auth),
          rewardStatusProvider.overrideWith(
            (ref) => service.getDailyRewardStatus(),
          ),
        ],
      );
      addTearDown(container.dispose);

      final bool claimed = await container
          .read(rewardClaimControllerProvider.notifier)
          .claim();

      expect(claimed, isTrue);
      final RewardClaimState state =
          container.read(rewardClaimControllerProvider);
      expect(
        (state as RewardClaimSuccess).result.alreadyClaimed,
        isTrue,
      );
      expect(auth.refreshes, 1);
    });

    test('service failure goes to the failure state and skips the '
        'app-wide refresh', () async {
      final _FakeRewardsService service = _FakeRewardsService()
        ..claimError = Exception('network gone');
      final _FakeAuthController auth = _FakeAuthController(_profile());

      final ProviderContainer container = ProviderContainer(
        overrides: [
          rewardClaimControllerProvider
              .overrideWith(() => _FakeClaimController(service)),
          authControllerProvider.overrideWith(() => auth),
          rewardStatusProvider.overrideWith(
            (ref) => service.getDailyRewardStatus(),
          ),
        ],
      );
      addTearDown(container.dispose);

      final bool claimed = await container
          .read(rewardClaimControllerProvider.notifier)
          .claim();

      expect(claimed, isFalse);
      final RewardClaimState state =
          container.read(rewardClaimControllerProvider);
      expect(
        (state as RewardClaimFailure).message,
        contains('Could not claim'),
      );
      expect(service.claimCalls, 1);
      expect(service.statusCalls, 0); // never invalidated on failure
      expect(auth.refreshes, 0);
    });
  });
}
