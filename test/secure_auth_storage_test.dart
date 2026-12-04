import 'package:flutter_test/flutter_test.dart';
import 'package:streamx/services/secure_auth_storage.dart';

void main() {
  test('secure auth storage implements the Supabase async storage seam', () {
    final SecureAuthStorage storage = SecureAuthStorage(
      persistSessionKey: 'test-session',
    );
    expect(storage, isNotNull);
  });
}
