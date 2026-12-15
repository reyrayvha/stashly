import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stashly/core/auth/auth_providers.dart';
import 'package:stashly/core/auth/auth_repository.dart';

import '../support/app_harness.dart';
import '../support/fake_auth.dart';

void main() {
  testWidgets('AUTH-001 google_sign_in_opens_home', (tester) async {
    final auth = FakeAuthRepository();
    final app = await AppHarness.start(tester, auth);
    expect(app.location, startsWith('/login'));
    expect(find.text('MASUK DENGAN GOOGLE'), findsOneWidget);
    await tester.tap(find.text('MASUK DENGAN GOOGLE'));
    await tester.pumpAndSettle();
    expect(auth.calls, ['google']);
    expect(app.location, '/home');
    expect(
      find.text('HOME'),
      findsWidgets,
      reason: 'tab Home aktif di bottom nav',
    );
  });

  testWidgets('AUTH-001 google_cancelled_shows_no_error_and_stays_on_login', (
    tester,
  ) async {
    final auth = FakeAuthRepository()
      ..failWith = const AuthException(AuthErrorCode.cancelled, 'dibatalkan');
    final app = await AppHarness.start(tester, auth);
    await tester.tap(find.text('MASUK DENGAN GOOGLE'));
    await tester.pumpAndSettle();
    expect(app.location, startsWith('/login'));
    expect(find.text('dibatalkan'), findsNothing);
  });

  testWidgets('google_failure_shows_server_safe_message', (tester) async {
    final auth = FakeAuthRepository()
      ..failWith = const AuthException(
        AuthErrorCode.network,
        'Tidak ada koneksi internet.',
      );
    await AppHarness.start(tester, auth);
    await tester.tap(find.text('MASUK DENGAN GOOGLE'));
    await tester.pumpAndSettle();
    expect(find.text('Tidak ada koneksi internet.'), findsOneWidget);
  });

  testWidgets('AUTH-002 email_sign_in_validates_then_opens_home', (
    tester,
  ) async {
    final auth = FakeAuthRepository();
    final app = await AppHarness.start(tester, auth);
    await tester.tap(find.text('MASUK DENGAN EMAIL'));
    await tester.pumpAndSettle();
    expect(app.location, startsWith('/login/email'));

    await tester.tap(find.text('MASUK').last);
    await tester.pump();
    expect(find.text('Masukkan email yang valid.'), findsOneWidget);
    expect(find.text('Password wajib diisi.'), findsOneWidget);
    expect(auth.calls, isEmpty);

    await tester.enterText(find.byType(EditableText).at(0), 'raka@example.com');
    await tester.enterText(find.byType(EditableText).at(1), 'rahasia123');
    await tester.tap(find.text('MASUK').last);
    await tester.pumpAndSettle();
    expect(auth.calls, ['signIn:raka@example.com']);
    expect(app.location, '/home');
  });

  testWidgets('AUTH-002 sign_up_requires_8_chars_password', (tester) async {
    final auth = FakeAuthRepository();
    final app = await AppHarness.start(tester, auth);
    await tester.tap(find.text('MASUK DENGAN EMAIL'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('DAFTAR'));
    await tester.pump();
    await tester.enterText(find.byType(EditableText).at(0), 'baru@example.com');
    await tester.enterText(find.byType(EditableText).at(1), '1234567');
    await tester.tap(find.text('DAFTAR').last);
    await tester.pump();
    expect(find.text('Password minimal 8 karakter.'), findsOneWidget);
    expect(auth.calls, isEmpty);
    await tester.enterText(find.byType(EditableText).at(1), '12345678');
    await tester.tap(find.text('DAFTAR').last);
    await tester.pumpAndSettle();
    expect(auth.calls, ['signUp:baru@example.com']);
    expect(app.location, '/home');
  });

  testWidgets('email_wrong_password_shows_error_and_keeps_input', (
    tester,
  ) async {
    final auth = FakeAuthRepository()
      ..failWith = const AuthException(
        AuthErrorCode.invalidCredentials,
        'Email atau password salah.',
      );
    final app = await AppHarness.start(tester, auth);
    await tester.tap(find.text('MASUK DENGAN EMAIL'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(EditableText).at(0), 'raka@example.com');
    await tester.enterText(find.byType(EditableText).at(1), 'salahsalah');
    await tester.tap(find.text('MASUK').last);
    await tester.pumpAndSettle();
    expect(find.text('Email atau password salah.'), findsOneWidget);
    expect(app.location, startsWith('/login/email'));
    expect(find.text('raka@example.com'), findsOneWidget);
  });

  testWidgets('password_field_is_obscured', (tester) async {
    await AppHarness.start(tester, FakeAuthRepository());
    await tester.tap(find.text('MASUK DENGAN EMAIL'));
    await tester.pumpAndSettle();
    final fields = tester
        .widgetList<EditableText>(find.byType(EditableText))
        .toList();
    expect(fields[0].obscureText, isFalse);
    expect(fields[1].obscureText, isTrue);
  });

  testWidgets('guard_deep_link_survives_login', (tester) async {
    final auth = FakeAuthRepository();
    final app = await AppHarness.start(tester, auth);
    app.router.go('/goals');
    await tester.pumpAndSettle();
    expect(app.location, '/login?from=%2Fgoals');
    await tester.tap(find.text('MASUK DENGAN GOOGLE'));
    await tester.pumpAndSettle();
    expect(app.location, '/goals');
  });

  testWidgets('guard_signed_in_user_skips_login_and_sign_out_returns_to_it', (
    tester,
  ) async {
    final auth = FakeAuthRepository(initial: FakeAuthRepository.demo);
    final app = await AppHarness.start(tester, auth);
    expect(app.location, '/home');
    await auth.signOut();
    await tester.pumpAndSettle();
    expect(app.location, startsWith('/login'));
  });

  testWidgets('splash_shown_until_auth_state_is_known', (tester) async {
    final auth = FakeAuthRepository(emitInitial: false);
    final app = await AppHarness.start(tester, auth);
    expect(app.location, startsWith('/splash'));
    expect(find.text('MASUK DENGAN GOOGLE'), findsNothing);
    auth.emit();
    await tester.pumpAndSettle();
    expect(app.location, startsWith('/login'));
  });

  testWidgets('AUTH-005 session_expired_notice_is_shown_on_login', (
    tester,
  ) async {
    final auth = FakeAuthRepository(initial: FakeAuthRepository.demo);
    final app = await AppHarness.start(tester, auth);
    app.container.read(sessionNoticeProvider.notifier).expired();
    await auth.signOut();
    await tester.pumpAndSettle();
    expect(find.text('Sesi berakhir. Silakan masuk lagi.'), findsOneWidget);
  });

  testWidgets('bottom_nav_switches_tabs', (tester) async {
    final app = await AppHarness.start(
      tester,
      FakeAuthRepository(initial: FakeAuthRepository.demo),
    );
    await tester.tap(find.text('RADAR'));
    await tester.pumpAndSettle();
    expect(app.location, '/radar');
    await tester.tap(find.text('CO-SAVE'));
    await tester.pumpAndSettle();
    expect(app.location, '/co-save');
  });
}
