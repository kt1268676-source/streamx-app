/// Completion status of a watch-history row (server-decided; a client
/// can never forge completion state — the save RPC decides per rules).
enum CompletionState { watching, completed }

/// One row of the user's watch history: a playback checkpoint used by
/// the "Continue Watching" rail and profile history list.
///
/// Rows join display metadata from `content`/`episodes` with aliases —
/// the model itself stays provider-neutral and playback-URL-free.
class WatchHistoryItem {
  const WatchHistoryItem({
    required this.id,
    required this.userId,
    required this.contentId,
    this.episodeId,
    required this.positionSeconds,
    this.durationSeconds,
    required this.state,
    required this.lastWatchedAt,
    this.contentTitle,
    this.contentPosterUrl,
    this.contentBannerUrl,
    this.contentKind,
    this.episodeTitle,
    this.episodeNumber,
  });

  final String id;
  final String userId;

  final String contentId;

  /// null = movie-level history row (no episode).
  final String? episodeId;

  /// Resume point.
  final int positionSeconds;

  final int? durationSeconds;
  final CompletionState state;
  final DateTime lastWatchedAt;

  // --- Joined display metadata (optional; may be empty embeds) ---
  final String? contentTitle;
  final String? contentPosterUrl;
  final String? contentBannerUrl;

  /// 'anime' or 'movie' (string to avoid re-parsing the full row).
  final String? contentKind;
  final String? episodeTitle;
  final int? episodeNumber;

  CompletionState get completionState => state;
  bool get isCompleted => state == CompletionState.completed;
  bool get isEpisode => episodeId != null;

  /// 0..1 fraction for progress bars; null when no duration known yet.
  double? get progressFraction {
    final int? duration = durationSeconds;
    if (duration == null || duration <= 0) {
      return null;
    }
    return (positionSeconds / duration).clamp(0.0, 1.0);
  }

  factory WatchHistoryItem.fromMap(Map<String, dynamic> map) {
    final Object? stateRaw = map['completion_state'];
    final CompletionState state;
    switch (stateRaw) {
      case 'completed':
        state = CompletionState.completed;
      case 'watching':
        state = CompletionState.watching;
      default:
        throw ArgumentError.value(
          stateRaw,
          'completion_state',
          'Unknown watch-history completion state.',
        );
    }

    final Map<String, dynamic> content =
        (map['content'] is Map<String, dynamic>)
            ? map['content'] as Map<String, dynamic>
            : const <String, dynamic>{};
    final Map<String, dynamic> episode =
        (map['episode'] is Map<String, dynamic>)
            ? map['episode'] as Map<String, dynamic>
            : const <String, dynamic>{};

    final Object? kindRaw = content['content_type'];
    switch (kindRaw) {
      case 'anime':
      case 'movie':
      case null:
        break;
      default:
        // Reuse the catalog parse rules for defense in depth.
        throw ArgumentError.value(
          kindRaw,
          'content_type',
          'Unknown content type inside watch-history embed.',
        );
    }

    return WatchHistoryItem(
      id: map['id'] as String,
      userId: map['user_id'] as String,
      contentId: map['content_id'] as String,
      episodeId: map['episode_id'] as String?,
      positionSeconds: (map['current_position_seconds'] as num?)?.toInt() ?? 0,
      durationSeconds:
          (map['total_duration_seconds'] as num?)?.toInt(),
      state: state,
      lastWatchedAt:
          DateTime.parse(map['last_watched_at'] as String).toUtc(),
      contentTitle: content['title'] as String?,
      contentPosterUrl: content['poster_url'] as String?,
      contentBannerUrl: content['banner_url'] as String?,
      contentKind: kindRaw as String?,
      episodeTitle: episode['title'] as String?,
      episodeNumber: (episode['episode_number'] as num?)?.toInt(),
    );
  }

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'id': id,
      'user_id': userId,
      'content_id': contentId,
      'episode_id': episodeId,
      'current_position_seconds': positionSeconds,
      'total_duration_seconds': durationSeconds,
      'completion_state': state.name,
      'last_watched_at': lastWatchedAt.toIso8601String(),
    };
  }
}
