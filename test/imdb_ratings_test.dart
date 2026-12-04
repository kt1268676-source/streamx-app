import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:streamx/core/providers/backend_providers.dart';
import 'package:streamx/core/providers/imdb_rating_providers.dart';
import 'package:streamx/models/content_item.dart';
import 'package:streamx/services/rating/imdb_rating_service.dart';
import 'package:streamx/shared_widgets/imdb_rating_pill.dart';
import 'package:streamx/shared_widgets/media_card.dart';

class _FakeCache implements ImdbRatingCache {
  ImdbRating? stored;
  int reads = 0;
  int writes = 0;

  @override
  Future<ImdbRating?> read({String? imdbId, String? title, int? year}) async {
    reads++;
    return stored;
  }

  @override
  Future<void> write(ImdbRating rating, {String? title, int? year}) async {
    writes++;
  }
}

const ImdbRating _verified = ImdbRating(
  score: 8.3,
  votes: 100859,
  imdbId: 'tt5607616',
);

String _payload(ImdbRating rating) => jsonEncode(<String, dynamic>{
      'imdb_id': rating.imdbId,
      'score': rating.score,
      'votes': rating.votes,
      'title': 'Re:Zero',
      'year': 2016,
      'source': 'jina_imdb_html',
    });

void main() {
  group('ImdbRating', () {
    test('parses the verified live payloads', () {
      const ImdbRating a = ImdbRating(
        score: 8.3,
        votes: 100859,
        imdbId: 'tt5607616',
      );
      const ImdbRating b = ImdbRating(
        score: 8.2,
        votes: 725181,
        imdbId: 'tt0469494',
      );
      expect(ImdbRating.fromJson(jsonDecode(_payload(a)) as Map<String, dynamic>), a);
      expect(ImdbRating.fromJson(jsonDecode(_payload(b)) as Map<String, dynamic>), b);
    });

    test('rejects malformed payloads with a typed exception', () {
      expect(
        () => ImdbRating.fromJson(<String, dynamic>{'imdb_id': 'tt1'}),
        throwsA(isA<ImdbRatingParseException>()),
      );
      expect(
        () => ImdbRating.fromJson(<String, dynamic>{
          'imdb_id': 'tt1',
          'score': 11,
          'votes': 5,
        }),
        throwsA(isA<ImdbRatingParseException>()),
      );
    });
  });

  group('ImdbRatingService', () {
    test('reads the persistent cache before touching the network', () async {
      final _FakeCache cache = _FakeCache()..stored = _verified;
      int calls = 0;
      final ImdbRatingService service = ImdbRatingService(
        functionUrl: 'https://example.supabase.co/functions/v1/imdb-ratings',
        cache: cache,
        fetcher: (_, _) async {
          calls++;
          return const ImdbRatingHttpResponse(statusCode: 200, body: '{}');
        },
      );

      expect(await service.fetch(imdbId: 'tt5607616'), _verified);
      expect(calls, 0);
      expect(cache.reads, 1);
    });

    test('fetches once, then serves memory without repeating the request',
        () async {
      final _FakeCache cache = _FakeCache();
      final List<Uri> urls = <Uri>[];
      final ImdbRatingService service = ImdbRatingService(
        functionUrl: 'https://example.supabase.co/functions/v1/imdb-ratings',
        cache: cache,
        fetcher: (Uri url, _) async {
          urls.add(url);
          return ImdbRatingHttpResponse(
            statusCode: 200,
            body: _payload(_verified),
          );
        },
      );

      final List<Future<ImdbRating?>> concurrent = <Future<ImdbRating?>>[
        service.fetch(imdbId: 'tt5607616'),
        service.fetch(imdbId: 'tt5607616'),
      ];
      expect(await Future.wait(concurrent), <ImdbRating?>[_verified, _verified]);
      expect(await service.fetch(imdbId: 'tt5607616'), _verified);
      expect(urls, hasLength(1));
      expect(urls.single.queryParameters['imdb_id'], 'tt5607616');
      expect(cache.writes, 1);
    });

    test('caps concurrent upstream requests on dense shelves', () async {
      int active = 0;
      int peak = 0;
      final Completer<void> gate = Completer<void>();
      final ImdbRatingService service = ImdbRatingService(
        functionUrl: 'https://example.supabase.co/functions/v1/imdb-ratings',
        fetcher: (_, _) async {
          active++;
          if (active > peak) peak = active;
          await gate.future;
          active--;
          return ImdbRatingHttpResponse(
            statusCode: 200,
            body: _payload(_verified),
          );
        },
      );

      final List<Future<ImdbRating?>> requests = List<Future<ImdbRating?>>.generate(
        6,
        (int i) => service.fetch(imdbId: 'tt$i'),
      );
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(peak, ImdbRatingService.maxConcurrentRequests);
      gate.complete();
      await Future.wait(requests);
    });

    test('resolves by title + year when no imdb id is supplied', () async {
      Uri? sent;
      final ImdbRatingService service = ImdbRatingService(
        functionUrl: 'https://example.supabase.co/functions/v1/imdb-ratings',
        fetcher: (Uri url, _) async {
          sent = url;
          return ImdbRatingHttpResponse(
            statusCode: 200,
            body: _payload(_verified),
          );
        },
      );

      await service.fetch(title: 'Re Zero', year: 2016);
      expect(sent?.queryParameters['title'], 'Re Zero');
      expect(sent?.queryParameters['year'], '2016');
      expect(sent?.queryParameters['imdb_id'], isNull);
    });

    test('maps failures to typed exceptions', () async {
      ImdbRatingService withStatus(int status) => ImdbRatingService(
            functionUrl: 'https://example.supabase.co/functions/v1/imdb-ratings',
            fetcher: (_, _) async => ImdbRatingHttpResponse(
              statusCode: status,
              body: '{}',
            ),
          );

      await expectLater(
        withStatus(404).fetch(imdbId: 'tt0'),
        throwsA(isA<ImdbRatingNotFoundException>()),
      );
      await expectLater(
        withStatus(500).fetch(imdbId: 'tt0'),
        throwsA(isA<ImdbRatingUnavailableException>()),
      );

      final ImdbRatingService malformed = ImdbRatingService(
        functionUrl: 'https://example.supabase.co/functions/v1/imdb-ratings',
        fetcher: (_, _) async => const ImdbRatingHttpResponse(
          statusCode: 200,
          body: 'not json',
        ),
      );
      await expectLater(
        malformed.fetch(imdbId: 'tt0'),
        throwsA(isA<ImdbRatingParseException>()),
      );
    });
  });

  group('imdbRatingProvider', () {
    test('stays offline when the backend is not linked', () async {
      final ProviderContainer container = ProviderContainer();
      addTearDown(container.dispose);
      expect(
        await container.read(
          imdbRatingProvider(
            const ImdbRatingKey(contentId: '1', title: 'Re Zero'),
          ).future,
        ),
        isNull,
      );
    });

    test('returns a resolved rating when the backend is ready', () async {
      final ImdbRatingService service = ImdbRatingService(
        functionUrl: 'https://example.supabase.co/functions/v1/imdb-ratings',
        fetcher: (_, _) async => ImdbRatingHttpResponse(
          statusCode: 200,
          body: _payload(_verified),
        ),
      );
      final ProviderContainer container = ProviderContainer(overrides: [
        backendReadyProvider.overrideWithValue(true),
        imdbRatingServiceProvider.overrideWithValue(service),
      ]);
      addTearDown(container.dispose);

      expect(
        await container.read(
          imdbRatingProvider(
            const ImdbRatingKey(
              contentId: '1',
              title: 'Re Zero',
              year: 2016,
              imdbId: 'tt5607616',
            ),
          ).future,
        ),
        _verified,
      );
    });
  });

  group('ImdbRatingPill', () {
    Widget wrap(Widget child, {bool withRating = false}) => ProviderScope(
          overrides: [
            if (withRating)
              imdbRatingProvider.overrideWith(
                (ref, key) async => _verified,
              ),
          ],
          child: MaterialApp(home: Scaffold(body: child)),
        );

    testWidgets('compact vote formatting', (WidgetTester tester) async {
      expect(ImdbRatingPill.compactVotes(100859), '100.9K');
      expect(ImdbRatingPill.compactVotes(725181), '725.2K');
      expect(ImdbRatingPill.compactVotes(842), '842');
      expect(ImdbRatingPill.compactVotes(1500000), '1.5M');
    });

    testWidgets('renders score + compact votes when IMDb data resolves',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        wrap(
          const ImdbRatingPill(contentId: '1', title: 'Re Zero'),
          withRating: true,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('8.3'), findsOneWidget);
      expect(find.text('(100.9K)'), findsOneWidget);
    });

    testWidgets('renders nothing when no rating is available',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        wrap(const ImdbRatingPill(contentId: '1', title: 'Unknown')),
      );
      await tester.pumpAndSettle();

      expect(find.byType(ImdbRatingPill), findsOneWidget);
      expect(find.text('8.3'), findsNothing);
    });

    testWidgets('supplements the existing MediaCard rating badge',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        wrap(
          const MediaCard(
            content: ContentItem(
              id: '1',
              title: 'Re Zero',
              type: ContentType.anime,
            ),
          ),
          withRating: true,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('New'), findsOneWidget);
      expect(find.text('(100.9K)'), findsOneWidget);
    });
  });
}
