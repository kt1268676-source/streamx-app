import 'package:url_launcher/url_launcher.dart';

import 'ad_link_config.dart';

/// Outcome of a link-ad launch. Never carries a raw exception message.
enum AdOpenResult { opened, disabled, coolingDown, noValidLink, failed }

/// Injectable launcher so flows can be unit-tested without opening a browser.
abstract interface class AdLinkLauncher {
  Future<bool> launch(Uri url);
}

/// Default launcher: Adsterra links open in the external browser/custom tab.
final class UrlLauncherAdLinkLauncher implements AdLinkLauncher {
  const UrlLauncherAdLinkLauncher();

  @override
  Future<bool> launch(Uri url) =>
      launchUrl(url, mode: LaunchMode.externalApplication);
}

/// Single owner of ad-link resolution, fallback and frequency capping.
///
/// Resolution order: remote primary → fallback 1 → fallback 2 → hardcoded
/// default. Any entry that is empty, malformed or fails to open is skipped
/// silently; the service never throws at the UI layer.
final class AdLinkService {
  AdLinkService({
    required this.config,
    required this.launcher,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  final AdLinkConfig config;
  final AdLinkLauncher launcher;
  final DateTime Function() _now;

  final Map<String, DateTime> _lastShown = <String, DateTime>{};

  bool get adsAllowed => config.adsEnabled;

  Duration get cooldown => Duration(seconds: config.cooldownSeconds);

  List<String> get _candidates => <String>[
        config.primaryAdUrl ?? '',
        config.fallbackAdUrl1 ?? '',
        config.fallbackAdUrl2 ?? '',
        AdLinkConfig.defaultPrimaryUrl,
      ].where((String url) => url.isNotEmpty).toList();

  /// First usable candidate by configuration order (no network check).
  Future<String?> resolveAdUrl() async {
    for (final String candidate in _candidates) {
      final Uri? uri = Uri.tryParse(candidate);
      if (uri != null &&
          uri.hasScheme &&
          (uri.scheme == 'http' || uri.scheme == 'https') &&
          uri.host.isNotEmpty) {
        return candidate;
      }
    }
    return null;
  }

  bool isCoolingDown(String flow) {
    final DateTime? last = _lastShown[flow];
    if (last == null) return false;
    return _now().difference(last) < cooldown;
  }

  void noteFlowShown(String flow) => _lastShown[flow] = _now();

  /// Reusable helper: pop / direct-launch ad with cooldown protection.
  Future<AdOpenResult> openPopAd({String flow = 'pop'}) =>
      openResolvedLink(flow: flow);

  /// Try every candidate in order until one opens successfully.
  Future<AdOpenResult> openResolvedLink({required String flow}) async {
    if (!adsAllowed) return AdOpenResult.disabled;
    if (isCoolingDown(flow)) return AdOpenResult.coolingDown;

    bool attempted = false;
    for (final String candidate in _candidates) {
      final Uri? uri = Uri.tryParse(candidate);
      if (uri == null ||
          !uri.hasScheme ||
          (uri.scheme != 'http' && uri.scheme != 'https') ||
          uri.host.isEmpty) {
        continue;
      }
      attempted = true;
      try {
        if (await launcher.launch(uri)) {
          noteFlowShown(flow);
          return AdOpenResult.opened;
        }
      } on Object {
        // A broken candidate must fall through to the next one silently.
      }
    }
    return attempted ? AdOpenResult.failed : AdOpenResult.noValidLink;
  }

  /// Opens the resolved link for the interstitial flow. The dialog itself is
  /// owned by `ad_presentation.dart`; this is the reusable launch half.
  Future<AdOpenResult> showInterstitialAdFlow({required String flow}) =>
      openResolvedLink(flow: flow);

  /// Opens the resolved link for the rewarded flow. Time verification and
  /// reward claiming stay in the existing `RewardedAdPlayer` seam + server.
  Future<AdOpenResult> showRewardedAdFlow({required String flow}) =>
      openResolvedLink(flow: flow);
}

/// Frequency gate for app-foreground pop ads. The first resume after a cold
/// launch is skipped so a new user sees the home screen before any ad.
final class AppResumeAdGate {
  bool _coldStartPending = true;

  Future<AdOpenResult?> onResume(AdLinkService service) async {
    if (_coldStartPending) {
      _coldStartPending = false;
      return null;
    }
    return service.openPopAd();
  }
}
