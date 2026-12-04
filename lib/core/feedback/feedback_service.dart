import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../audio/sfx_event.dart';
import '../audio/sfx_service.dart';
import 'feedback_settings.dart';

/// v5.7 Motion + SFX layer — the ONE call sites use for user feedback.
///
/// Every trigger pairs a sound with a matching haptic (master rule:
/// sound alone is not allowed). The visual half of the pair is the
/// caller's own animation (scale bounce, color pulse…) driven by the
/// constants in `core/theme/motion.dart` — screen-level motion lives
/// with the screen, system-level sound+haptic live here.
///
/// Haptic map (master rules, respected only when the haptics setting
/// is on):
///   tap            → selectionClick
///   success/claim  → lightImpact
///   error          → mediumImpact
///   premium unlock → heavyImpact
enum FeedbackType {
  tap(SfxEvent.tap, _Haptic.selectionClick),
  tabSwitch(SfxEvent.tabSwitch, _Haptic.selectionClick),
  success(SfxEvent.success, _Haptic.light),
  error(SfxEvent.error, _Haptic.medium),
  coinClaim(SfxEvent.coinClaim, _Haptic.light),
  coinCount(SfxEvent.coinCount, _Haptic.none),
  adReward(SfxEvent.adReward, _Haptic.light),
  premiumUnlock(SfxEvent.premiumUnlock, _Haptic.heavy),
  checkIn(SfxEvent.checkIn, _Haptic.light),
  swipe(SfxEvent.swipe, _Haptic.selectionClick),
  pageTurn(SfxEvent.pageTurn, _Haptic.selectionClick),
  notification(SfxEvent.notification, _Haptic.light),
  playerPlay(SfxEvent.playerPlay, _Haptic.selectionClick),
  playerPause(SfxEvent.playerPause, _Haptic.selectionClick),
  skipIntro(SfxEvent.skipIntro, _Haptic.selectionClick),
  nextEpisode(SfxEvent.nextEpisode, _Haptic.selectionClick),
  splash(SfxEvent.splash, _Haptic.none);

  const FeedbackType(this.sfx, this.haptic);

  final SfxEvent sfx;

  /// Haptic kind is internal; call sites only pick a [FeedbackType].
  // ignore: library_private_types_in_public_api
  final _Haptic haptic;
}

/// Internal haptic vocabulary (maps onto HapticFeedback calls).
enum _Haptic { none, selectionClick, light, medium, heavy }

class FeedbackService {
  FeedbackService(this._ref);

  final Ref _ref;

  /// Triggers sound + haptic for [type]. Nothing visual is drawn here —
  /// pair with a motion.dart-timed animation at the call site.
  ///
  /// [toggleOn] is the optional switch value; when provided the SFX
  /// event becomes toggleOn/toggleOff instead of the type's own sound.
  Future<void> trigger(FeedbackType type, {bool? toggleOn}) async {
    final FeedbackSettings settings =
        _ref.read(feedbackSettingsProvider);

    // 1) Haptic (respects the haptics setting).
    if (settings.haptics) {
      switch (type.haptic) {
        case _Haptic.none:
          break;
        case _Haptic.selectionClick:
          HapticFeedback.selectionClick();
        case _Haptic.light:
          HapticFeedback.lightImpact();
        case _Haptic.medium:
          HapticFeedback.mediumImpact();
        case _Haptic.heavy:
          HapticFeedback.heavyImpact();
      }
    }

    // 2) Sound (respects soundEffects/volume/video-active gates inside
    //    SfxService; toggle overrides the default event).
    final SfxEvent event = toggleOn == null
        ? type.sfx
        : (toggleOn ? SfxEvent.toggleOn : SfxEvent.toggleOff);
    await _ref.read(sfxServiceProvider).play(event);
  }
}

final Provider<FeedbackService> feedbackServiceProvider =
    Provider<FeedbackService>((Ref ref) => FeedbackService(ref));
