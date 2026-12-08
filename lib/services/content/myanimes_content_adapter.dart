import '../../models/external_content.dart';
import 'content_source.dart';
import 'html_content_adapter.dart';

final class MyAnimesContentAdapter extends HtmlContentAdapter {
  MyAnimesContentAdapter({
    required super.baseUrl,
    super.httpClient,
  }) : super(
          shelfPaths: {
            ContentShelf.anime: '/category/anime/',
            ContentShelf.trending: '/series/',
          },
        );

  @override
  String get id => 'myanimes';

  @override
  String get displayName => 'MyAnimes';

  @override
  bool get supportsSearch => true;

  Future<List<ExternalContent>> parseCatalog(String html) async {
    return parser.parseCards(html, sourceId: id, baseUri: Uri.parse(baseUrl));
  }
}
