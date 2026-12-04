import '../../../models/content_item.dart';

/// Static (non-key) fields of an anime/movie title as written by the
/// admin editor. Out of the model on purpose: updates must never depend
/// on a full existing row (no accidental clobbering of server-only
/// columns), and `id`/timestamps stay server-side business.
class ContentDraft {
  const ContentDraft({
    required this.title,
    required this.type,
    this.description,
    this.posterUrl,
    this.bannerUrl,
    this.releaseYear,
    this.status = ContentStatus.unpublished,
    this.isVip = false,
  });

  final String title;
  final ContentType type;
  final String? description;
  final String? posterUrl;
  final String? bannerUrl;
  final int? releaseYear;
  final ContentStatus status;
  final bool isVip;

  factory ContentDraft.fromItem(ContentItem item) {
    return ContentDraft(
      title: item.title,
      type: item.type,
      description: item.description,
      posterUrl: item.posterUrl,
      bannerUrl: item.bannerUrl,
      releaseYear: item.releaseYear,
      status: item.status,
      isVip: item.isVip,
    );
  }

  /// Column map for `insert` / `update` on public.content (schema 002).
  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'title': title,
      'content_type': ContentItem.typeValue(type),
      'description': description,
      'poster_url': posterUrl,
      'banner_url': bannerUrl,
      'release_year': releaseYear,
      'status': status.name,
      'is_vip': isVip,
    };
  }
}
