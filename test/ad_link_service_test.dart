import 'package:flutter_test/flutter_test.dart';

import 'package:streamx/features/ads/infrastructure/ad_link_config.dart';
import 'package:streamx/features/ads/infrastructure/ad_link_service.dart';

const String kDefaultPrimary = 'https://asiafilm.org/4/a86f7407e7125172849af73e15f93509';

class _FakeLauncher implements AdLinkLauncher {
  final List<Uri> launched = <Uri>[];
  final List<bool> outcomes = <bool>[];

  @override
  Future<bool> launch(Uri url) async {
    launched.add(url);
    final int i = launched.length - 1;
    return i < outcomes.length ? outcomes[i] : true;
  }
}

void main() {
  group('AdLinkConfig.fromMap', () {
    test('uses defaults for null, empty and malformed values', () {
      final AdLinkConfig config = AdLinkConfig.fromMap(<String, dynamic>{
        'primary_ad_url': '   ',
        'fallback_ad_url_1': 'not a url',
        'fallback_ad_url_2': null,
        'ads_enabled': null,
        'cooldown_seconds': 'oops',
        'min_ad_seconds': -3,
      });

      expect(config.primaryAdUrl, isNull);
      expect(config.fallbackAdUrl1, isNull);
      expect(config.fallbackAdUrl2, isNull);
      expect(config.adsEnabled, isTrue);
      expect(config.cooldownSeconds, AdLinkConfig.defaults.cooldownSeconds);
      expect(config.minAdSeconds, AdLinkConfig.defaults.minAdSeconds);
      expect(AdLinkConfig.defaults.primaryAdUrl, kDefaultPrimary);
    });

    test('reads valid remote values', () {
      final AdLinkConfig config = AdLinkConfig.fromMap(<String, dynamic>{
        'primary_ad_url': 'https://a.example/ad',
        'fallback_ad_url_1': 'https://b.example/ad',
        'fallback_ad_url_2': 'https://c.example/ad',
        'ads_enabled': false,
        'cooldown_seconds': 120,
        'min_ad_seconds': 20,
      });

      expect(config.primaryAdUrl, 'https://a.example/ad');
      expect(config.fallbackAdUrl1, 'https://b.example/ad');
      expect(config.fallbackAdUrl2, 'https://c.example/ad');
      expect(config.adsEnabled, isFalse);
      expect(config.cooldownSeconds, 120);
      expect(config.minAdSeconds, 20);
    });
  });

  group('AdLinkService.resolveAdUrl', () {
    test('prefers primary, then fallbacks, then hardcoded default', () async {
      final AdLinkService service = AdLinkService(
        config: AdLinkConfig.fromMap(<String, dynamic>{
          'primary_ad_url': 'https://a.example/ad',
          'fallback_ad_url_1': 'https://b.example/ad',
          'fallback_ad_url_2': 'https://c.example/ad',
        }),
        launcher: _FakeLauncher(),
      );
      expect(await service.resolveAdUrl(), 'https://a.example/ad');

      final AdLinkService fallbackOne = AdLinkService(
        config: AdLinkConfig.fromMap(<String, dynamic>{
          'primary_ad_url': '',
          'fallback_ad_url_1': 'https://b.example/ad',
        }),
        launcher: _FakeLauncher(),
      );
      expect(await fallbackOne.resolveAdUrl(), 'https://b.example/ad');

      final AdLinkService fallbackTwo = AdLinkService(
        config: AdLinkConfig.fromMap(<String, dynamic>{
          'fallback_ad_url_2': 'https://c.example/ad',
        }),
        launcher: _FakeLauncher(),
      );
      expect(await fallbackTwo.resolveAdUrl(), 'https://c.example/ad');

      final AdLinkService hardcoded = AdLinkService(
        config: AdLinkConfig.defaults,
        launcher: _FakeLauncher(),
      );
      expect(await hardcoded.resolveAdUrl(), kDefaultPrimary);
    });
  });

  group('AdLinkService.openPopAd', () {
    test('advances to the next candidate when a launch fails', () async {
      final _FakeLauncher launcher = _FakeLauncher()
        ..outcomes.addAll(<bool>[false, true]);
      final AdLinkService service = AdLinkService(
        config: AdLinkConfig.fromMap(<String, dynamic>{
          'primary_ad_url': 'https://a.example/ad',
          'fallback_ad_url_1': 'https://b.example/ad',
        }),
        launcher: launcher,
      );

      expect(await service.openPopAd(), AdOpenResult.opened);
      expect(
        launcher.launched.map((Uri u) => u.toString()).toList(),
        <String>['https://a.example/ad', 'https://b.example/ad'],
      );
    });

    test('does nothing when ads are disabled', () async {
      final _FakeLauncher launcher = _FakeLauncher();
      final AdLinkService service = AdLinkService(
        config: AdLinkConfig.fromMap(<String, dynamic>{
          'primary_ad_url': 'https://a.example/ad',
          'ads_enabled': false,
        }),
        launcher: launcher,
      );

      expect(await service.openPopAd(), AdOpenResult.disabled);
      expect(launcher.launched, isEmpty);
    });

    test('respects cooldown between opens of the same flow', () async {
      DateTime now = DateTime.utc(2026, 12, 4, 10);
      final _FakeLauncher launcher = _FakeLauncher();
      final AdLinkService service = AdLinkService(
        config: AdLinkConfig.fromMap(<String, dynamic>{
          'primary_ad_url': 'https://a.example/ad',
          'cooldown_seconds': 60,
        }),
        launcher: launcher,
        now: () => now,
      );

      expect(await service.openPopAd(), AdOpenResult.opened);
      expect(await service.openPopAd(), AdOpenResult.coolingDown);
      now = now.add(const Duration(seconds: 61));
      expect(await service.openPopAd(), AdOpenResult.opened);
      expect(launcher.launched, hasLength(2));
    });

    test('reports failed when every candidate fails', () async {
      final _FakeLauncher launcher = _FakeLauncher()
        ..outcomes.addAll(<bool>[false, false, false]);
      final AdLinkService service = AdLinkService(
        config: AdLinkConfig.fromMap(<String, dynamic>{
          'primary_ad_url': 'https://a.example/ad',
          'fallback_ad_url_1': 'https://b.example/ad',
        }),
        launcher: launcher,
      );

      expect(await service.openResolvedLink(flow: 'interstitial'),
          AdOpenResult.failed);
    });
  });
}
