import 'package:flutter_test/flutter_test.dart';
import 'package:streamx/services/content/myasiantv_content_adapter.dart';

void main() {
  test('MyAsianTvContentAdapter parses catalog correctly', () async {
    const String html = '''
    <div class="drama-item">
      <a href="/anime/the-drama/">The Drama</a>
    </div>
    ''';
    
    final adapter = MyAsianTvContentAdapter(baseUrl: 'https://MyAsianTV.es');
    final items = await adapter.parseCatalog(html);
    
    expect(items.length, 1);
    expect(items[0].title, 'The Drama');
  });
}
