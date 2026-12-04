import 'package:streamx/core/constants/language_codes.dart';

import 'video_source.dart';

/// How the resolved stream must be decoded by the player engine.
enum StreamType {
  hls('HLS'),
  mp4('MP4'),
  embed('Embed');

  const StreamType(this.label);

  /// Human-readable label (UI-safe, provider names never surface here).
  final String label;

  /// Best-effort classification from a URL/file extension. Anything not
  /// recognised stays [StreamType.embed] (page-based playback).
  static StreamType ofUrl(String url) {
    final String path = url.split('?').first.toLowerCase();
    if (path.endsWith('.m3u8') || path.contains('.m3u8')) {
      return StreamType.hls;
    }
    if (path.endsWith('.mp4') || path.endsWith('.mov') || path.endsWith('.m4v')) {
      return StreamType.mp4;
    }
    return StreamType.embed;
  }
}

/// A selectable audio language advertised by a resolved source.
///
/// Castle/aggregator providers can serve several audio tracks for the same
/// title; the player turns these into language chips and re-resolves the
/// source with the chosen `language` tag.
class AudioTrackOption {
  const AudioTrackOption({required this.language, required this.label});

  /// Standardized tag ('hi', 'en', 'ta', ...).
  final String language;

  /// Human-readable name ('Hindi', 'English', ...).
  final String label;

  @override
  String toString() => 'AudioTrackOption($language, $label)';
}

/// A selectable subtitle track advertised by a resolved source.
///
/// [url] is always absolute (relative provider paths are resolved against
/// the provider origin before reaching the player).
class SubtitleTrackOption {
  const SubtitleTrackOption({
    required this.language,
    required this.label,
    required this.url,
  });

  /// Standardized tag ('en', 'hi', ...).
  final String language;

  /// Human-readable label shown in the CC sheet.
  final String label;

  /// Absolute VTT/SRT URL.
  final String url;

  @override
  String toString() => 'SubtitleTrackOption($language, $label)';
}

/// Playable result of resolving a catalog [VideoSource] against a host
/// adapter. This is the ONLY object the player layer consumes.
///
/// Design rules:
///  - has playbackUrl: the resolved, time-limited URL/signature/reference.
///  - carries streamType (hls / mp4 / embed), quality and language so the
///    UI can label playback WITHOUT knowing which provider served it.
///  - optional headers for secure origins (referer/UA/cookies when the
///    host requires them).
///  - expiry is first-class: expired results must never be fed to the
///    engine — the service re-resolves instead.
class ResolvedVideoSource {
  const ResolvedVideoSource({
    required this.sourceId,
    required this.playbackUrl,
    required this.streamType,
    required this.quality,
    required this.language,
    this.headers = const <String, String>{},
    this.expiresAt,
    this.audioTracks = const <AudioTrackOption>[],
    this.subtitleTracks = const <SubtitleTrackOption>[],
  });

  /// The catalog `video_sources.id` this playback was resolved from.
  final String sourceId;

  /// Resolved playback URL (HLS manifest, file URL, or embed page URL).
  final String playbackUrl;

  final StreamType streamType;

  /// e.g. '720p', '1080p' — carried over from the catalog row for labels.
  final String quality;

  /// e.g. 'hindi', 'english', 'japanese'.
  final String language;

  /// Optional request headers the engine must send (secure origins).
  final Map<String, String> headers;

  /// When the link dies; null = the adapter guarantees it is stable.
  final DateTime? expiresAt;

  /// Audio languages this provider can serve for the same title. Empty when
  /// the provider does not advertise alternatives (e.g. catalog rows already
  /// enumerate language variants in `video_sources`).
  final List<AudioTrackOption> audioTracks;

  /// Subtitle tracks the provider advertised for this stream (absolute URLs).
  final List<SubtitleTrackOption> subtitleTracks;

  /// True if the link is already past its lifetime.
  bool get isExpired => expiresAt != null && expiresAt!.isBefore(DateTime.now());

  /// Standardized language tag ('en' / 'hi' / 'ja' / 'ta' / 'te') for the
  /// player's language selector (Phase 16). The catalog row's long-form
  /// language name is mapped here — unknown names degrade to the default
  /// tag instead of breaking playback.
  String get languageTag => standardizeLanguageTag(language);
}
