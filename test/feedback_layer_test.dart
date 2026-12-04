import 'package:flutter_test/flutter_test.dart';
import 'package:streamx/core/audio/sfx_event.dart';
import 'package:streamx/core/audio/sfx_service.dart';
import 'package:streamx/core/feedback/feedback_settings.dart';

/// Phase S6 audit — pure, platform-free checks for the two invariants
/// that matter most: video mute gate + same-sound 80ms rate limit.
void main() {
  const FeedbackSettings enabled = FeedbackSettings.defaults;
  const FeedbackSettings muted = FeedbackSettings(
    soundEffects: false,
    volume: 0.5,
    haptics: true,
    reduceAnimations: false,
  );

  group('SFX gate (no sounds during video playback)', () {
    test('all events allowed in a normal screen', () {
      for (final SfxEvent event in SfxEvent.values) {
        expect(
          sfxAllowed(event, enabled,
              videoActive: false, landscape: false),
          isTrue,
          reason: '$event should sound outside the player',
        );
      }
    });

    test('video playback mutes every non-player-safe event', () {
      for (final SfxEvent event in SfxEvent.values) {
        final bool allowed = sfxAllowed(event, enabled,
            videoActive: true, landscape: false);
        expect(
          allowed,
          kPlayerSafeSfxEvents.contains(event),
          reason: '$event gate mismatch during playback',
        );
      }
    });

    test('landscape mutes absolutely everything', () {
      for (final SfxEvent event in SfxEvent.values) {
        expect(
          sfxAllowed(event, enabled, videoActive: true, landscape: true),
          isFalse,
          reason: '$event must be silent in fullscreen landscape',
        );
      }
    });

    test('sound-effects toggle mutes absolutely everything', () {
      for (final SfxEvent event in SfxEvent.values) {
        expect(
          sfxAllowed(event, muted, videoActive: false, landscape: false),
          isFalse,
          reason: '$event must respect the settings toggle',
        );
      }
    });
  });

  group('rate limit (sounds never stack)', () {
    final DateTime now = DateTime(2026, 1, 1, 12);
    const Duration limit = Duration(milliseconds: 80);

    test('first play is never rate limited', () {
      expect(isRateLimited(null, now, limit), isFalse);
    });

    test('retrigger inside 80ms is blocked', () {
      expect(isRateLimited(now.subtract(const Duration(milliseconds: 79)), now, limit),
          isTrue);
    });

    test('retrigger at or after 80ms is allowed', () {
      expect(isRateLimited(now.subtract(const Duration(milliseconds: 80)), now, limit),
          isFalse);
      expect(isRateLimited(now.subtract(const Duration(milliseconds: 200)), now, limit),
          isFalse);
    });
  });
}
