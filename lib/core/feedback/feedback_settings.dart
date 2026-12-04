import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// v5.7 Motion + SFX + Haptics layer — the four user-facing feedback
/// settings required by the master rules, persisted with
/// shared_preferences and applied instantly (no restart):
///
///  - Sound effects on/off
///  - Master SFX volume (0.0–1.0, default 0.5)
///  - Haptic feedback on/off
///  - Reduce animations on/off (also honors system
///    MediaQuery.disableAnimations at the widget layer)
class FeedbackSettings {
  const FeedbackSettings({
    required this.soundEffects,
    required this.volume,
    required this.haptics,
    required this.reduceAnimations,
  });

  static const FeedbackSettings defaults = FeedbackSettings(
    soundEffects: true,
    volume: 0.5,
    haptics: true,
    reduceAnimations: false,
  );

  final bool soundEffects;
  final double volume;
  final bool haptics;
  final bool reduceAnimations;

  FeedbackSettings copyWith({
    bool? soundEffects,
    double? volume,
    bool? haptics,
    bool? reduceAnimations,
  }) {
    return FeedbackSettings(
      soundEffects: soundEffects ?? this.soundEffects,
      volume: volume ?? this.volume,
      haptics: haptics ?? this.haptics,
      reduceAnimations: reduceAnimations ?? this.reduceAnimations,
    );
  }
}

/// Storage keys — namespaced so they can never collide with other
/// StreamX preference groups (watchlist, search history, theme mode…).
abstract final class FeedbackSettingsKeys {
  static const String soundEffects = 'streamx_sfx_enabled';
  static const String volume = 'streamx_sfx_volume';
  static const String haptics = 'streamx_haptics_enabled';
  static const String reduceAnimations = 'streamx_reduce_animations';
}

class FeedbackSettingsController extends Notifier<FeedbackSettings> {
  @override
  FeedbackSettings build() {
    _load();
    return FeedbackSettings.defaults;
  }

  Future<void> _load() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      state = FeedbackSettings(
        soundEffects: prefs.getBool(FeedbackSettingsKeys.soundEffects) ?? true,
        volume: prefs.getDouble(FeedbackSettingsKeys.volume) ?? 0.5,
        haptics: prefs.getBool(FeedbackSettingsKeys.haptics) ?? true,
        reduceAnimations:
            prefs.getBool(FeedbackSettingsKeys.reduceAnimations) ?? false,
      );
    } on Object {
      // Storage unavailable → defaults stay in place.
    }
  }

  Future<void> setSoundEffects(bool value) => _write(
        (prefs) => prefs.setBool(FeedbackSettingsKeys.soundEffects, value),
        (s) => s.copyWith(soundEffects: value),
      );

  Future<void> setVolume(double value) => _write(
        (prefs) => prefs.setDouble(FeedbackSettingsKeys.volume, value),
        (s) => s.copyWith(volume: value),
      );

  Future<void> setHaptics(bool value) => _write(
        (prefs) => prefs.setBool(FeedbackSettingsKeys.haptics, value),
        (s) => s.copyWith(haptics: value),
      );

  Future<void> setReduceAnimations(bool value) => _write(
        (prefs) =>
            prefs.setBool(FeedbackSettingsKeys.reduceAnimations, value),
        (s) => s.copyWith(reduceAnimations: value),
      );

  /// Optimistic update (UI reacts instantly) followed by the
  /// best-effort persistence write.
  Future<void> _write(
    Future<void> Function(SharedPreferences prefs) write,
    FeedbackSettings Function(FeedbackSettings current) transform,
  ) async {
    state = transform(state);
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await write(prefs);
    } on Object {
      // In-memory state is already applied; persistence is best-effort.
    }
  }
}

final NotifierProvider<FeedbackSettingsController, FeedbackSettings>
    feedbackSettingsProvider =
    NotifierProvider<FeedbackSettingsController, FeedbackSettings>(
  FeedbackSettingsController.new,
);
