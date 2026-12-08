import 'package:flutter_test/flutter_test.dart';
import 'package:streamx/services/content/seven_movies_content_adapter.dart';

void main() {
  test('SevenMoviesContentAdapter parses catalog correctly', () async {
    const String html = '''
    <div class="movie-item">
      <a href="/movies/the-movie/">The Movie</a>
    </div>
    ''';
    
    final adapter = SevenMoviesContentAdapter(baseUrl: 'https://7movies.mn');
    final items = await adapter.parseCatalog(html);
    
    expect(items.length, 1);
    expect(items[0].title, 'The Movie');
  });
}
