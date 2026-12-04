import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:streamx/features/ads/infrastructure/ad_link_config.dart';
import 'package:streamx/features/ads/infrastructure/ad_link_service.dart';
import 'package:streamx/features/ads/presentation/ad_presentation.dart';

class _FakeLauncher implements AdLinkLauncher {
  final List<Uri> launched = <Uri>[];

  @override
  Future<bool> launch(Uri url) async {
    launched.add(url);
    return true;
  }
}

class _Harness extends StatelessWidget {
  const _Harness({required this.run});

  final Future<void> Function(BuildContext context) run;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (BuildContext context) => ElevatedButton(
            onPressed: () => run(context),
            child: const Text('go'),
          ),
        ),
      ),
    );
  }
}

AdLinkService _service(_FakeLauncher launcher, {bool enabled = true}) {
  return AdLinkService(
    config: AdLinkConfig.fromMap(<String, dynamic>{
      'primary_ad_url': 'https://a.example/ad',
      'ads_enabled': enabled,
    }),
    launcher: launcher,
  );
}

void main() {
  testWidgets('interstitial skip launches nothing and skips the action',
      (WidgetTester tester) async {
    final _FakeLauncher launcher = _FakeLauncher();
    int continues = 0;
    await tester.pumpWidget(_Harness(
      run: (BuildContext context) => showInterstitialAdFlow<int>(
        context: context,
        service: _service(launcher),
        onContinue: () async {
          continues++;
          return continues;
        },
      ),
    ));

    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    expect(find.text('Support StreamX'), findsOneWidget);

    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();
    expect(launcher.launched, isEmpty);
    expect(continues, 0);
  });

  testWidgets('interstitial continue opens the ad then runs the action',
      (WidgetTester tester) async {
    final _FakeLauncher launcher = _FakeLauncher();
    int continues = 0;
    await tester.pumpWidget(_Harness(
      run: (BuildContext context) => showInterstitialAdFlow<int>(
        context: context,
        service: _service(launcher),
        onContinue: () async {
          continues++;
          return continues;
        },
      ),
    ));

    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open Sponsor & Continue'));
    await tester.pumpAndSettle();

    expect(launcher.launched, hasLength(1));
    expect(continues, 1);
  });

  testWidgets('disabled ads run the interstitial action without a dialog',
      (WidgetTester tester) async {
    final _FakeLauncher launcher = _FakeLauncher();
    int continues = 0;
    await tester.pumpWidget(_Harness(
      run: (BuildContext context) => showInterstitialAdFlow<int>(
        context: context,
        service: _service(launcher, enabled: false),
        onContinue: () async {
          continues++;
          return continues;
        },
      ),
    ));

    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    expect(find.text('Support StreamX'), findsNothing);
    expect(continues, 1);
    expect(launcher.launched, isEmpty);
  });

  testWidgets('rewarded claim unlocks only after the wait completes',
      (WidgetTester tester) async {
    final _FakeLauncher launcher = _FakeLauncher();
    final Completer<void> wait = Completer<void>();
    int rewards = 0;

    await tester.pumpWidget(_Harness(
      run: (BuildContext context) => showRewardedAdFlow(
        context: context,
        service: _service(launcher),
        onRewardEarned: () async {
          rewards++;
          return true;
        },
        waitForAd: (Duration _) => wait.future,
      ),
    ));

    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    expect(find.text('Watch / Open Ad to Unlock'), findsOneWidget);

    expect(
      tester.widget<ElevatedButton>(find.byKey(const Key('ad_claim_button'))).onPressed,
      isNull,
    );

    await tester.tap(find.text('Open Ad to Unlock'));
    await tester.pumpAndSettle();
    expect(launcher.launched, hasLength(1));

    wait.complete();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('ad_claim_button')));
    await tester.pumpAndSettle();
    expect(rewards, 1);
  });
}
