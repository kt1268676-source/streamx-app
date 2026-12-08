import '../../models/external_content.dart';
import 'content_source.dart';
import 'html_content_adapter.dart';

final class MyAsianTvContentAdapter extends HtmlContentAdapter {
  MyAsianTvContentAdapter({
    required super.baseUrl,
    super.httpClient,
  }) : super(
          shelfPaths: {
            ContentShelf.kdrama: '/drama-list/',
          },
        );

  @override
  String get id => 'myasiantv';

  @override
  String get displayName => 'MyAsianTV';

  @override
  bool get supportsSearch => false;

  Future<List<ExternalContent>> parseCatalog(String html) async {
    return parser.parseCards(html, sourceId: id, baseUri: Uri.parse(baseUrl));
  }
}
