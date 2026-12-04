import 'content_source.dart';
import 'html_content_adapter.dart';

/// 7movies catalog adapter.
///
/// UPSTREAM STATUS: `7movies.ac` is reachable and lists titles under
/// `/movies` (film) and `/tv` (series). Detail/watch pages render their
/// player client-side; playback is resolved from the watch page by
/// [HtmlVideoProvider].
final class SevenMoviesContentAdapter extends HtmlContentAdapter {
  SevenMoviesContentAdapter({
    required super.baseUrl,
    super.httpClient,
    super.parser,
  });

  static const String kDefaultBaseUrl = 'https://7movies.ac';

  @override
  String get id => '7movies';

  @override
  String get displayName => '7Movies';

  @override
  Map<ContentShelf, String> get shelfPaths => const <ContentShelf, String>{
    ContentShelf.trending: '/discover',
    ContentShelf.hollywood: '/movies',
    ContentShelf.bollywood: '/movies',
    ContentShelf.series: '/tv',
    ContentShelf.cdrama: '/tv',
    ContentShelf.kdrama: '/tv',
    ContentShelf.anime: '/discover',
    ContentShelf.donghua: '/discover',
  };
}
