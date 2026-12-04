import '../../../models/resolved_video_source.dart';

/// Whether the platform engine behind `video_player` (ExoPlayer on
/// Android, AVPlayer on iOS) can decode this stream type directly.
///
/// HLS and progressive MP4 are decodable today. Embed pages need a web
/// surface (hosting phase); the player shows an informative state for
/// those instead of guessing — a display-lifetime decision only, never
/// provider-specific logic leaking into the player.
bool isDirectlyPlayable(StreamType type) =>
    type == StreamType.hls || type == StreamType.mp4;
