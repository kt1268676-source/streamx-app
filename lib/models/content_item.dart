import 'category.dart';

/// The two supported content verticals.
enum ContentType { anime, movie, webSeries }

/// Publication status — only `published` rows reach end users (also
/// enforced server-side by RLS; defense in depth here).
enum ContentStatus { published, unpublished }

/// Anime/movie title card from the `content` table.
///
/// IMPORTANT (provider-neutral rule): this model never carries stream
/// URLs. Playback targets live in `VideoSource` (provider + reference).
class ContentItem {
  const ContentItem({
    required this.id,
    required this.title,
    required this.type,
    this.description,
    this.posterUrl,
    this.bannerUrl,
    this.releaseYear,
    this.rating,
    this.status = ContentStatus.published,
    this.isVip = false,
    this.categories = const [],
  });

  final String id;
  final String title;
  final ContentType type;
  final String? description;
  final String? posterUrl;
  final String? bannerUrl;
  final int? releaseYear;

  /// 0.0–10.0 (Supabase numeric(3,1)).
  final double? rating;
  final ContentStatus status;

  /// Premium/VIP flag — gates playback in the player/premium phases.
  final bool isVip;

  /// Joined from `content_categories` when requested.
  final List<Category> categories;

  factory ContentItem.fromMap(Map<String, dynamic> map) {
    final Object? joined = map['content_categories'];
    final List<Category> categories = joined is List
        ? joined
            .whereType<Map<String, dynamic>>()
            // Orphaned links (category deleted) arrive as `categories: null`
            // — skip them instead of crashing the whole shelf.
            .where((Map<String, dynamic> link) =>
                link['categories'] is Map<String, dynamic>)
            .map(
              (Map<String, dynamic> link) => Category.fromMap(
                link['categories'] as Map<String, dynamic>,
              ),
            )
            .toList(growable: false)
        : const [];

    return ContentItem(
      id: map['id'] as String,
      title: map['title'] as String? ?? '',
      type: _parseType(map['content_type'] as String?),
      description: map['description'] as String?,
      posterUrl: map['poster_url'] as String?,
      bannerUrl: map['banner_url'] as String?,
      releaseYear: (map['release_year'] as num?)?.toInt(),
      rating: (map['rating'] as num?)?.toDouble(),
      status: _parseStatus(map['status'] as String?),
      isVip: map['is_vip'] as bool? ?? false,
      categories: categories,
    );
  }

  static ContentType _parseType(String? value) {
    switch (value) {
      case 'anime':
        return ContentType.anime;
      case 'movie':
        return ContentType.movie;
      case 'web_series':
        return ContentType.webSeries;
      default:
        throw ArgumentError.value(
          value,
          'content_type',
          'Unknown content type for StreamX catalog row.',
        );
    }
  }

  static ContentStatus _parseStatus(String? value) {
    switch (value) {
      case 'published':
        return ContentStatus.published;
      case 'unpublished':
        return ContentStatus.unpublished;
      default:
        throw ArgumentError.value(
          value,
          'status',
          'Unknown status for StreamX catalog row.',
        );
    }
  }

  static String typeValue(ContentType type) =>
      type == ContentType.webSeries ? 'web_series' : type.name;

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'title': title,
      'content_type': typeValue(type),
      'description': description,
      'poster_url': posterUrl,
      'banner_url': bannerUrl,
      'release_year': releaseYear,
      'rating': rating,
      'status': status.name,
      'is_vip': isVip,
    };
  }
}
