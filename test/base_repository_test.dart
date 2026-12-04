import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:streamx/repositories/base_repository.dart';

void main() {
  test('describeError hides internal privilege tokens', () {
    for (final String token in <String>[
      'ADMIN_REQUIRED',
      'VIP_REQUIRED',
      'CONTENT_UNAVAILABLE',
      'no_ad_proof',
      'invalid_session',
    ]) {
      final String message = safeErrorMessage(
        PostgrestException(message: 'PostgREST failed: $token', code: 'P0001'),
      );
      expect(message, isNot(contains(token)));
      expect(message, isNot(contains('PostgREST failed')));
    }
  });

  test('describeError still maps RLS violations', () {
    expect(
      safeErrorMessage(
        PostgrestException(message: 'row level security', code: '42501'),
      ),
      'You do not have access to this content.',
    );
  });
}
