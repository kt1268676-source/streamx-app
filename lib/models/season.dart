/// Season row for anime/TV content (movies never reach this level).
class Season {
  const Season({
    required this.id,
    required this.contentId,
    required this.seasonNumber,
    this.title,
    this.posterUrl,
  });

  final String id;
  final String contentId;
  final int seasonNumber;
  final String? title;
  final String? posterUrl;

  factory Season.fromMap(Map<String, dynamic> map) {
    return Season(
      id: map['id'] as String,
      contentId: map['content_id'] as String,
      seasonNumber: (map['season_number'] as num?)?.toInt() ?? 1,
      title: map['title'] as String?,
      posterUrl: map['poster_url'] as String?,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'content_id': contentId,
      'season_number': seasonNumber,
      'title': title,
      'poster_url': posterUrl,
    };
  }
}
