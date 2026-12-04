import 'package:flutter_test/flutter_test.dart';

import 'package:streamx/models/content_item.dart';
import 'package:streamx/models/external_content.dart';
import 'package:streamx/models/resolved_video_source.dart';
import 'package:streamx/services/content/html_listing_parser.dart';

const String _listingHtml = '''
<html><body>
  <a href="/movie/123"><img src="https://image.tmdb.org/t/p/w300/a.jpg" alt="Alpha"></a>
  <a href="/anime/77"><img data-src="/img/p.jpg" alt="Anime X"></a>
  <a href="/about">About</a>
</body></html>
''';

const String _streamHtml = '''
<html><body>
  <iframe src="/embed/1"></iframe>
  <script>var player = {"file":"https://cdn.test/x.m3u8"};</script>
</body></html>
''';

void main() {
  group('HtmlListingParser cards', () {
    test('extracts content cards, upgrades posters and infers types', () {
      const HtmlListingParser parser = HtmlListingParser();

      final List<ExternalContent> cards = parser.parseCards(
        _listingHtml,
        sourceId: 'movieboxonline',
        baseUri: Uri.parse('https://movieboxonline.test/'),
      );

      expect(cards, hasLength(2));

      expect(cards.first.sourceId, 'movieboxonline');
      expect(
        cards.first.externalId,
        'https://movieboxonline.test/movie/123',
      );
      expect(cards.first.title, 'Alpha');
      expect(
        cards.first.posterUrl,
        'https://image.tmdb.org/t/p/w780/a.jpg',
      );
      expect(cards.first.type, ContentType.movie);

      expect(cards.last.title, 'Anime X');
      expect(
        cards.last.posterUrl,
        'https://movieboxonline.test/img/p.jpg',
      );
      expect(cards.last.type, ContentType.anime);
    });

    test('returns an empty list for a page without content cards', () {
      const HtmlListingParser parser = HtmlListingParser();

      expect(
        parser.parseCards(
          '<html><body><a href="/about">About</a></body></html>',
          sourceId: 'x',
          baseUri: Uri.parse('https://x.test/'),
        ),
        isEmpty,
      );
    });
  });

  group('HtmlListingParser streams', () {
    test('returns HLS candidates before embeds and resolves relative URLs',
        () {
      const HtmlListingParser parser = HtmlListingParser();

      final List<HtmlStreamCandidate> streams = parser.extractStreams(
        _streamHtml,
        baseUri: Uri.parse('https://movieboxonline.test/'),
      );

      expect(streams, hasLength(2));
      expect(streams.first.streamType, StreamType.hls);
      expect(streams.first.url, 'https://cdn.test/x.m3u8');
      expect(streams.last.streamType, StreamType.embed);
      expect(
        streams.last.url,
        'https://movieboxonline.test/embed/1',
      );
    });

    test('returns an empty list when no stream is present', () {
      const HtmlListingParser parser = HtmlListingParser();

      expect(
        parser.extractStreams(
          '<html><body>nothing here</body></html>',
          baseUri: Uri.parse('https://x.test/'),
        ),
        isEmpty,
      );
    });
  });
}
