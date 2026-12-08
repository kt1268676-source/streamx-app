import '../../models/external_content.dart';
import 'content_source.dart';
import 'html_content_adapter.dart';

final class SevenMoviesContentAdapter extends HtmlContentAdapter {
  SevenMoviesContentAdapter({
    required super.baseUrl,
    super.httpClient,
  }) : super(
          shelfPaths: {
            ContentShelf.trending: '/movies/',
          },
        );

  @override
  String get id => '7movies';

  @override
  String get displayName => '7Movies';

  @override
  bool get supportsSearch => false;

  Future<List<ExternalContent>> parseCatalog(String html) async {
    return parser.parseCards(html, sourceId: id, baseUri: Uri.parse(baseUrl));
  }
}
