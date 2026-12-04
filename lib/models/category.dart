/// Category (genre) reference for StreamX content.
class Category {
  const Category({
    required this.id,
    required this.name,
    required this.slug,
    this.sortOrder = 0,
  });

  final String id;
  final String name;
  final String slug;
  final int sortOrder;

  factory Category.fromMap(Map<String, dynamic> map) {
    return Category(
      // Null-safe: orphaned content_categories links arrive with a null
      // `categories` object (deleted category) — never crash the feed.
      id: map['id'] as String? ?? '',
      name: map['name'] as String? ?? '',
      slug: map['slug'] as String? ?? '',
      sortOrder: (map['sort_order'] as int?) ?? 0,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'slug': slug,
      'sort_order': sortOrder,
    };
  }
}
