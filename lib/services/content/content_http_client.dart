import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'content_source.dart';

/// Raw response returned by a [ContentHttpFetcher]. Status handling lives
/// in [ContentHttpClient] so tests can inject arbitrary statuses without a
/// real server.
final class ContentHttpResponse {
  const ContentHttpResponse({required this.statusCode, required this.body});

  final int statusCode;
  final String body;
}

/// Function-shape indirection so adapters and tests can replace the network
/// without touching production code (same seam style as
/// `AnimeResolverFetcher`).
typedef ContentHttpFetcher = Future<ContentHttpResponse> Function(
  Uri url,
  Map<String, String> headers,
);

/// Shared GET helper for the external content sources.
///
/// Contract:
///  - merges browser-like default headers with per-call headers;
///  - retries ONLY thrown network/timeout errors (`retries` extra attempts,
///    waiting [retryDelay] between them) — HTTP statuses never retry;
///  - maps 404/410 → [ContentSourceNotFoundException], other non-2xx →
///    [ContentSourceUnavailableException], exhausted retries → the same;
///  - [getJson] maps decode failures to [ContentSourceParseException].
final class ContentHttpClient {
  ContentHttpClient({
    this.fetcher,
    this.timeout = const Duration(seconds: 12),
    this.retries = 2,
    this.retryDelay = const Duration(milliseconds: 250),
  });

  /// Per-attempt timeout for the default fetcher.
  final Duration timeout;

  /// Extra attempts after the first one, for network/timeout errors only.
  final int retries;

  /// Delay between retry attempts (tests pass [Duration.zero]).
  final Duration retryDelay;

  /// Optional override of the real HTTP client (tests inject a fake here).
  ContentHttpFetcher? fetcher;

  static const Map<String, String> defaultHeaders = <String, String>{
    'Accept': 'application/json, text/html;q=0.9, */*;q=0.8',
    'User-Agent':
        'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
            '(KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36 StreamX/1.0',
  };

  /// GET [url] and return the body for a 2xx response.
  Future<String> getText(
    Uri url, {
    Map<String, String> headers = const <String, String>{},
  }) async {
    final ContentHttpResponse response = await _send(url, headers);
    final int status = response.statusCode;

    if (status >= 200 && status < 300) {
      return response.body;
    }
    if (status == 404 || status == 410) {
      throw ContentSourceNotFoundException('HTTP $status from $url');
    }
    throw ContentSourceUnavailableException('HTTP $status from $url');
  }

  /// GET [url] and decode the body as JSON.
  Future<Object?> getJson(
    Uri url, {
    Map<String, String> headers = const <String, String>{},
  }) async {
    final String body = await getText(url, headers: headers);
    try {
      return jsonDecode(body);
    } on FormatException catch (error) {
      throw ContentSourceParseException(
        'Invalid JSON from $url: ${error.message}',
      );
    }
  }

  Future<ContentHttpResponse> _send(
    Uri url,
    Map<String, String> headers,
  ) async {
    final Map<String, String> merged = <String, String>{
      ...defaultHeaders,
      ...headers,
    };

    Object? lastError;
    for (int attempt = 0; attempt <= retries; attempt++) {
      try {
        return await (fetcher ?? _defaultFetcher)(url, merged);
      } on Object catch (error) {
        lastError = error;
        if (attempt < retries && retryDelay > Duration.zero) {
          await Future<void>.delayed(retryDelay);
        }
      }
    }

    throw ContentSourceUnavailableException(
      'GET $url failed after ${retries + 1} attempt(s): $lastError',
    );
  }

  Future<ContentHttpResponse> _defaultFetcher(
    Uri url,
    Map<String, String> headers,
  ) async {
    final http.Response response =
        await http.get(url, headers: headers).timeout(timeout);
    return ContentHttpResponse(
      statusCode: response.statusCode,
      body: response.body,
    );
  }
}
