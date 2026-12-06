import 'package:flutter_test/flutter_test.dart';
import 'package:streamx/features/auth/domain/verification_routing.dart';

void main() {
  group('VerificationRouting', () {
    test('routes to verify when the server guard requires it and a session exists', () {
      expect(
        VerificationRouting.mustVerify(
          serverGuardRequiresVerification: true,
          hasSession: true,
        ),
        isTrue,
      );
    });

    test('grandfathered and already-verified users keep their normal sign-in', () {
      expect(
        VerificationRouting.mustVerify(
          serverGuardRequiresVerification: false,
          hasSession: true,
        ),
        isFalse,
      );
    });

    test('no session means no verify redirect (e.g. pre-confirmation signup)', () {
      expect(
        VerificationRouting.mustVerify(
          serverGuardRequiresVerification: true,
          hasSession: false,
        ),
        isFalse,
      );
    });

    test('verify prompt names the exact email address', () {
      expect(
        VerificationRouting.messageFor('user@gmail.com'),
        contains('user@gmail.com'),
      );
    });
  });
}
