import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:streamx/models/content_item.dart';
import 'package:streamx/shared_widgets/media_card.dart';

void main() {
  Widget wrap(Widget child) => ProviderScope(
        child: MaterialApp(home: Scaffold(body: child)),
      );

  testWidgets('external cards do not show a source badge', (WidgetTester tester) async {
    await tester.pumpWidget(
      wrap(
        const MediaCard(
          content: ContentItem(
            id: '4movie:movie:1368337',
            title: 'The Odyssey',
            type: ContentType.movie,
          ),
        ),
      ),
    );

    expect(find.text('4MOVIE'), findsNothing);
  });

  testWidgets('DB cards do not show a source badge', (WidgetTester tester) async {
    await tester.pumpWidget(
      wrap(
        const MediaCard(
          content: ContentItem(
            id: '5f0c1a52-0000-4000-8000-000000000000',
            title: 'DB Title',
            type: ContentType.movie,
          ),
        ),
      ),
    );

    expect(find.text('4MOVIE'), findsNothing);
  });
}
