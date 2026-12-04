import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../feedback/feedback_settings.dart';
import 'sfx_event.dart';

/// Pure gate logic — extracted so it can be unit-tested without any
/// platform audio channel.
@visibleForTesting
bool sfxAllowed(
  SfxEvent event,
  FeedbackSettings settings, {
  required bool videoActive,
  required bool landscape,
}) {
  if (!settings.soundEffects) return false;
  if (landscape) return false;
  if (videoActive && !kPlayerSafeSfxEvents.contains(event)) return false;
  return true;
}

/// Pure rate-limit check: same sound may not retrigger within [limit].
@visibleForTesting
bool isRateLimited(DateTime? last, DateTime now, Duration limit) =>
    last != null && now.difference(last) < limit;

/// v5.7 Motion + SFX layer — the single UI sound engine.
///
/// Contract (master rules):
///  - Every sound is preloaded ONCE at app start (low-latency players,
///    reused per event — never a new player per tap).
///  - Same sound cannot retrigger within 80ms (rate limit).
///  - Master volume comes from [feedbackSettingsProvider] (default 0.5).
///  - AudioContext mixes with others: SFX never stops the user's music
///    or other apps' audio.
///  - While a video is actively playing, ALL UI SFX are muted except
///    the player-safe events (skip intro / next episode / lock-tap),
///    and everything is muted when the player is fullscreen landscape.
///
/// Missing/corrupt sound files degrade to silence — every IO call is
/// guarded, the app never crashes on audio.
class SfxService {
  SfxService(this._ref) {
    _preload();
  }

  final Ref _ref;

  /// One dedicated low-latency player per event, created at startup.
  final Map<SfxEvent, AudioPlayer> _players = <SfxEvent, AudioPlayer>{};

  /// Last play time per event — enforces the 80ms same-sound rate
  /// limit (master rule).
  final Map<SfxEvent, DateTime> _lastPlayed = <SfxEvent, DateTime>{};

  static const Duration _rateLimit = Duration(milliseconds: 80);

  /// Set by the player screen while video playback is active.
  bool _videoPlaybackActive = false;

  /// Set by the player screen while it is fullscreen landscape.
  bool _playerLandscape = false;

  void _preload() {
    for (final SfxEvent event in SfxEvent.values) {
      final AudioPlayer player = AudioPlayer(playerId: 'sfx_${event.name}');
      player.setPlayerMode(PlayerMode.lowLatency);
      player.setReleaseMode(ReleaseMode.stop);
      _configureMixWithOthers(player);
      _players[event] = player;
      player
          .setSourceAsset(_assetFor(event))
          .then((_) => player
              .setVolume(_ref.read(feedbackSettingsProvider).volume))
          .onError((Object _, StackTrace stackTrace) => debugPrint(
              '[StreamX][SFX] preload failed: ${_assetFor(event)}'));
    }
  }

  /// SFX mix with other audio: sonification usage + ambient category +
  /// mixWithOthers on both platforms.
  Future<void> _configureMixWithOthers(AudioPlayer player) async {
    try {
      await player.setAudioContext(
        AudioContext(
          android: const AudioContextAndroid(
            isSpeakerphoneOn: false,
            stayAwake: false,
            contentType: AndroidContentType.sonification,
            usageType: AndroidUsageType.assistanceSonification,
            audioFocus: AndroidAudioFocus.none,
          ),
          iOS: AudioContextIOS(
            // mixWithOthers is only legal on playback / playAndRecord /
            // multiRoute (ambient already mixes implicitly).
            category: AVAudioSessionCategory.playback,
            options: const <AVAudioSessionOptions>{
              AVAudioSessionOptions.mixWithOthers,
            },
          ),
        ),
      );
    } on Object {
      // Audio context configuration is best-effort; playback still works.
    }
  }

  String _assetFor(SfxEvent event) {
    // Enum names are camelCase; asset files are snake_case.
    final String file = switch (event) {
      SfxEvent.tap => 'tap',
      SfxEvent.tabSwitch => 'tab_switch',
      SfxEvent.success => 'success',
      SfxEvent.error => 'error',
      SfxEvent.coinClaim => 'coin_claim',
      SfxEvent.coinCount => 'coin_count',
      SfxEvent.adReward => 'ad_reward',
      SfxEvent.premiumUnlock => 'premium_unlock',
      SfxEvent.checkIn => 'check_in',
      SfxEvent.toggleOn => 'toggle_on',
      SfxEvent.toggleOff => 'toggle_off',
      SfxEvent.swipe => 'swipe',
      SfxEvent.pageTurn => 'page_turn',
      SfxEvent.notification => 'notification',
      SfxEvent.playerPlay => 'player_play',
      SfxEvent.playerPause => 'player_pause',
      SfxEvent.skipIntro => 'skip_intro',
      SfxEvent.nextEpisode => 'next_episode',
      SfxEvent.splash => 'splash',
    };
    return 'sfx/$file.mp3';
  }

  /// The player screen calls this on enter/dispose so UI sounds mute
  /// while the user is watching something.
  void setVideoPlaybackActive(bool active) => _videoPlaybackActive = active;

  /// The player screen calls this on orientation changes; fullscreen
  /// landscape fully mutes SFX.
  void setPlayerLandscape(bool landscape) => _playerLandscape = landscape;

  /// True when this event may sound right now.
  @visibleForTesting
  bool isAllowed(SfxEvent event, FeedbackSettings settings) => sfxAllowed(
        event,
        settings,
        videoActive: _videoPlaybackActive,
        landscape: _playerLandscape,
      );

  /// Plays [event]. Rate-limited per event (80ms), volume comes from
  /// the persisted settings. Safe to call from anywhere.
  Future<void> play(SfxEvent event) async {
    final FeedbackSettings settings = _ref.read(feedbackSettingsProvider);
    if (!isAllowed(event, settings)) return;

    final DateTime now = DateTime.now();
    final DateTime? last = _lastPlayed[event];
    if (isRateLimited(last, now, _rateLimit)) return;
    _lastPlayed[event] = now;

    final AudioPlayer? player = _players[event];
    if (player == null) return;

    final String path = _assetFor(event);

    try {
      await player.setVolume(settings.volume);
      await player.stop();
      // Preload is fire-and-forget at startup, so the asset source may not be
      // bound yet when the user taps. Bind it explicitly then play so UI
      // sounds actually come through even on the first tap.
      await player.setSourceAsset(path);
      await player.play(AssetSource(path));
    } on Object catch (error) {
      // Playback hiccup — log it (silently degrading hid real failures) and
      // degrade to silence so the app never crashes on audio.
      debugPrint('[StreamX][SFX] play failed for ${event.name} ($path): $error');
    }
  }

  /// Re-applies the master volume to every preloaded player (called
  /// when the user drags the settings slider).
  Future<void> applyVolume(double volume) async {
    for (final AudioPlayer player in _players.values) {
      try {
        await player.setVolume(volume);
      } on Object {
        // Best-effort.
      }
    }
  }

  /// Releases every player (app teardown / tests).
  Future<void> disposeAll() async {
    for (final AudioPlayer player in _players.values) {
      try {
        await player.dispose();
      } on Object {
        // Best-effort.
      }
    }
    _players.clear();
  }
}

/// The one and only SFX entry point. Screens NEVER create players —
/// they call [SfxService.play] (usually via [FeedbackService.trigger]).
final Provider<SfxService> sfxServiceProvider = Provider<SfxService>(
  (Ref ref) => SfxService(ref),
);
