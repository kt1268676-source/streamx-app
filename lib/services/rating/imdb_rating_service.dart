import 'dart:async';
import 'dart:collection';
import 'dart:convert';

import 'package:http/http.dart' as http;

/// Public IMDb aggregate rating for one title.
///
/// Never populate this from TMDB's `vote_average` / `vote_count` — those are
/// TMDB numbers and must not be presented as IMDb ratings.
class ImdbRating {
  const ImdbRating({
    required this.score,
    required this.votes,
    required this.imdbId,
  });

  final double score;
  final int votes;
  final String imdbId;

  factory ImdbRating.fromJson(Map<String, dynamic> json) {
    final Object? rawId = json['imdb_id'];
    final Object? rawScore = json['score'];
    final Object? rawVotes = json['votes'];

    if (rawId is! String || rawId.isEmpty) {
      throw const ImdbRatingParseException('missing imdb_id');
    }
    final double? score = (rawScore is num) ? rawScore.toDouble() : null;
    final int? votes = (rawVotes is num) ? rawVotes.toInt() : null;
    if (score == null || score < 0 || score > 10) {
      throw const ImdbRatingParseException('invalid rating score');
    }
    if (votes == null || votes < 0) {
      throw const ImdbRatingParseException('invalid vote count');
    }
    return ImdbRating(score: score, votes: votes, imdbId: rawId);
  }

  @override
  bool operator ==(Object other) =>
      other is ImdbRating &&
      other.imdbId == imdbId &&
      other.score == score &&
      other.votes == votes;

  @override
  int get hashCode => Object.hash(imdbId, score, votes);

  @override
  String toString() =>
      'ImdbRating($imdbId: $score/10 from $votes votes)';
}

/// Base type for every failure raised by the ratings path.
class ImdbRatingException implements Exception {
  const ImdbRatingException(this.message);

  final String message;

  @override
  String toString() => 'ImdbRatingException: $message';
}

/// No IMDb title matched the supplied id / title + year.
class ImdbRatingNotFoundException extends ImdbRatingException {
  const ImdbRatingNotFoundException(super.message);

  @override
  String toString() => 'ImdbRatingNotFoundException: $message';
}

/// Network, timeout or non-2xx upstream failure.
class ImdbRatingUnavailableException extends ImdbRatingException {
  const ImdbRatingUnavailableException(super.message);

  @override
  String toString() => 'ImdbRatingUnavailableException: $message';
}

/// Malformed or semantically invalid payload.
class ImdbRatingParseException extends ImdbRatingException {
  const ImdbRatingParseException(super.message);

  @override
  String toString() => 'ImdbRatingParseException: $message';
}

/// Optional persistent cache (implemented by the Supabase repository).
abstract class ImdbRatingCache {
  Future<ImdbRating?> read({String? imdbId, String? title, int? year});

  Future<void> write(
    ImdbRating rating, {
    String? title,
    int? year,
  });
}

/// Minimal response shape so tests can inject arbitrary statuses/bodies.
class ImdbRatingHttpResponse {
  const ImdbRatingHttpResponse({required this.statusCode, required this.body});

  final int statusCode;
  final String body;
}

/// Function-shape seam for the network in tests.
typedef ImdbRatingFetcher = Future<ImdbRatingHttpResponse> Function(
  Uri url,
  Map<String, String> headers,
);

class _MemoryEntry {
  const _MemoryEntry(this.rating, this.storedAt);

  final ImdbRating rating;
  final DateTime storedAt;
}

/// Client for the public `imdb-ratings` Supabase Edge Function.
///
/// Guarantees:
/// - in-memory TTL cache + optional persistent cache, checked in that order;
/// - per-key in-flight de-duplication (shelves render many cards at once);
/// - 12s timeout, typed exceptions, never throws anything untyped;
/// - persistence is best-effort — a failed cache write never breaks a fetch.
class ImdbRatingService {
  ImdbRatingService({
    required this.functionUrl,
    this.fetcher,
    http.Client? client,
    this.timeout = const Duration(seconds: 12),
    this.ttl = const Duration(hours: 24),
    this.cache,
    this.cacheOnly = false,
  }) : _client = client ?? http.Client();

  /// Full URL of the edge function, e.g.
  /// `https://<project>.supabase.co/functions/v1/imdb-ratings`.
  final String functionUrl;
  final Duration timeout;
  final Duration ttl;
  final ImdbRatingCache? cache;
  final ImdbRatingFetcher? fetcher;

  /// Cache-only mode: shelves render instantly from the seeded DB cache.
  /// Live edge lookups timed out at 12s per card and stalled every rail.
  final bool cacheOnly;

  /// Shelves can mount dozens of pills at once; keep the upstream Jina
  /// fetches gentle instead of firing one request per visible card.
  static const int maxConcurrentRequests = 4;

  final http.Client _client;
  final Map<String, _MemoryEntry> _memory = <String, _MemoryEntry>{};
  final Map<String, Future<ImdbRating?>> _inflight =
      <String, Future<ImdbRating?>>{};
  final Queue<Completer<void>> _waiting = Queue<Completer<void>>();
  int _activeRequests = 0;

  /// False when no backend URL is configured (e.g. widget tests with an
  /// empty `.env`) — callers can short-circuit without touching the network.
  bool get isConfigured => Uri.tryParse(functionUrl)?.hasScheme ?? false;

  static String normalizeTitle(String title) => title
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
      .trim();

  String cacheKey({String? imdbId, String? title, int? year}) {
    if (imdbId != null && imdbId.isNotEmpty) return imdbId;
    final String name = normalizeTitle(title ?? '');
    if (name.isEmpty) return '';
    return year == null ? name : '$name|$year';
  }

  Future<ImdbRating?> fetch({
    String? imdbId,
    String? title,
    int? year,
  }) async {
    final String key = cacheKey(imdbId: imdbId, title: title, year: year);
    if (key.isEmpty || !isConfigured) return null;

    final _MemoryEntry? hit = _memory[key];
    if (hit != null && DateTime.now().difference(hit.storedAt) < ttl) {
      return hit.rating;
    }

    final Future<ImdbRating?>? pending = _inflight[key];
    if (pending != null) return pending;

    final Future<ImdbRating?> request = _fetchAndCache(
      key: key,
      imdbId: imdbId,
      title: title,
      year: year,
    );
    _inflight[key] = request;
    try {
      return await request;
    } finally {
      _inflight.remove(key);
    }
  }

  Future<ImdbRating?> _fetchAndCache({
    required String key,
    required String? imdbId,
    required String? title,
    required int? year,
  }) async {
    if (cache != null) {
      try {
        final ImdbRating? stored = await cache!.read(
          imdbId: imdbId,
          title: title,
          year: year,
        );
        if (stored != null) {
          _memory[key] = _MemoryEntry(stored, DateTime.now());
          return stored;
        }
      } on Object catch (_) {
        // A broken DB cache must never block a live lookup.
      }
    }

    if (cacheOnly) return null;

    final Map<String, String> query = <String, String>{};
    if (imdbId != null && imdbId.isNotEmpty) {
      query['imdb_id'] = imdbId;
    } else {
      query['title'] = title!.trim();
      if (year != null) query['year'] = '$year';
    }

    final Uri url = Uri.parse(functionUrl).replace(queryParameters: query);
    const Map<String, String> headers = <String, String>{
      'Accept': 'application/json',
      'User-Agent': 'StreamX/1.0 (imdb-ratings client)',
    };

    final ImdbRatingHttpResponse response;
    try {
      response = await _limited(() => (fetcher ?? _send)(url, headers));
    } on Object catch (error) {
      throw ImdbRatingUnavailableException('request failed: $error');
    }

    if (response.statusCode == 404) {
      throw ImdbRatingNotFoundException('no rating for $key');
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ImdbRatingUnavailableException(
        'HTTP ${response.statusCode} from $url',
      );
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(response.body);
    } on FormatException catch (error) {
      throw ImdbRatingParseException('invalid JSON: ${error.message}');
    }
    if (decoded is! Map<String, dynamic>) {
      throw const ImdbRatingParseException('expected a JSON object');
    }

    final ImdbRating rating = ImdbRating.fromJson(decoded);
    _memory[key] = _MemoryEntry(rating, DateTime.now());

    if (cache != null) {
      try {
        await cache!.write(rating, title: title, year: year);
      } on Object catch (_) {
        // Persistence is best-effort by contract.
      }
    }
    return rating;
  }

  Future<T> _limited<T>(Future<T> Function() action) async {
    if (_activeRequests >= maxConcurrentRequests) {
      final Completer<void> waiter = Completer<void>();
      _waiting.add(waiter);
      await waiter.future;
    }
    _activeRequests++;
    try {
      return await action();
    } finally {
      _activeRequests--;
      if (_waiting.isNotEmpty) _waiting.removeFirst().complete();
    }
  }

  Future<ImdbRatingHttpResponse> _send(
    Uri url,
    Map<String, String> headers,
  ) async {
    final http.Response response = await _client
        .get(url, headers: headers)
        .timeout(timeout);
    return ImdbRatingHttpResponse(
      statusCode: response.statusCode,
      body: response.body,
    );
  }

  /// Test-only: drop memory and pending requests between cases.
  void clearCache() {
    _memory.clear();
  }
}
