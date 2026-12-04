/// Episode row — always owned by a season of a piece of content.
class Episode {
  const Episode({
    required this.id,
    required this.contentId,
    required this.seasonId,
    required this.episodeNumber,
    required this.title,
    this.thumbnailUrl,
    this.durationSeconds,
    this.introEndSeconds,
    this.published = false,
  });

  final String id;
  final String contentId;
  final String seasonId;
  final int episodeNumber;
  final String title;
  final String? thumbnailUrl;

  /// Duration in seconds (formatted by presenters, not stored here).
  final int? durationSeconds;

  /// Optional upstream intro-end metadata (admin/import use only; the player
  /// no longer renders a Skip Intro control).
  final int? introEndSeconds;

  /// Drafts never reach end users (server RLS); the admin panel reads
  /// drafts too, so it shows this flag instead of hiding rows.
  final bool published;

  Episode copyWith({
    String? id,
    String? contentId,
    String? seasonId,
    int? episodeNumber,
    String? title,
    String? thumbnailUrl,
    int? durationSeconds,
    int? introEndSeconds,
    bool? published,
  }) {
    return Episode(
      id: id ?? this.id,
      contentId: contentId ?? this.contentId,
      seasonId: seasonId ?? this.seasonId,
      episodeNumber: episodeNumber ?? this.episodeNumber,
      title: title ?? this.title,
      thumbnailUrl: thumbnailUrl ?? this.thumbnailUrl,
      durationSeconds: durationSeconds ?? this.durationSeconds,
      introEndSeconds: introEndSeconds ?? this.introEndSeconds,
      published: published ?? this.published,
    );
  }

  factory Episode.fromMap(Map<String, dynamic> map) {
    return Episode(
      id: map['id'] as String,
      contentId: map['content_id'] as String,
      seasonId: map['season_id'] as String,
      episodeNumber: (map['episode_number'] as num?)?.toInt() ?? 1,
      title: map['title'] as String? ?? '',
      thumbnailUrl: map['thumbnail_url'] as String?,
      durationSeconds: (map['duration_seconds'] as num?)?.toInt(),
      introEndSeconds: (map['intro_end_seconds'] as num?)?.toInt(),
      published: (map['status'] as String?) == 'published',
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'content_id': contentId,
      'season_id': seasonId,
      'episode_number': episodeNumber,
      'title': title,
      'thumbnail_url': thumbnailUrl,
      'duration_seconds': durationSeconds,
      'intro_end_seconds': introEndSeconds,
    };
  }
}
