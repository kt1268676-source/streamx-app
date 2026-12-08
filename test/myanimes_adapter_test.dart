import 'package:flutter_test/flutter_test.dart';
import 'package:streamx/services/content/myanimes_content_adapter.dart';

void main() {
  test('MyAnimesContentAdapter parses catalog correctly', () async {
    const String html = '''
    <div class="card">
      <a href="/series/psyren/">PSYREN</a>
      <span class="language">Hindi · English · Japanese</span>
    </div>
    ''';
    
    final adapter = MyAnimesContentAdapter(baseUrl: 'https://myanimes.in');
    final items = await adapter.parseCatalog(html);
    
    expect(items.length, 1);
    expect(items[0].title, 'PSYREN');
  });
}
