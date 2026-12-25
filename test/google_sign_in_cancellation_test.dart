import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:viax/src/global/services/auth/google_auth_service.dart';

void main() {
  test('reconoce cancelaciones y consentimiento rechazado por Google', () {
    for (final error in [
      PlatformException(code: 'sign_in_canceled'),
      PlatformException(code: 'sign_in_cancelled'),
      PlatformException(code: 'access_denied'),
      PlatformException(
        code: 'sign_in_failed',
        message: 'com.google.GIDSignIn',
        details: 'access_denied',
      ),
    ]) {
      expect(GoogleAuthService.isSignInCancellation(error), isTrue);
    }
  });

  test('conserva los fallos reales como errores', () {
    expect(
      GoogleAuthService.isSignInCancellation(
        PlatformException(code: 'sign_in_failed', details: 'network_error'),
      ),
      isFalse,
    );
    expect(
      GoogleAuthService.isSignInCancellation(
        PlatformException(code: 'sign_in_failed', details: 'invalid_client'),
      ),
      isFalse,
    );
  });
}
