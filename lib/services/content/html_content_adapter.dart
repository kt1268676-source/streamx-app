import '../../models/external_content.dart';
import 'content_http_client.dart';
import 'content_source.dart';
import 'html_listing_parser.dart';

/// Shared best-effort implementation for HTML catalog sources.
///
/// The concrete adapters (MovieBoxOnline, 7movies) only supply their id,
/// display name, env-configured base URL and [shelfPaths]. Everything here
/// fails typed: unsupported shelves/searches throw
/// [ContentSourceUnsupportedException], empty stream pages throw
/// [ContentSourceUnavailableException], and network problems surface as
/// the typed exceptions from [ContentHttpClient].
abstract base class HtmlContentAdapter extends ContentSourceAdapter {
  HtmlContentAdapter({
    required this.baseUrl,
    this.shelfPaths = const <ContentShelf, String>{},
    ContentHttpClient? httpClient,
    this.parser = const HtmlListingParser(),
  }) : _http = httpClient ?? ContentHttpClient();

  /// Env-configurable site origin, e.g. `https://movieboxonline.net`.
  final String baseUrl;

  /// Shelf → listing path mapping. A shelf absent from this map is
  /// unsupported (e.g. MovieBoxOnline exposes `movie` for hollywood but no
  /// `realityTv` rail).
  final Map<ContentShelf, String> shelfPaths;

  final ContentHttpClient _http;
  final HtmlListingParser parser;

  @override
  bool get supportsSearch => false;

  @override
  Future<ExternalContentPage> fetchCatalog({
    ContentShelf shelf = ContentShelf.trending,
    int page = 1,
    ContentSort sort = ContentSort.popularity,
  }) async {
    final String? path = shelfPaths[shelf];
    if (path == null) {
      throw ContentSourceUnsupportedException(
        '$displayName does not expose the "${shelf.slug}" shelf.',
      );
    }

    final Uri root = Uri.parse(baseUrl);
    final Uri listing = root.replace(path: path);
    final Uri uri = page <= 1
        ? listing
        : listing.replace(queryParameters: <String, String>{'page': '$page'});

    final String html = await _http.getText(uri);
    final List<ExternalContent> items = parser.parseCards(
      html,
      sourceId: id,
      baseUri: root,
    );

    // HTML listings do not report a total; treat "page has items" as
    // "there may be another page" so the UI can keep paginating until an
    // empty page arrives.
    return ExternalContentPage(
      items: items,
      page: page,
      totalPages: items.isEmpty ? page : page + 1,
    );
  }

  @override
  Future<ExternalContentPage> search(String query, {int page = 1}) async {
    throw ContentSourceUnsupportedException(
      '$displayName search path is unverified upstream; '
      'hide the search affordance for this source',
    );
  }

  @override
  Future<ExternalContent> fetchDetail(ExternalContent item) async {
    final Uri uri = Uri.parse(item.externalId);
    final String html = await _http.getText(uri);
    final List<ExternalContent> cards = parser.parseCards(
      html,
      sourceId: id,
      baseUri: uri,
    );

    for (final ExternalContent card in cards) {
      if (card.externalId == item.externalId) return card;
    }
    throw ContentSourceNotFoundException(
      '$displayName detail not found: ${item.externalId}',
    );
  }

  /// Dynamic embed/HLS extraction for one detail item.
  Future<List<HtmlStreamCandidate>> extractStreams(
    ExternalContent item,
  ) async {
    final Uri uri = Uri.parse(item.externalId);
    final String html = await _http.getText(uri);
    final List<HtmlStreamCandidate> streams = parser.extractStreams(
      html,
      baseUri: uri,
    );

    if (streams.isEmpty) {
      throw ContentSourceUnavailableException(
        'No playable stream found on ${item.externalId}',
      );
    }
    return streams;
  }
}
