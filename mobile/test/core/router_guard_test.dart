import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stashly/core/auth/auth_repository.dart';
import 'package:stashly/core/router.dart';

const _user = AuthUser(uid: 'u1');
const _loading = AsyncLoading<AuthUser?>();
const _out = AsyncData<AuthUser?>(null);
const _in = AsyncData<AuthUser?>(_user);

String? r(AsyncValue<AuthUser?> a, String uri) =>
    authRedirect(a, Uri.parse(uri));

void main() {
  test('guard_unknown_state_goes_to_splash_keeping_origin', () {
    expect(r(_loading, '/goals'), '/splash?from=%2Fgoals');
    expect(r(_loading, '/splash'), isNull);
    expect(r(_loading, '/login'), '/splash');
  });

  test('AUTH-001 guard_signed_out_goes_to_login_keeping_origin', () {
    expect(r(_out, '/home'), '/login?from=%2Fhome');
    expect(
      r(_out, '/co-save/join?code=BAL2K9'),
      '/login?from=%2Fco-save%2Fjoin%3Fcode%3DBAL2K9',
    );
    expect(r(_out, '/login'), isNull);
    expect(r(_out, '/login/email'), isNull);
    expect(r(_out, '/splash'), '/login');
    expect(r(_out, '/splash?from=%2Fradar'), '/login?from=%2Fradar');
  });

  test('AUTH-002 guard_signed_in_leaves_login_for_home_or_safe_origin', () {
    expect(r(_in, '/login'), '/home');
    expect(r(_in, '/login/email'), '/home');
    expect(r(_in, '/splash'), '/home');
    expect(r(_in, '/'), '/home');
    expect(r(_in, '/login?from=%2Fradar'), '/radar');
    expect(r(_in, '/splash?from=%2Fgoals'), '/goals');
    expect(r(_in, '/goals'), isNull);
  });

  test('guard_ignores_unsafe_origin_targets', () {
    expect(r(_in, '/login?from=%2F%2Fevil.com'), '/home');
    expect(r(_in, '/login?from=https%3A%2F%2Fevil.com'), '/home');
    expect(r(_in, '/login?from=%2Flogin'), '/home');
    expect(safeFrom('/goals'), '/goals');
    expect(safeFrom(null), isNull);
  });

  test('guard_treats_auth_stream_error_as_signed_out', () {
    final err = AsyncError<AuthUser?>(StateError('x'), StackTrace.empty);
    expect(r(err, '/home'), '/login?from=%2Fhome');
  });

  test('guard_keeps_previous_session_while_reloading', () {
    const reloading = AsyncData<AuthUser?>(_user);
    expect(r(reloading, '/goals'), isNull);
  });
}
