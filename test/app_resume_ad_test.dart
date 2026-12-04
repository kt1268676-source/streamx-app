import 'package:flutter_test/flutter_test.dart';

import 'package:streamx/features/ads/infrastructure/ad_link_config.dart';
import 'package:streamx/features/ads/infrastructure/ad_link_service.dart';

class _FakeLauncher implements AdLinkLauncher {
  final List<Uri> launched = <Uri>[];

  @override
  Future<bool> launch(Uri url) async {
    launched.add(url);
    return true;
  }
}

void main() {
  test('cold launch is skipped, later resume opens pop with cooldown', () async {
    DateTime now = DateTime.utc(2026, 12, 4, 12);
    final _FakeLauncher launcher = _FakeLauncher();
    final AdLinkService service = AdLinkService(
      config: AdLinkConfig.fromMap(<String, dynamic>{
        'primary_ad_url': 'https://a.example/ad',
        'cooldown_seconds': 60,
      }),
      launcher: launcher,
      now: () => now,
    );
    final AppResumeAdGate gate = AppResumeAdGate();

    expect(await gate.onResume(service), isNull);
    expect(launcher.launched, isEmpty);

    expect(await gate.onResume(service), AdOpenResult.opened);
    expect(launcher.launched, hasLength(1));

    expect(await gate.onResume(service), AdOpenResult.coolingDown);
    expect(launcher.launched, hasLength(1));

    now = now.add(const Duration(seconds: 61));
    expect(await gate.onResume(service), AdOpenResult.opened);
    expect(launcher.launched, hasLength(2));
  });
}
