import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:streamx/services/content/content_http_client.dart';
import 'package:streamx/services/content/content_source.dart';

ContentHttpClient _client(
  ContentHttpFetcher fetcher, {
  int retries = 2,
}) {
  return ContentHttpClient(
    fetcher: fetcher,
    retries: retries,
    retryDelay: Duration.zero,
  );
}

void main() {
  group('ContentHttpClient', () {
    test('returns the body for a 2xx response', () async {
      final ContentHttpClient client = _client(
        (Uri url, Map<String, String> headers) async =>
            const ContentHttpResponse(statusCode: 200, body: 'hello'),
      );

      expect(
        await client.getText(Uri.parse('https://x.test/a')),
        'hello',
      );
    });

    test('404 maps to ContentSourceNotFoundException', () {
      final ContentHttpClient client = _client(
        (Uri url, Map<String, String> headers) async =>
            const ContentHttpResponse(statusCode: 404, body: 'missing'),
      );

      expect(
        client.getText(Uri.parse('https://x.test/a')),
        throwsA(isA<ContentSourceNotFoundException>()),
      );
    });

    test('5xx maps to ContentSourceUnavailableException', () {
      final ContentHttpClient client = _client(
        (Uri url, Map<String, String> headers) async =>
            const ContentHttpResponse(statusCode: 503, body: 'down'),
      );

      expect(
        client.getText(Uri.parse('https://x.test/a')),
        throwsA(isA<ContentSourceUnavailableException>()),
      );
    });

    test('does not retry HTTP status errors', () async {
      int calls = 0;
      final ContentHttpClient client = _client(
        (Uri url, Map<String, String> headers) async {
          calls++;
          return const ContentHttpResponse(statusCode: 500, body: 'boom');
        },
      );

      await expectLater(
        client.getText(Uri.parse('https://x.test/a')),
        throwsA(isA<ContentSourceUnavailableException>()),
      );
      expect(calls, 1);
    });

    test('retries thrown network errors then succeeds', () async {
      int calls = 0;
      final ContentHttpClient client = _client(
        (Uri url, Map<String, String> headers) async {
          calls++;
          if (calls < 3) {
            throw TimeoutException('slow upstream');
          }
          return const ContentHttpResponse(statusCode: 200, body: 'ok');
        },
      );

      expect(await client.getText(Uri.parse('https://x.test/a')), 'ok');
      expect(calls, 3);
    });

    test('exhausted retries throw ContentSourceUnavailableException', () async {
      int calls = 0;
      final ContentHttpClient client = _client(
        (Uri url, Map<String, String> headers) async {
          calls++;
          throw const SocketExceptionStub();
        },
      );

      await expectLater(
        client.getText(Uri.parse('https://x.test/a')),
        throwsA(isA<ContentSourceUnavailableException>()),
      );
      expect(calls, 3); // 1 attempt + 2 retries
    });

    test('getJson decodes a JSON body', () async {
      final ContentHttpClient client = _client(
        (Uri url, Map<String, String> headers) async =>
            const ContentHttpResponse(statusCode: 200, body: '{"ok":true}'),
      );

      expect(
        await client.getJson(Uri.parse('https://x.test/a')),
        <String, dynamic>{'ok': true},
      );
    });

    test('malformed JSON maps to ContentSourceParseException', () {
      final ContentHttpClient client = _client(
        (Uri url, Map<String, String> headers) async =>
            const ContentHttpResponse(statusCode: 200, body: '<html>'),
      );

      expect(
        client.getJson(Uri.parse('https://x.test/a')),
        throwsA(isA<ContentSourceParseException>()),
      );
    });

    test('default headers include Accept and User-Agent', () async {
      Map<String, String>? captured;
      final ContentHttpClient client = _client(
        (Uri url, Map<String, String> headers) async {
          captured = headers;
          return const ContentHttpResponse(statusCode: 200, body: 'ok');
        },
      );

      await client.getText(
        Uri.parse('https://x.test/a'),
        headers: const <String, String>{'X-Test': '1'},
      );

      expect(captured, isNotNull);
      expect(captured!['Accept'], contains('application/json'));
      expect(captured!['User-Agent'], contains('StreamX'));
      expect(captured!['X-Test'], '1');
    });
  });
}

/// Stand-in for `SocketException` so this test does not import `dart:io`
/// (keeps the library web-safe).
final class SocketExceptionStub implements Exception {
  const SocketExceptionStub();
}
