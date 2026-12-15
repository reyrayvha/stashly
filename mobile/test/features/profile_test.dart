import 'package:flutter/services.dart' show TextCapitalization;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stashly/core/api_providers.dart';
import 'package:stashly/features/profile/profile_screen.dart';

import '../support/app_harness.dart';
import '../support/fake_adapter.dart';
import '../support/fake_auth.dart';
import '../support/fixtures.dart';

Future<(AppHarness, FakeAdapter, FakeAuthRepository)> _open(
  WidgetTester tester,
  String path,
  List<Object> responses,
) async {
  final fake = fakeApi([...responses]);
  final auth = FakeAuthRepository(initial: FakeAuthRepository.demo);
  final app = await AppHarness.start(
    tester,
    auth,
    overrides: [apiProvider.overrideWithValue(fake.api)],
  );
  app.router.go(path);
  await _settle(tester);
  return (app, fake.adapter, auth);
}

Future<void> _settle(WidgetTester tester) async {
  await tester.pumpAndSettle();
  await tester.pump(const Duration(milliseconds: 50));
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pump();
  await tester.tap(f);
  await _settle(tester);
}

Future<void> _flushToast(WidgetTester tester) =>
    tester.pump(const Duration(seconds: 5));

void main() {
  test('AUTH-006 display_name_1_to_24_after_trim', () {
    expect(validateDisplayName(''), isNotNull);
    expect(validateDisplayName('   '), isNotNull);
    expect(validateDisplayName('a'), isNull);
    expect(validateDisplayName('x' * 24), isNull);
    expect(validateDisplayName('x' * 25), isNotNull);
    expect(validateDisplayName('  ${'x' * 24}  '), isNull);
  });

  group('profil', () {
    testWidgets(
      'AUTH-006 app_bar_avatar_opens_settings_and_shows_name_and_email',
      (tester) async {
        final (app, _, _) = await _open(tester, '/home', [
          FakeAdapter.json(200, meJson()),
        ]);
        await tester.tap(find.bySemanticsLabel('Profil'));
        await _settle(tester);
        expect(app.location, '/settings');
        expect(find.text('Raka Pratama'), findsWidgets);
        expect(find.text('raka@example.com'), findsOneWidget);
        expect(
          find.text(
            'Pengingat 3 hari sebelum langganan terpotong, dan kabar saat teman setor ke brankas bareng.',
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets('AUTH-006 null_email_is_hidden', (tester) async {
      await _open(tester, '/settings', [
        FakeAdapter.json(200, meJson(email: null)),
      ]);
      expect(find.text('raka@example.com'), findsNothing);
      expect(find.text('Raka Pratama'), findsWidgets);
    });

    testWidgets('AUTH-006 save_name_sends_trimmed_patch_toasts_and_refreshes', (
      tester,
    ) async {
      final (_, adapter, _) = await _open(tester, '/settings', [
        FakeAdapter.json(200, meJson()),
        FakeAdapter.json(200, meJson(name: 'Raka')),
        FakeAdapter.json(200, meJson(name: 'Raka')),
      ]);
      await tester.enterText(find.byType(EditableText).first, '  Raka  ');
      await tester.pump();
      await _tap(tester, find.text('SIMPAN NAMA'));
      final r = adapter.requests[1];
      expect((r.method, r.path), ('PATCH', '/me'));
      expect(r.data, {'display_name': 'Raka'});
      expect(find.text('Nama tersimpan.'), findsOneWidget);
      expect(
        adapter.requests.length,
        greaterThan(2),
        reason: 'profil dimuat ulang',
      );
      await _flushToast(tester);
    });

    testWidgets('AUTH-006 blank_name_is_blocked_on_client', (tester) async {
      final (_, adapter, _) = await _open(tester, '/settings', [
        FakeAdapter.json(200, meJson()),
      ]);
      await tester.enterText(find.byType(EditableText).first, '   ');
      await tester.pump();
      await _tap(tester, find.text('SIMPAN NAMA'));
      expect(
        find.text('Nama wajib diisi, 1\u201324 karakter.'),
        findsOneWidget,
      );
      expect(adapter.requests, hasLength(1));
    });

    testWidgets('AUTH-006 server_422_maps_to_name_field', (tester) async {
      await _open(tester, '/settings', [
        FakeAdapter.json(200, meJson()),
        FakeAdapter.json(422, {
          'code': 'VALIDATION_FAILED',
          'message': 'x',
          'fields': {'display_name': 'Nama tidak boleh berisi tautan.'},
        }),
      ]);
      await _tap(tester, find.text('SIMPAN NAMA'));
      expect(find.text('Nama tidak boleh berisi tautan.'), findsOneWidget);
    });

    testWidgets('AUTH-006 notify_toggle_patches_and_updates_description', (
      tester,
    ) async {
      final (_, adapter, _) = await _open(tester, '/settings', [
        FakeAdapter.json(200, meJson()),
        FakeAdapter.json(200, meJson(notify: false)),
        FakeAdapter.json(200, meJson(notify: false)),
      ]);
      await _tap(tester, find.bySemanticsLabel('Pengingat & notifikasi'));
      final r = adapter.requests[1];
      expect((r.method, r.path), ('PATCH', '/me'));
      expect(r.data, {'notify_enabled': false});
      expect(
        find.textContaining('Anda tidak akan menerima pengingat'),
        findsOneWidget,
      );
    });

    testWidgets('AUTH-006 notify_toggle_failure_reverts_and_toasts', (
      tester,
    ) async {
      await _open(tester, '/settings', [
        FakeAdapter.json(200, meJson()),
        FakeAdapter.json(503, {
          'code': 'INTERNAL',
          'message': 'Gagal menyimpan.',
        }),
      ]);
      await _tap(tester, find.bySemanticsLabel('Pengingat & notifikasi'));
      expect(find.text('Gagal menyimpan.'), findsOneWidget);
      expect(find.textContaining('Pengingat 3 hari sebelum'), findsOneWidget);
      await _flushToast(tester);
    });

    testWidgets('AUTH-011 sign_out_calls_auth_and_goes_to_login', (
      tester,
    ) async {
      final (app, _, auth) = await _open(tester, '/settings', [
        FakeAdapter.json(200, meJson()),
      ]);
      await _tap(tester, find.text('KELUAR'));
      expect(auth.calls, contains('signOut'));
      expect(app.location, startsWith('/login'));
    });

    testWidgets('AUTH-006 load_error_shows_banner_and_retry', (tester) async {
      await _open(tester, '/settings', [
        FakeAdapter.json(503, {
          'code': 'UNAVAILABLE',
          'message': 'Gagal memuat.',
        }),
        FakeAdapter.json(200, meJson()),
      ]);
      expect(find.text('Gagal memuat.'), findsOneWidget);
      await _tap(tester, find.text('COBA LAGI'));
      expect(find.text('raka@example.com'), findsOneWidget);
    });
  });

  group('hapus akun', () {
    Future<void> openDialog(WidgetTester tester) async {
      await _tap(tester, find.text('HAPUS AKUN').last);
    }

    testWidgets('AUTH-020 impact_screen_lists_consequences_and_no_money_note', (
      tester,
    ) async {
      final (app, _, _) = await _open(tester, '/settings', [
        FakeAdapter.json(200, meJson()),
      ]);
      await _tap(tester, find.text('Hapus akun'));
      expect(app.location, '/settings/delete-account');
      expect(find.text('HAPUS AKUN DAN SEMUA DATA?'), findsOneWidget);
      expect(
        find.textContaining('Target pribadi dan riwayat setorannya'),
        findsOneWidget,
      );
      expect(find.textContaining('Anggota terhapus'), findsOneWidget);
      expect(find.textContaining('kepemilikan pindah'), findsOneWidget);
      expect(
        find.textContaining(
          'tidak memindahkan, menarik, atau mengembalikan uang',
        ),
        findsOneWidget,
      );
    });

    testWidgets(
      'AUTH-020 confirm_button_needs_exact_HAPUS_and_field_capitalizes',
      (tester) async {
        final (_, adapter, _) = await _open(
          tester,
          '/settings/delete-account',
          [],
        );
        await openDialog(tester);
        expect(find.text('HAPUS AKUN?'), findsOneWidget);
        final field = tester.widget<EditableText>(find.byType(EditableText));
        expect(field.textCapitalization, TextCapitalization.characters);
        await tester.enterText(find.byType(EditableText), 'HAP');
        await tester.pump();
        await tester.tap(find.text('HAPUS AKUN').last);
        await _settle(tester);
        expect(adapter.requests, isEmpty, reason: 'belum cocok');
        expect(find.text('HAPUS AKUN?'), findsOneWidget);
      },
    );

    testWidgets('AUTH-020 cancel_dialog_sends_nothing', (tester) async {
      final (_, adapter, _) = await _open(
        tester,
        '/settings/delete-account',
        [],
      );
      await openDialog(tester);
      await _tap(tester, find.text('BATAL').last);
      expect(adapter.requests, isEmpty);
      expect(find.text('HAPUS AKUN?'), findsNothing);
    });

    testWidgets(
      'AUTH-020 delete_sends_confirm_then_signs_out_to_login_with_notice',
      (tester) async {
        final (app, adapter, auth) = await _open(
          tester,
          '/settings/delete-account',
          [FakeAdapter.json(204, null)],
        );
        await openDialog(tester);
        await tester.enterText(find.byType(EditableText), 'HAPUS');
        await tester.pump();
        await tester.tap(find.text('HAPUS AKUN').last);
        await _settle(tester);
        final r = adapter.requests.single;
        expect((r.method, r.path), ('DELETE', '/me'));
        expect(r.data, {'confirm': 'HAPUS'});
        expect(auth.calls, contains('signOut'));
        expect(app.location, startsWith('/login'));
        expect(find.text('Akun Anda sudah dihapus.'), findsOneWidget);
      },
    );

    testWidgets(
      'AUTH-020 failure_keeps_session_and_shows_banner_on_impact_screen',
      (tester) async {
        final (app, _, auth) = await _open(tester, '/settings/delete-account', [
          FakeAdapter.json(503, {
            'code': 'UNAVAILABLE',
            'message': 'Layanan sedang gangguan.',
          }),
        ]);
        await openDialog(tester);
        await tester.enterText(find.byType(EditableText), 'HAPUS');
        await tester.pump();
        await tester.tap(find.text('HAPUS AKUN').last);
        await _settle(tester);
        expect(find.text('Layanan sedang gangguan.'), findsOneWidget);
        expect(find.text('HAPUS AKUN DAN SEMUA DATA?'), findsOneWidget);
        expect(auth.calls, isNot(contains('signOut')));
        expect(app.location, '/settings/delete-account');
      },
    );
  });
}
