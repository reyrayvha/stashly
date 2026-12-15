import 'package:firebase_auth/firebase_auth.dart' as fb;
import 'package:google_sign_in/google_sign_in.dart';

import '../http.dart';
import 'auth_repository.dart';

/// Memetakan kode galat Firebase Auth ke [AuthException] dengan pesan Indonesia (AUTH-002).
/// Fungsi murni supaya bisa diuji tanpa Firebase. Pesan tidak membocorkan apakah email terdaftar.
AuthException mapFirebaseAuthCode(String code) {
  switch (code) {
    case 'invalid-credential':
    case 'wrong-password':
    case 'user-not-found':
    case 'invalid-email':
    case 'invalid-login-credentials':
      return const AuthException(
        AuthErrorCode.invalidCredentials,
        'Email atau password salah.',
      );
    case 'email-already-in-use':
      return const AuthException(
        AuthErrorCode.emailInUse,
        'Email ini sudah terdaftar. Silakan masuk.',
      );
    case 'weak-password':
      return const AuthException(
        AuthErrorCode.weakPassword,
        'Password terlalu lemah. Gunakan minimal 6 karakter.',
      );
    case 'network-request-failed':
      return const AuthException(
        AuthErrorCode.network,
        'Tidak ada koneksi internet. Coba lagi setelah tersambung.',
      );
    case 'too-many-requests':
      return const AuthException(
        AuthErrorCode.unknown,
        'Terlalu banyak percobaan. Coba lagi beberapa menit lagi.',
      );
    case 'user-disabled':
      return const AuthException(
        AuthErrorCode.unknown,
        'Akun ini dinonaktifkan.',
      );
    default:
      return const AuthException(
        AuthErrorCode.unknown,
        'Terjadi kesalahan. Coba lagi.',
      );
  }
}

/// Implementasi nyata autentikasi (Firebase Auth) sekaligus sumber ID token untuk interceptor Dio.
/// Sesi dikelola SDK Firebase; app tidak menyimpan token atau password sendiri.
class FirebaseAuthRepository implements AuthRepository, TokenSource {
  FirebaseAuthRepository({fb.FirebaseAuth? auth, GoogleSignIn? google})
    : _auth = auth ?? fb.FirebaseAuth.instance,
      _google = google ?? GoogleSignIn.instance;

  final fb.FirebaseAuth _auth;
  final GoogleSignIn _google;

  @override
  Stream<AuthUser?> authStateChanges() => _auth.authStateChanges().map(
    (u) => u == null
        ? null
        : AuthUser(uid: u.uid, email: u.email, displayName: u.displayName),
  );

  @override
  Future<String?> idToken({bool forceRefresh = false}) async =>
      _auth.currentUser?.getIdToken(forceRefresh);

  @override
  Future<void> signInWithGoogle() async {
    try {
      final account = await _google.authenticate();
      final token = account.authentication.idToken;
      if (token == null) {
        throw const AuthException(
          AuthErrorCode.unknown,
          'Login Google gagal. Coba lagi.',
        );
      }
      await _auth.signInWithCredential(
        fb.GoogleAuthProvider.credential(idToken: token),
      );
    } on GoogleSignInException catch (e) {
      throw switch (e.code) {
        GoogleSignInExceptionCode.canceled ||
        GoogleSignInExceptionCode.interrupted => const AuthException(
          AuthErrorCode.cancelled,
          'Login dibatalkan.',
        ),
        GoogleSignInExceptionCode.clientConfigurationError ||
        GoogleSignInExceptionCode.providerConfigurationError =>
          const AuthException(
            AuthErrorCode.notConfigured,
            'Login Google belum dikonfigurasi di build ini.',
          ),
        _ => const AuthException(
          AuthErrorCode.unknown,
          'Login Google gagal. Coba lagi.',
        ),
      };
    } on fb.FirebaseAuthException catch (e) {
      throw mapFirebaseAuthCode(e.code);
    }
  }

  @override
  Future<void> signInWithEmail(String email, String password) async {
    try {
      await _auth.signInWithEmailAndPassword(email: email, password: password);
    } on fb.FirebaseAuthException catch (e) {
      throw mapFirebaseAuthCode(e.code);
    }
  }

  @override
  Future<void> signUpWithEmail(String email, String password) async {
    try {
      await _auth.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );
    } on fb.FirebaseAuthException catch (e) {
      throw mapFirebaseAuthCode(e.code);
    }
  }

  @override
  Future<void> signOut() async {
    try {
      await _google.signOut();
    } on Object {
      // Pengguna email tidak punya sesi Google; abaikan.
    }
    await _auth.signOut();
  }
}
