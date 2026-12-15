import 'dart:async';

import 'package:stashly/core/auth/auth_repository.dart';

/// AuthRepository palsu untuk test: sesi dikendalikan test, kegagalan bisa diset.
class FakeAuthRepository implements AuthRepository {
  FakeAuthRepository({AuthUser? initial, this.emitInitial = true})
    : _user = initial;

  AuthUser? _user;
  final bool emitInitial;
  final _controller = StreamController<AuthUser?>.broadcast();

  AuthException? failWith;
  final calls = <String>[];
  static const demo = AuthUser(
    uid: 'u1',
    email: 'raka@example.com',
    displayName: 'Raka',
  );

  /// Memancarkan status awal secara manual (untuk menguji splash).
  void emit() => _controller.add(_user);

  void _set(AuthUser? u) {
    _user = u;
    _controller.add(u);
  }

  @override
  Stream<AuthUser?> authStateChanges() async* {
    if (emitInitial) yield _user;
    yield* _controller.stream;
  }

  Future<void> _login(String call) async {
    calls.add(call);
    await Future<void>.delayed(Duration.zero);
    final f = failWith;
    if (f != null) throw f;
    _set(demo);
  }

  @override
  Future<void> signInWithGoogle() => _login('google');

  @override
  Future<void> signInWithEmail(String email, String password) =>
      _login('signIn:$email');

  @override
  Future<void> signUpWithEmail(String email, String password) =>
      _login('signUp:$email');

  @override
  Future<void> signOut() async {
    calls.add('signOut');
    _set(null);
  }
}
