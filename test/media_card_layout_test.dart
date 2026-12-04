import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:streamx/models/content_item.dart';
import 'package:streamx/shared_widgets/media_card.dart';

/// Regression: `Expanded` nested inside `ClipRRect` throws
/// `type 'ParentData' is not a subtype of type 'FlexParentData'` and the
/// Explore grid paints blank grey tiles.
void main() {
  testWidgets('MediaCard(flexible: true) lays out inside a bounded grid cell',
      (WidgetTester tester) async {
    const ContentItem item = ContentItem(
      id: '1',
      title: 'Grid Poster',
      type: ContentType.anime,
    );

    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 160,
              height: 230,
              child: MediaCard(content: item, flexible: true),
            ),
          ),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
    expect(find.text('Grid Poster'), findsOneWidget);
  });
}
