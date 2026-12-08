import '../../models/external_content.dart';
import 'content_source.dart';
import 'html_content_adapter.dart';

final class AtlanticContentAdapter extends HtmlContentAdapter {
  AtlanticContentAdapter({
    required super.baseUrl,
    super.httpClient,
  }) : super(
          shelfPaths: {
            ContentShelf.trending: '/movies/',
          },
        );

  @override
  String get id => 'atlantic';

  @override
  String get displayName => 'Atlantic';

  @override
  bool get supportsSearch => false;

  Future<List<ExternalContent>> parseCatalog(String html) async {
    return parser.parseCards(html, sourceId: id, baseUri: Uri.parse(baseUrl));
  }
}
