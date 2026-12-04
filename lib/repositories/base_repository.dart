import 'package:supabase_flutter/supabase_flutter.dart';

/// Database access foundation for StreamX (PostgREST via Supabase).
///
/// SECURITY (master rules):
/// - Queries always run AS THE SUPABASE ANON KEY CHILD CLIENT — i.e. as the
///   current signed-in user or an anonymous visitor. Row Level Security
///   (RLS) policies on the server are the real enforcement layer; this
///   repository assumes every table it touches has RLS enabled.
/// - No table is trusted without policies. Admin-only writes must be
///   restricted by RLS + role checks on the server, never by hiding UI.
///
/// Feature repositories (home, rewards, premium, admin, ...) will extend
/// or compose this class instead of touching PostgREST directly.
class BaseRepository {
  BaseRepository(this._client);

  final SupabaseClient _client;

  /// Simple equality filters, e.g. `{'title_id': titleId}`.
  Future<List<Map<String, dynamic>>> list(
    String table, {
    String columns = '*',
    Map<String, Object> filters = const {},
    String? orderBy,
    bool ascending = false,
    int? limit,
  }) {
    var request = _client.from(table).select(columns).applyFilters(filters);
    if (orderBy == null && limit == null) {
      return request;
    }
    if (orderBy == null) {
      return request.limit(limit!);
    }
    final ordered = request.order(orderBy, ascending: ascending);
    if (limit == null) {
      return ordered;
    }
    return ordered.limit(limit);
  }

  /// First matching row or `null` when nothing matched.
  Future<Map<String, dynamic>?> first(
    String table, {
    String columns = '*',
    Map<String, Object> filters = const {},
  }) async {
    final rows = await _client
        .from(table)
        .select(columns)
        .applyFilters(filters)
        .limit(1);
    return rows.isEmpty ? null : rows.first;
  }

  /// Inserts and returns the new rows (requires RLS insert policy).
  Future<List<Map<String, dynamic>>> insert(
    String table,
    Map<String, dynamic> values, {
    String columns = '*',
  }) {
    return _client.from(table).insert(values).select(columns);
  }

  /// Applies equality filters + updates, returning affected rows.
  Future<List<Map<String, dynamic>>> update(
    String table, {
    required Map<String, Object> filters,
    required Map<String, dynamic> values,
    String columns = '*',
  }) {
    return _client
        .from(table)
        .update(values)
        .applyFilters(filters)
        .select(columns);
  }

  /// Deletes rows by equality filters, returning the deleted rows.
  Future<List<Map<String, dynamic>>> delete(
    String table, {
    required Map<String, Object> filters,
    String columns = '*',
  }) {
    return _client
        .from(table)
        .delete()
        .applyFilters(filters)
        .select(columns);
  }

  /// Normalizes Supabase/data errors into a single user-presentable
  /// message. Feature layers may extend this with their own cases.
  String describeError(Object error) => safeErrorMessage(error);
}

const List<String> _internalErrorTokens = <String>[
  'ADMIN_REQUIRED',
  'VIP_REQUIRED',
  'CONTENT_UNAVAILABLE',
  'no_ad_proof',
  'invalid_session',
  'already_claimed',
  'session_expired',
  'too_fast',
  'limit_reached',
  'PostgREST failed',
  'permission denied',
  'relation ',
];

/// Maps backend errors to messages safe to show in the UI. Internal tokens
/// and raw PostgREST/PostgSQL text must never reach a user-facing snackbar.
String safeErrorMessage(Object error) {
  if (error is PostgrestException) {
    // 42501 = RLS violation.
    if (error.code == '42501') {
      return 'You do not have access to this content.';
    }
    for (final String token in _internalErrorTokens) {
      if (error.message.toLowerCase().contains(token.toLowerCase())) {
        return 'This action could not be completed. Please try again.';
      }
    }
    return error.message;
  }
  if (error is AuthApiException) {
    for (final String token in _internalErrorTokens) {
      if (error.message.toLowerCase().contains(token.toLowerCase())) {
        return 'Sign-in could not be completed. Please try again.';
      }
    }
    return error.message;
  }
  return 'Something went wrong. Please try again.';
}

extension _PostgrestFilterX<T extends Object?>
    on PostgrestFilterBuilder<T> {
  PostgrestFilterBuilder<T> applyFilters(Map<String, Object> filters) {
    var request = this;
    filters.forEach((column, value) {
      request = request.eq(column, value);
    });
    return request;
  }
}
