import 'package:flutter_test/flutter_test.dart';

import 'package:streamx/features/auth/presentation/auth_validators.dart';

void main() {
  test('password requires 12 characters and character classes', () {
    expect(validatePassword('short'), isNotNull);
    expect(validatePassword('lowercaseonly'), isNotNull);
    expect(validatePassword('AllLower1!34'), isNull);
    expect(validatePassword('Str0ng!Passw0rd'), isNull);
  });
}
