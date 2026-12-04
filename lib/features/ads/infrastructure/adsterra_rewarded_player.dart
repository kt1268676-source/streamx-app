import 'package:flutter/material.dart';

import '../../../app/router/streamx_router.dart';
import '../presentation/ad_presentation.dart';
import 'ad_link_service.dart';

/// Kept for compatibility with the existing reward controller/tests; link
/// ads have no ad-unit ID, so this is only a label for the flow.
const String kTestRewardedAdUnitId = 'adsterra-link';

/// Device-side result of showing a rewarded ad. An outcome never credits
/// coins by itself — only the server-side claim does.
enum RewardedAdOutcome {
  /// The user opened the ad, waited and claimed the reward callback.
  completed,

  /// Sheet closed without claiming (early exit).
  dismissed,

  /// No usable ad link / no navigator available.
  unavailable,

  /// The link could not be opened.
  failed,
}

/// Abstraction over rewarded-ad playback so the reward orchestration
/// (session → show → claim) never touches the link launcher directly and
/// tests can drive every outcome deterministically.
abstract interface class RewardedAdPlayer {
  Future<RewardedAdOutcome> showRewardedAd({required String adUnitId});
}

/// Adsterra link-backed rewarded adapter. `adUnitId` is kept only for seam
/// compatibility — the actual URL comes from [AdLinkService] resolver.
final class AdsterraRewardedAdPlayer implements RewardedAdPlayer {
  const AdsterraRewardedAdPlayer(this._service);

  final AdLinkService _service;

  @override
  Future<RewardedAdOutcome> showRewardedAd({
    required String adUnitId,
  }) async {
    final BuildContext? context = StreamXRouter.rootNavigatorKey.currentContext;
    if (context == null) return RewardedAdOutcome.unavailable;
    if (!_service.adsAllowed) return RewardedAdOutcome.unavailable;

    final bool rewarded = await showRewardedAdFlow(
      context: context,
      service: _service,
      onRewardEarned: () async => true,
    );
    return rewarded ? RewardedAdOutcome.completed : RewardedAdOutcome.dismissed;
  }
}
