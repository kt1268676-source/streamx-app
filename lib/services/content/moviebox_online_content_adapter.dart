import 'content_source.dart';
import 'html_content_adapter.dart';

/// MovieBoxOnline catalog adapter.
///
/// UPSTREAM STATUS: `movieboxonline.net` is reachable and its watch pages
/// expose real MP4 video addresses in serialized page state. Home shelves are
/// `/film` (hollywood/bollywood/movie), `/tv-series` (series/cdrama/kdrama)
/// and `/animated-series` (anime/donghua).
final class MovieBoxOnlineContentAdapter extends HtmlContentAdapter {
  MovieBoxOnlineContentAdapter({
    required super.baseUrl,
    super.httpClient,
    super.parser,
  });

  static const String kDefaultBaseUrl = 'https://movieboxonline.net';

  @override
  String get id => 'movieboxonline';

  @override
  String get displayName => 'MovieBoxOnline';

  @override
  Map<ContentShelf, String> get shelfPaths => const <ContentShelf, String>{
    ContentShelf.trending: '/film',
    ContentShelf.hollywood: '/film',
    ContentShelf.bollywood: '/film',
    ContentShelf.series: '/tv-series',
    ContentShelf.cdrama: '/tv-series',
    ContentShelf.kdrama: '/tv-series',
    ContentShelf.anime: '/animated-series',
    ContentShelf.donghua: '/animated-series',
  };
}
