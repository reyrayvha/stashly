import 'package:flutter_test/flutter_test.dart';
import 'package:stashly/core/auth/auth_repository.dart';
import 'package:stashly/core/auth/firebase_auth_repository.dart';

void main() {
  group('AUTH-002 mapFirebaseAuthCode', () {
    test('wrong_credentials_all_share_one_non_revealing_message', () {
      for (final c in [
        'invalid-credential',
        'wrong-password',
        'user-not-found',
        'invalid-email',
      ]) {
        final e = mapFirebaseAuthCode(c);
        expect(e.code, AuthErrorCode.invalidCredentials, reason: c);
        expect(e.message, 'Email atau password salah.', reason: c);
      }
    });

    test('email_in_use_weak_password_and_network', () {
      expect(
        mapFirebaseAuthCode('email-already-in-use').code,
        AuthErrorCode.emailInUse,
      );
      expect(
        mapFirebaseAuthCode('weak-password').code,
        AuthErrorCode.weakPassword,
      );
      expect(
        mapFirebaseAuthCode('network-request-failed').code,
        AuthErrorCode.network,
      );
    });

    test('unknown_code_falls_back_to_generic_indonesian_message', () {
      final e = mapFirebaseAuthCode('something-new');
      expect(e.code, AuthErrorCode.unknown);
      expect(e.message, 'Terjadi kesalahan. Coba lagi.');
    });

    test('too_many_requests_has_its_own_message', () {
      expect(
        mapFirebaseAuthCode('too-many-requests').message,
        contains('Terlalu banyak percobaan'),
      );
    });
  });
}
