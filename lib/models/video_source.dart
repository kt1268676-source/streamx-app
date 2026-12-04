/// Availability of a video source.
enum VideoSourceStatus { active, inactive }

/// Provider-neutral video target for an episode or a whole movie.
///
/// CRITICAL design rule: NO raw streaming URLs are stored in the app or
/// in the tables. [provider] identifies the hosting integration (future
/// phase: R2/HLS/Mux/MTProto adapters) and [providerReference] is the
/// opaque key owned by that provider. The resolution to a playable URL
/// happens in the player/hosting layer only.
class VideoSource {
  const VideoSource({
    required this.id,
    required this.contentId,
    required this.provider,
    required this.providerReference,
    required this.quality,
    required this.language,
    this.episodeId,
    this.status = VideoSourceStatus.inactive,
    this.sortOrder = 0,
  });

  final String id;
  final String contentId;

  /// Null for movie-level sources; episode id for episode sources.
  final String? episodeId;

  final String provider;
  final String providerReference;
  final String quality;

  /// e.g. 'hindi', 'english', 'japanese'.
  final String language;
  final VideoSourceStatus status;
  final int sortOrder;

  bool get isActive => status == VideoSourceStatus.active;

  /// Copy with overridden provider-neutral fields. Used by the player's
  /// language switcher to re-resolve the SAME catalog row with a different
  /// audio language without inventing a new source row.
  VideoSource copyWith({String? quality, String? language}) {
    return VideoSource(
      id: id,
      contentId: contentId,
      episodeId: episodeId,
      provider: provider,
      providerReference: providerReference,
      quality: quality ?? this.quality,
      language: language ?? this.language,
      status: status,
      sortOrder: sortOrder,
    );
  }


  factory VideoSource.fromMap(Map<String, dynamic> map) {
    return VideoSource(
      id: map['id'] as String,
      contentId: map['content_id'] as String,
      episodeId: map['episode_id'] as String?,
      provider: map['provider'] as String? ?? '',
      providerReference: map['provider_reference'] as String? ?? '',
      quality: map['quality'] as String? ?? '720p',
      language: map['language'] as String? ?? 'english',
      status: _parseStatus(map['status'] as String?),
      sortOrder: (map['sort_order'] as int?) ?? 0,
    );
  }

  static VideoSourceStatus _parseStatus(String? value) {
    switch (value) {
      case 'active':
        return VideoSourceStatus.active;
      case 'inactive':
        return VideoSourceStatus.inactive;
      default:
        throw ArgumentError.value(
          value,
          'status',
          'Unknown video source status.',
        );
    }
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'content_id': contentId,
      'episode_id': episodeId,
      'provider': provider,
      'provider_reference': providerReference,
      'quality': quality,
      'language': language,
      'status': status.name,
      'sort_order': sortOrder,
    };
  }
}
