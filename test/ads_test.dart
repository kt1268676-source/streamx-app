import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:streamx/core/providers/ads_providers.dart';
import 'package:streamx/features/ads/application/ad_reward_controller.dart';
import 'package:streamx/features/ads/application/ad_reward_service.dart';
import 'package:streamx/features/ads/domain/ad_models.dart';
import 'package:streamx/features/ads/infrastructure/adsterra_rewarded_player.dart';
import 'package:streamx/features/auth/application/auth_controller.dart';
import 'package:streamx/features/auth/domain/user_profile.dart';

AdSessionTicket _readyTicket() {
  return AdSessionTicket.fromMap(<String, dynamic>{
    'status': 'ready',
    'session_id': 'sess-1',
    'coins_per_ad': 5,
    'ttl_seconds': 600,
    'watched_today': 1,
    'daily_ad_limit': 5,
    'new_balance': 20,
  });
}

AdSessionTicket _cooldownTicket() {
  return AdSessionTicket.fromMap(<String, dynamic>{
    'status': 'cooldown',
    'retry_after_seconds': 42,
    'watched_today': 1,
    'daily_ad_limit': 5,
    'coins_per_ad': 5,
    'new_balance': 20,
  });
}

AdRewardClaimResult _rewardedResult() {
  return AdRewardClaimResult.fromMap(<String, dynamic>{
    'status': 'rewarded',
    'coins_awarded': 5,
    'watched_today': 2,
    'daily_ad_limit': 5,
    'cooldown_seconds': 60,
    'new_balance': 25,
  });
}

AdRewardClaimResult _alreadyClaimedResult() {
  return AdRewardClaimResult.fromMap(<String, dynamic>{
    'status': 'already_claimed',
    'new_balance': 20,
  });
}

UserProfile _profile({int coins = 20}) => UserProfile(
      id: 'user-1',
      email: 'keshav@streamx.test',
      displayName: 'Keshav',
      coins: coins,
      createdAt: DateTime(2026, 11, 1),
    );

class _FakeAdRewardService implements AdRewardService {
  _FakeAdRewardService();

  int statusCalls = 0;
  int startCalls = 0;
  int claimCalls = 0;

  AdSessionTicket startTicket = _readyTicket();
  AdRewardClaimResult claimResult = _rewardedResult();
  Object? error;

  @override
  Future<AdRewardStatus> getAdRewardStatus() async {
    statusCalls++;
    return AdRewardStatus.fromMap(<String, dynamic>{
      'can_watch': true,
      'coins_per_ad': 5,
      'daily_ad_limit': 5,
      'watched_today': 1,
      'ads_remaining': 4,
      'cooldown_remaining': 0,
      'new_balance': 20,
    });
  }

  @override
  Future<AdSessionTicket> startAdSession() async {
    startCalls++;
    final Object? err = error;
    if (err != null) throw err;
    return startTicket;
  }

  @override
  Future<AdRewardClaimResult> claimAdReward(String sessionId) async {
    claimCalls++;
    final Object? err = error;
    if (err != null) throw err;
    return claimResult;
  }
}

class _FakeRewardedAdPlayer implements RewardedAdPlayer {
  _FakeRewardedAdPlayer();

  int showCalls = 0;
  String? shownAdUnitId;
  RewardedAdOutcome outcome = RewardedAdOutcome.completed;

  @override
  Future<RewardedAdOutcome> showRewardedAd({required String adUnitId}) async {
    showCalls++;
    shownAdUnitId = adUnitId;
    return outcome;
  }
}

class _FakeAdRewardController extends AdRewardController {
  _FakeAdRewardController(this.service, this.player);

  final AdRewardService service;
  final RewardedAdPlayer player;

  @override
  AdRewardService get adRewardService => service;

  @override
  RewardedAdPlayer get adPlayer => player;
}

class _FakeAuthController extends AuthController {
  _FakeAuthController(UserProfile initialProfile)
      : currentProfile = initialProfile;

  UserProfile currentProfile;
  int refreshes = 0;

  @override
  AuthStatus build() => AuthSignedIn(profile: currentProfile);

  @override
  Future<void> refreshProfile() async => refreshes++;
}

void main() {
  group('AdSessionTicket.fromMap', () {
    test('parses a ready session (server-generated id + ttl)', () {
      final AdSessionTicket ticket = _readyTicket();
      expect(ticket.ready, isTrue);
      expect(ticket.sessionId, 'sess-1');
      expect(ticket.ttlSeconds, 600);
      expect(ticket.coinsPerAd, 5);
      expect(ticket.watchedToday, 1);
      expect(ticket.newBalance, 20);
    });

    test('parses the cooldown verdict with retry hint', () {
      final AdSessionTicket ticket = _cooldownTicket();
      expect(ticket.ready, isFalse);
      expect(ticket.retryAfterSeconds, 42);
      expect(ticket.sessionId, isNull);
    });

    test('parses the limit_reached verdict', () {
      final AdSessionTicket ticket = AdSessionTicket.fromMap(
        <String, dynamic>{
          'status': 'limit_reached',
          'watched_today': 5,
          'daily_ad_limit': 5,
          'coins_per_ad': 5,
          'new_balance': 20,
        },
      );
      expect(ticket.ready, isFalse);
      expect(ticket.watchedToday, 5);
    });

    test('a ready ticket without a session id is rejected', () {
      expect(
        () => AdSessionTicket.fromMap(<String, dynamic>{
          'status': 'ready',
          'coins_per_ad': 5,
          'daily_ad_limit': 5,
          'watched_today': 0,
          'new_balance': 20,
        }),
        throwsArgumentError,
      );
    });
  });

  group('AdRewardClaimResult.fromMap', () {
    test('parses the rewarded verdict (server credits the wallet)', () {
      final AdRewardClaimResult result = _rewardedResult();
      expect(result.rewarded, isTrue);
      expect(result.coinsAwarded, 5);
      expect(result.watchedToday, 2);
      expect(result.dailyAdLimit, 5);
      expect(result.newBalance, 25);
    });

    test('parses verdicts that refuse the credit', () {
      final AdRewardClaimResult result = _alreadyClaimedResult();
      expect(result.rewarded, isFalse);
      expect(result.status, 'already_claimed');
      expect(result.coinsAwarded, isNull);
    });

    test('unknown status is rejected', () {
      expect(
        () => AdRewardClaimResult.fromMap(<String, dynamic>{
          'status': 'client_says_it_watched',
          'new_balance': 99,
        }),
        throwsArgumentError,
      );
    });
  });

  group('AdRewardStatus.fromMap', () {
    test('parses the snapshot (limit + cooldown + balance)', () {
      final AdRewardStatus status = AdRewardStatus.fromMap(
        <String, dynamic>{
          'can_watch': false,
          'coins_per_ad': 5,
          'daily_ad_limit': 5,
          'watched_today': 5,
          'ads_remaining': 0,
          'cooldown_remaining': 0,
          'new_balance': 45,
        },
      );

      expect(status.canWatch, isFalse);
      expect(status.adsRemaining, 0);
      expect(status.watchedToday, 5);
      expect(status.dailyAdLimit, 5);
      expect(status.coinsPerAd, 5);
      expect(status.cooldownRemaining, 0);
      expect(status.newBalance, 45);
    });
  });

  group('AdRewardController orchestration (fakes, no backend/SDK)', () {
    test('completed ad → server claim rewarded → success + global '
        'refreshes', () async {
      final _FakeAdRewardService service = _FakeAdRewardService();
      final _FakeRewardedAdPlayer player = _FakeRewardedAdPlayer();
      final _FakeAuthController auth = _FakeAuthController(_profile());

      final ProviderContainer container = ProviderContainer(
        overrides: [
          adRewardControllerProvider.overrideWith(
            () => _FakeAdRewardController(service, player),
          ),
          authControllerProvider.overrideWith(() => auth),
          adRewardStatusProvider.overrideWith(
            (ref) => service.getAdRewardStatus(),
          ),
        ],
      );
      addTearDown(container.dispose);

      await container.read(adRewardStatusProvider.future);
      expect(service.statusCalls, 1);

      final bool rewarded = await container
          .read(adRewardControllerProvider.notifier)
          .earnReward();

      expect(rewarded, isTrue);
      expect(service.startCalls, 1);
      expect(player.showCalls, 1);
      // Dev env must hit Google's public TEST ad unit, never production.
      expect(player.shownAdUnitId, kTestRewardedAdUnitId);
      expect(service.claimCalls, 1);
      expect(
        container.read(adRewardControllerProvider),
        isA<AdRewardSuccess>(),
      );

      // Snapshot invalidated → next read hits the service again.
      await container.read(adRewardStatusProvider.future);
      expect(service.statusCalls, 2);

      // Wallet pushed app-wide via the auth profile refresh.
      expect(auth.refreshes, 1);
    });

    test('early ad exit → clean failure, NO server claim, no coins',
        () async {
      final _FakeAdRewardService service = _FakeAdRewardService();
      final _FakeRewardedAdPlayer player = _FakeRewardedAdPlayer()
        ..outcome = RewardedAdOutcome.dismissed;
      final _FakeAuthController auth = _FakeAuthController(_profile());

      final ProviderContainer container = ProviderContainer(
        overrides: [
          adRewardControllerProvider.overrideWith(
            () => _FakeAdRewardController(service, player),
          ),
          authControllerProvider.overrideWith(() => auth),
          adRewardStatusProvider.overrideWith(
            (ref) => service.getAdRewardStatus(),
          ),
        ],
      );
      addTearDown(container.dispose);

      final bool rewarded = await container
          .read(adRewardControllerProvider.notifier)
          .earnReward();

      expect(rewarded, isFalse);
      expect(service.startCalls, 1); // session opened
      expect(player.showCalls, 1); // ad shown
      expect(service.claimCalls, 0); // NEVER claimed
      expect(
        (container.read(adRewardControllerProvider) as AdRewardFailure)
            .message,
        contains('closed early'),
      );
      expect(service.statusCalls, 0);
      expect(auth.refreshes, 0);
    });

    test('server blocks at start (limit/cooldown) → failure without '
        'playing any ad', () async {
      final _FakeAdRewardService service = _FakeAdRewardService()
        ..startTicket = _cooldownTicket();
      final _FakeRewardedAdPlayer player = _FakeRewardedAdPlayer()
        ..outcome = RewardedAdOutcome.completed;
      final _FakeAuthController auth = _FakeAuthController(_profile());

      final ProviderContainer container = ProviderContainer(
        overrides: [
          adRewardControllerProvider.overrideWith(
            () => _FakeAdRewardController(service, player),
          ),
          authControllerProvider.overrideWith(() => auth),
          adRewardStatusProvider.overrideWith(
            (ref) => service.getAdRewardStatus(),
          ),
        ],
      );
      addTearDown(container.dispose);

      final bool rewarded = await container
          .read(adRewardControllerProvider.notifier)
          .earnReward();

      expect(rewarded, isFalse);
      expect(player.showCalls, 0);
      expect(service.claimCalls, 0);
      expect(
        (container.read(adRewardControllerProvider) as AdRewardFailure)
            .message,
        contains('in 42 s'),
      );
      expect(auth.refreshes, 0);
    });

    test('server refuses the claim (already_claimed) → failure state, '
        'no global refresh', () async {
      final _FakeAdRewardService service = _FakeAdRewardService()
        ..claimResult = _alreadyClaimedResult();
      final _FakeRewardedAdPlayer player = _FakeRewardedAdPlayer();
      final _FakeAuthController auth = _FakeAuthController(_profile());

      final ProviderContainer container = ProviderContainer(
        overrides: [
          adRewardControllerProvider.overrideWith(
            () => _FakeAdRewardController(service, player),
          ),
          authControllerProvider.overrideWith(() => auth),
          adRewardStatusProvider.overrideWith(
            (ref) => service.getAdRewardStatus(),
          ),
        ],
      );
      addTearDown(container.dispose);

      final bool rewarded = await container
          .read(adRewardControllerProvider.notifier)
          .earnReward();

      expect(rewarded, isFalse);
      expect(service.claimCalls, 1);
      expect(
        (container.read(adRewardControllerProvider) as AdRewardFailure)
            .message,
        contains('already claimed'),
      );
      expect(auth.refreshes, 0);
    });

    test('backend/network error → failure state, nothing credited',
        () async {
      final _FakeAdRewardService service = _FakeAdRewardService()
        ..error = Exception('network gone');
      final _FakeRewardedAdPlayer player = _FakeRewardedAdPlayer();
      final _FakeAuthController auth = _FakeAuthController(_profile());

      final ProviderContainer container = ProviderContainer(
        overrides: [
          adRewardControllerProvider.overrideWith(
            () => _FakeAdRewardController(service, player),
          ),
          authControllerProvider.overrideWith(() => auth),
          adRewardStatusProvider.overrideWith(
            (ref) => service.getAdRewardStatus(),
          ),
        ],
      );
      addTearDown(container.dispose);

      final bool rewarded = await container
          .read(adRewardControllerProvider.notifier)
          .earnReward();

      expect(rewarded, isFalse);
      expect(
        (container.read(adRewardControllerProvider) as AdRewardFailure)
            .message,
        contains('could not be handed out'),
      );
      expect(service.claimCalls, 0);
      expect(auth.refreshes, 0);
    });
  });
}
