import '../../models/episode.dart';
import '../../models/external_content.dart';

/// Base failure for every external content-source operation.
///
/// Call sites only ever need to catch this one type — adapter-specific
/// errors are normalised by [ContentHttpClient] and the adapters
/// themselves, mirroring the [VideoProviderException] contract.
sealed class ContentSourceException implements Exception {
  const ContentSourceException(this.message);

  final String message;

  @override
  String toString() => '$runtimeType: $message';
}

/// Upstream is unreachable, timed out, rate-limited or returned 5xx.
final class ContentSourceUnavailableException extends ContentSourceException {
  const ContentSourceUnavailableException(super.message);
}

/// The requested title/page does not exist upstream (HTTP 404/410).
final class ContentSourceNotFoundException extends ContentSourceException {
  const ContentSourceNotFoundException(super.message);
}

/// The response arrived but could not be decoded (malformed JSON/HTML
/// shape, missing fields the adapter needs).
final class ContentSourceParseException extends ContentSourceException {
  const ContentSourceParseException(super.message);
}

/// The adapter cannot serve this operation (e.g. an unverified HTML source
/// has no known search path). Callers should hide the affordance instead of
/// retrying.
final class ContentSourceUnsupportedException extends ContentSourceException {
  const ContentSourceUnsupportedException(super.message);
}

/// The adapter crashed with an unexpected error. Wrapped by the registry so
/// every source failure stays a [ContentSourceException].
final class ContentSourceCrashedException extends ContentSourceException {
  const ContentSourceCrashedException(super.message);
}

/// Product shelves exposed by the content-source layer. Slugs are stable
/// and match the category vocabulary requested for Step 1.
enum ContentShelf {
  trending('trending', 'Trending'),
  hollywood('hollywood', 'Hollywood'),
  bollywood('bollywood', 'Bollywood'),
  tollywood('tollywood', 'Tollywood'),
  anime('anime', 'Anime'),
  donghua('donghua', 'Donghua'),
  series('series', 'Web Series'),
  kdrama('kdrama', 'K-Drama'),
  cdrama('cdrama', 'C-Drama'),
  realityTv('realitytv', 'Reality TV');

  const ContentShelf(this.slug, this.label);

  final String slug;
  final String label;
}

/// Sort order requested from a source. Adapters translate this to their
/// own query vocabulary (TMDB `sort_by` values, HTML ordering, ...).
enum ContentSort { popularity, newest, rating }

/// Provider-independent contract every external catalog implements.
///
/// Implementations must throw only [ContentSourceException] subtypes for
/// failures — never raw platform errors — so callers keep uniform error
/// handling.
///
/// [fetchDetail] receives the listing item rather than an id because HTML
/// sources address details by absolute URL while JSON sources use a plain
/// upstream id; the item carries both.
abstract base class ContentSourceAdapter {
  const ContentSourceAdapter();

  /// Stable identifier, e.g. `'4movie'`.
  String get id;

  /// Human-readable name for settings/diagnostics.
  String get displayName;

  /// Whether [search] is implemented for this source.
  bool get supportsSearch;

  /// One shelf page (1-based). Adapters that only expose a home listing
  /// throw [ContentSourceUnsupportedException] for shelves they cannot
  /// serve.
  Future<ExternalContentPage> fetchCatalog({
    ContentShelf shelf = ContentShelf.trending,
    int page = 1,
    ContentSort sort = ContentSort.popularity,
  });

  /// Free-text search. Blank queries return
  /// [ExternalContentPage.empty] without touching the network.
  Future<ExternalContentPage> search(String query, {int page = 1});

  /// Refresh/complete one listing item.
  Future<ExternalContent> fetchDetail(ExternalContent item);

  /// Episodes of a series item, all seasons, oldest→newest first.
  ///
  /// The default throws [ContentSourceUnsupportedException] so sources
  /// without an episode tree simply hide the episode list instead of
  /// breaking the UI. Adapters that can enumerate episodes override it.
  Future<List<Episode>> fetchEpisodes(ExternalContent item) async {
    throw ContentSourceUnsupportedException(
      '$displayName does not expose an episode list for this item.',
    );
  }
}
