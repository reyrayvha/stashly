/// Pengguna yang sedang masuk (Firebase Auth di implementasi nyata).
class AuthUser {
  const AuthUser({required this.uid, this.email, this.displayName});

  final String uid;
  final String? email;
  final String? displayName;
}

enum AuthErrorCode {
  invalidCredentials,
  emailInUse,
  weakPassword,
  network,
  cancelled,
  notConfigured,
  unknown,
}

/// Kegagalan login dengan pesan berbahasa Indonesia yang aman ditampilkan.
class AuthException implements Exception {
  const AuthException(this.code, this.message);

  final AuthErrorCode code;
  final String message;

  @override
  String toString() => 'AuthException($code)';
}

/// Pembungkus penyedia autentikasi. Implementasi Firebase dipasang lewat override provider
/// (T000-43 lanjutan); layar dan router hanya mengenal antarmuka ini.
abstract interface class AuthRepository {
  /// Memancarkan `null` bila tidak ada sesi. Pancaran pertama = status awal diketahui.
  Stream<AuthUser?> authStateChanges();

  Future<void> signInWithGoogle();
  Future<void> signInWithEmail(String email, String password);
  Future<void> signUpWithEmail(String email, String password);
  Future<void> signOut();
}

/// Dipakai selama Firebase belum dikonfigurasi: tidak pernah ada sesi, login ditolak dengan jelas.
class UnconfiguredAuthRepository implements AuthRepository {
  const UnconfiguredAuthRepository();

  static const _error = AuthException(
    AuthErrorCode.notConfigured,
    'Login belum dikonfigurasi di build ini.',
  );

  @override
  Stream<AuthUser?> authStateChanges() => Stream.value(null);

  @override
  Future<void> signInWithGoogle() => Future.error(_error);

  @override
  Future<void> signInWithEmail(String email, String password) =>
      Future.error(_error);

  @override
  Future<void> signUpWithEmail(String email, String password) =>
      Future.error(_error);

  @override
  Future<void> signOut() async {}
}
