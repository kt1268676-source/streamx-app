import 'category.dart';
import 'content_item.dart';

/// Source-tagged catalog item fetched from an EXTERNAL content source
/// (4movie, MovieBoxOnline, 7movies).
///
/// This is deliberately separate from [ContentItem]:
///  - [ContentItem] is the provider-neutral Supabase row and never carries
///    stream URLs or upstream ids;
///  - [ExternalContent] is a live upstream result, tagged with the adapter
///    that produced it so playback can route back to the same source.
///
/// Use [toContentItem] only when a UI/import step needs the app's card
/// model; the conversion invents a stable `'<sourceId>:<externalId>'` id
/// instead of pretending the row exists in the database.
final class ExternalContent {
  const ExternalContent({
    required this.sourceId,
    required this.externalId,
    required this.title,
    required this.type,
    this.posterUrl,
    this.backdropUrl,
    this.overview,
    this.releaseYear,
    this.rating,
    this.genres = const <String>[],
    this.language,
  });

  /// Adapter id that produced this item, e.g. `'4movie'`.
  final String sourceId;

  /// Opaque upstream id. For 4movie this is the TMDB id; for HTML sources
  /// it is the absolute detail URL (see the HTML adapters).
  final String externalId;

  final String title;
  final ContentType type;

  /// Always normalized to a high-resolution URL by the adapter.
  final String? posterUrl;
  final String? backdropUrl;
  final String? overview;
  final int? releaseYear;

  /// 0.0–10.0 when the upstream reports one; null otherwise.
  final double? rating;

  /// Human-readable genre names (e.g. `Science Fiction`).
  final List<String> genres;

  /// ISO-639-1 upstream language when known (e.g. `hi`, `ja`).
  final String? language;

  /// Provider-neutral reference understood by the matching [VideoProvider]:
  /// `movie:<id>` or `tv:<id>` (anime and web series are both `tv`).
  String get providerReference {
    final String prefix =
        type == ContentType.movie ? 'movie' : 'tv';
    return '$prefix:$externalId';
  }

  /// Convert to the app's catalog card model. Genres become synthetic
  /// [Category] rows whose id and slug are derived from the name — they
  /// are presentation-only and are never written to Supabase.
  ///
  /// The card id is `'<sourceId>:<providerReference>'` (e.g.
  /// `4movie:movie:1368337`), which is self-describing: screens can recover
  /// the source and media kind from the id alone via [ExternalContentRef].
  ContentItem toContentItem() {
    return ContentItem(
      id: '$sourceId:$providerReference',
      title: title,
      type: type,
      description: overview,
      posterUrl: posterUrl,
      bannerUrl: backdropUrl,
      releaseYear: releaseYear,
      rating: rating,
      categories: genres
          .map((String genre) {
            final String slug = slugifyGenre(genre);
            return Category(id: slug, name: genre, slug: slug);
          })
          .toList(growable: false),
    );
  }

  /// Lowercase, dash-separated genre slug (`Science Fiction` →
  /// `science-fiction`). Kept public so adapters and tests agree on the
  /// exact format.
  static String slugifyGenre(String value) {
    final String lowered = value.toLowerCase();
    final String dashed =
        lowered.replaceAll(RegExp('[^a-z0-9]+'), '-');
    return dashed.replaceAll(RegExp('^-+|-+\$'), '');
  }
}

/// Parsed external card id: `'<sourceId>:<providerReference>'`.
///
/// The provider reference (`movie:<id>` / `tv:<id>`) is reused verbatim by
/// the video-provider layer, so an external card id carries everything
/// playback needs:
///   `4movie:movie:1368337`  → source `4movie`, reference `movie:1368337`
///   `4movie:tv:37854`       → source `4movie`, reference `tv:37854`
///
/// The split happens at the FIRST colon, so HTML sources whose external id
/// is a full URL keep it intact:
///   `movieboxonline:movie:https://host/movie/1`
final class ExternalContentRef {
  const ExternalContentRef({
    required this.sourceId,
    required this.providerReference,
  });

  /// Adapter id that owns the item, e.g. `'4movie'`.
  final String sourceId;

  /// Provider-neutral reference understood by the matching video provider.
  final String providerReference;

  bool get isMovie => providerReference.startsWith('movie:');

  /// Upstream id (numeric for 4movie, absolute URL for HTML sources).
  String get externalId =>
      providerReference.substring(providerReference.indexOf(':') + 1);

  /// Bare upstream catalog id for this reference.
  ///
  /// Numeric series refs may carry trailing season/episode tokens
  /// (`tv:37854:s2:e7` → `37854`); HTML-hosted sources keep their absolute
  /// URL as the id.
  String get catalogId {
    final String ref = providerReference;
    final int firstColon = ref.indexOf(':');
    if (firstColon < 0) return ref;
    final String kind = ref.substring(0, firstColon);
    final String rest = ref.substring(firstColon + 1);
    final String id = rest.split(':').first;
    final bool numeric = RegExp(r'^\d+$').hasMatch(id);
    if ((kind == 'movie' || kind == 'tv') && numeric) return id;
    return rest;
  }

  /// Best-effort content type for detail fetches. `tv:` covers anime and
  /// web series; adapters that need the distinction resolve it themselves.
  ContentType get contentType =>
      isMovie ? ContentType.movie : ContentType.webSeries;

  /// Returns `null` for DB UUIDs and anything that is not an external id.
  static ExternalContentRef? tryParse(String id) {
    final int split = id.indexOf(':');
    if (split <= 0 || split == id.length - 1) return null;

    final String sourceId = id.substring(0, split);
    final String reference = id.substring(split + 1);
    if (!reference.startsWith('movie:') && !reference.startsWith('tv:')) {
      return null;
    }
    if (reference.length <= reference.indexOf(':') + 1) return null;

    return ExternalContentRef(
      sourceId: sourceId,
      providerReference: reference,
    );
  }
}

/// One page of external catalog results.
final class ExternalContentPage {
  const ExternalContentPage({
    required this.items,
    required this.page,
    required this.totalPages,
  });

  final List<ExternalContent> items;
  final int page;
  final int totalPages;

  /// True while the upstream reports further pages.
  bool get hasMore => page < totalPages;

  /// Neutral result for blank queries and unsupported empty responses.
  static const ExternalContentPage empty = ExternalContentPage(
    items: <ExternalContent>[],
    page: 1,
    totalPages: 1,
  );
}
