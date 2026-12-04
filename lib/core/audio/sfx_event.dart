/// v5.7 Motion + SFX layer — the closed vocabulary of UI sounds.
///
/// Every event maps 1:1 to a sound file in `assets/sfx/`
/// (`<event>.mp3`). Sounds must stay short (<1.2s), soft and premium —
/// glassy clicks, soft whooshes, gentle chimes.
enum SfxEvent {
  /// Generic light tap on buttons/icons.
  tap,

  /// Bottom-nav tab change (fade-through moment).
  tabSwitch,

  /// Success confirmations (bookmark added, export done…).
  success,

  /// Failures (network error, invalid code…).
  error,

  /// KuroCoins credited (claim, redeem, spin win).
  coinClaim,

  /// Small counter tick while a coin count animates up.
  coinCount,

  /// Rewarded ad finished / sponsored fallback accepted.
  adReward,

  /// Premium/VIP unlocked (redeem 99%/1% or purchase).
  premiumUnlock,

  /// Daily check-in stamped.
  checkIn,

  /// Switch flipped ON.
  toggleOn,

  /// Switch flipped OFF.
  toggleOff,

  /// Horizontal swipe/drag on carousels.
  swipe,

  /// Manga reader page turn.
  pageTurn,

  /// New notification arrives.
  notification,

  /// Player starts playback.
  playerPlay,

  /// Player pauses playback.
  playerPause,

  /// Skip-intro button (allowed during video playback).
  skipIntro,

  /// Next-episode button (allowed during video playback).
  nextEpisode,

  /// Splash brand reveal.
  splash,
}

/// Events that are allowed to play even while a video is actively
/// playing (master rule: skip intro, next episode, lock — lock maps to
/// [SfxEvent.tap] in the player chrome).
const Set<SfxEvent> kPlayerSafeSfxEvents = <SfxEvent>{
  SfxEvent.skipIntro,
  SfxEvent.nextEpisode,
  SfxEvent.tap, // lock button in player chrome
  SfxEvent.playerPlay,
  SfxEvent.playerPause,
};
