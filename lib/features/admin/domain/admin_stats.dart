/// Dashboard counters returned by the `admin_content_stats` RPC
/// (schema 008). The server refuses non-admin callers, so this model
/// is only ever built from a trusted payload.
class AdminStats {
  const AdminStats({
    this.titles = 0,
    this.movies = 0,
    this.anime = 0,
    this.published = 0,
    this.unpublished = 0,
    this.vipTitles = 0,
    this.seasons = 0,
    this.episodes = 0,
    this.sources = 0,
    this.categories = 0,
  });

  final int titles;
  final int movies;
  final int anime;
  final int published;
  final int unpublished;
  final int vipTitles;
  final int seasons;
  final int episodes;
  final int sources;
  final int categories;

  /// Draft + published titles counter shown on the dashboard card.
  String get titlesLabel => titles.toString();

  factory AdminStats.fromMap(Map<String, dynamic> map) {
    return AdminStats(
      titles: _count(map['titles']),
      movies: _count(map['movies']),
      anime: _count(map['anime']),
      published: _count(map['published']),
      unpublished: _count(map['unpublished']),
      vipTitles: _count(map['vip_titles']),
      seasons: _count(map['seasons']),
      episodes: _count(map['episodes']),
      sources: _count(map['sources']),
      categories: _count(map['categories']),
    );
  }

  /// Postgres counts arrive as int (or num); be tolerant of stringy
  /// forms from alternative serializations without ever crashing the
  /// dashboard.
  static int _count(Object? value) {
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value) ?? 0;
    return 0;
  }
}
