import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stashly/core/api_providers.dart';
import 'package:stashly/core/auth/auth_repository.dart';
import 'package:stashly/core/format/date.dart';
import 'package:stashly/core/push/push_client.dart';
import 'package:stashly/core/push/push_providers.dart';
import 'package:stashly/core/push/push_route.dart';
import 'package:stashly/features/notifications/notification_prompt.dart';
import 'package:stashly/features/radar/radar_providers.dart';

import '../support/app_harness.dart';
import '../support/fake_adapter.dart';
import '../support/fake_auth.dart';
import '../support/fake_push.dart';
import '../support/fixtures.dart';

Future<(AppHarness, FakeAdapter, FakePushClient, FakeAuthRepository)> _open(
  WidgetTester tester, {
  FakePushClient? push,
  List<Object> responses = const [],
  bool signedIn = true,
  String? path,
}) async {
  final fake = fakeApi([...responses]);
  final client = push ?? FakePushClient();
  final auth = FakeAuthRepository(
    initial: signedIn ? FakeAuthRepository.demo : null,
  );
  final app = await AppHarness.start(
    tester,
    auth,
    overrides: [
      apiProvider.overrideWithValue(fake.api),
      pushClientProvider.overrideWithValue(client),
      subscriptionsProvider.overrideWith(
        (ref) async => referenceSubscriptions(),
      ),
    ],
  );
  if (path != null) {
    // Layar penuh dibuka dari dalam shell (seperti pengguna sungguhan), supaya shell tetap terpasang.
    app.router.go(
      path.startsWith('/radar/')
          ? '/radar'
          : (path.startsWith('/co-save/') ? '/co-save' : path),
    );
    await _settle(tester);
    if (path.startsWith('/radar/') || path.startsWith('/co-save/')) {
      app.router.push(path);
    }
  }
  await _settle(tester);
  return (app, fake.adapter, client, auth);
}

Future<void> _settle(WidgetTester tester) async {
  await tester.pumpAndSettle();
  await tester.pump(const Duration(milliseconds: 50));
  await tester.pumpAndSettle();
}

/// Prefs lokal (drift) selesai di waktu nyata; beri kesempatan sebelum memeriksa kartu pra-izin.
Future<void> _prefsIdle(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 1));
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 150)),
  );
  await _settle(tester);
}

Future<void> _flushToast(WidgetTester tester) =>
    tester.pump(const Duration(seconds: 5));

void main() {
  group('resolvePushRoute', () {
    test('SUB-024 whitelist_maps_radar_home_and_vaults', () {
      expect(resolvePushRoute(null), isNull);
      expect(resolvePushRoute('/radar'), '/radar');
      expect(resolvePushRoute('/home'), '/home');
      expect(resolvePushRoute('/vaults/abc-123'), '/co-save/abc-123');
      expect(resolvePushRoute('/co-save/abc-123'), '/co-save/abc-123');
    });

    test('SUB-024 anything_else_falls_back_to_home', () {
      for (final r in [
        '/settings',
        '/settings/delete-account',
        '//evil.com',
        'https://evil.com',
        '/vaults/',
        '/vaults/a/b',
        '/vaults/../x',
        '/radar/new',
        '',
      ]) {
        expect(resolvePushRoute(r), '/home', reason: r);
      }
    });
  });

  group('pendaftaran token', () {
    testWidgets('AUTH-010 registers_token_after_login_with_android_platform', (
      tester,
    ) async {
      final (_, adapter, _, _) = await _open(
        tester,
        responses: [FakeAdapter.json(204, null)],
      );
      final r = adapter.requests.single;
      expect((r.method, r.path), ('POST', '/me/devices'));
      expect(r.data, {'fcm_token': 'tok-aaaaaaaaaa', 'platform': 'android'});
    });

    testWidgets('AUTH-010 token_refresh_registers_again', (tester) async {
      final (_, adapter, push, _) = await _open(
        tester,
        responses: [FakeAdapter.json(204, null), FakeAdapter.json(204, null)],
      );
      push.refresh.add('tok-bbbbbbbbbb');
      await _settle(tester);
      expect(adapter.requests, hasLength(2));
      expect(adapter.requests.last.data, {
        'fcm_token': 'tok-bbbbbbbbbb',
        'platform': 'android',
      });
    });

    testWidgets('AUTH-010 nothing_is_sent_when_signed_out', (tester) async {
      final (_, adapter, push, _) = await _open(tester, signedIn: false);
      push.refresh.add('tok-bbbbbbbbbb');
      await _settle(tester);
      expect(adapter.requests, isEmpty);
    });

    testWidgets('AUTH-010 registration_does_not_wait_for_os_permission', (
      tester,
    ) async {
      final (_, adapter, _, _) = await _open(
        tester,
        push: FakePushClient(perm: PushPermission.denied),
        responses: [FakeAdapter.json(204, null)],
      );
      expect(adapter.requests, hasLength(1));
    });

    testWidgets('AUTH-010 registration_failure_does_not_break_the_app', (
      tester,
    ) async {
      final (app, _, _, _) = await _open(
        tester,
        responses: [
          FakeAdapter.json(503, {'code': 'UNAVAILABLE', 'message': 'x'}),
        ],
      );
      expect(app.location, '/home');
    });
  });

  group('ketuk push', () {
    testWidgets('SUB-024 tapping_push_in_background_opens_radar', (
      tester,
    ) async {
      final (app, _, push, _) = await _open(
        tester,
        responses: [FakeAdapter.json(204, null)],
      );
      push.opens.add('/radar');
      await _settle(tester);
      expect(app.location, '/radar');
    });

    testWidgets('SUB-024 vault_route_from_backend_opens_co_save_detail', (
      tester,
    ) async {
      final (app, _, push, _) = await _open(
        tester,
        responses: [FakeAdapter.json(204, null)],
      );
      push.opens.add('/vaults/v-bali');
      await _settle(tester);
      expect(app.location, '/co-save/v-bali');
    });

    testWidgets('SUB-024 unknown_route_goes_home_not_to_arbitrary_path', (
      tester,
    ) async {
      final (app, _, push, _) = await _open(
        tester,
        path: '/radar',
        responses: [FakeAdapter.json(204, null)],
      );
      push.opens.add('/settings/delete-account');
      await _settle(tester);
      expect(app.location, '/home');
    });

    testWidgets('SUB-024 app_launched_from_push_opens_route_after_login', (
      tester,
    ) async {
      final (app, _, _, _) = await _open(
        tester,
        push: FakePushClient(initial: '/radar'),
        responses: [FakeAdapter.json(204, null)],
      );
      expect(app.location, '/radar');
    });

    testWidgets('ADR-0004 foreground_push_shows_toast_with_title_and_body', (
      tester,
    ) async {
      final (_, _, push, _) = await _open(
        tester,
        responses: [FakeAdapter.json(204, null)],
      );
      push.fg.add(
        const PushMessage(
          title: 'H-3: Netflix akan terpotong',
          body: '20 Des dari BCA Debit',
        ),
      );
      await tester.pump();
      await tester.pump();
      expect(
        find.text('H-3: Netflix akan terpotong. 20 Des dari BCA Debit'),
        findsOneWidget,
      );
      await _flushToast(tester);
    });
  });

  group('pra-izin', () {
    testWidgets('AUTH-012 not_asked_on_app_start', (tester) async {
      final (_, _, push, _) = await _open(
        tester,
        responses: [FakeAdapter.json(204, null)],
      );
      expect(find.text('NYALAKAN PENGINGAT?'), findsNothing);
      expect(push.requested, 0);
    });

    testWidgets('AUTH-012 allow_triggers_system_dialog_once', (tester) async {
      final (app, _, push, _) = await _open(
        tester,
        responses: [FakeAdapter.json(204, null)],
      );
      app.container.read(notificationPromptProvider.notifier).request();
      await _settle(tester);
      await _prefsIdle(tester);
      expect(find.text('NYALAKAN PENGINGAT?'), findsOneWidget);
      await tester.tap(find.text('IZINKAN'));
      await _settle(tester);
      expect(push.requested, 1);
      expect(find.text('NYALAKAN PENGINGAT?'), findsNothing);
    });

    testWidgets(
      'AUTH-012 later_closes_without_system_dialog_and_never_reappears',
      (tester) async {
        final (app, _, push, _) = await _open(
          tester,
          responses: [FakeAdapter.json(204, null)],
        );
        app.container.read(notificationPromptProvider.notifier).request();
        await _settle(tester);
        await _prefsIdle(tester);
        await tester.tap(find.text('NANTI SAJA'));
        await _settle(tester);
        expect(push.requested, 0);
        app.container.read(notificationPromptProvider.notifier).request();
        await _settle(tester);
        await _prefsIdle(tester);
        expect(
          find.text('NYALAKAN PENGINGAT?'),
          findsNothing,
          reason: 'pra-prompt hanya sekali',
        );
      },
    );

    testWidgets('AUTH-012 skipped_when_permission_already_decided', (
      tester,
    ) async {
      for (final p in [PushPermission.granted, PushPermission.denied]) {
        final (app, _, _, _) = await _open(
          tester,
          push: FakePushClient(perm: p),
          responses: [FakeAdapter.json(204, null)],
        );
        app.container.read(notificationPromptProvider.notifier).request();
        await _settle(tester);
        await _prefsIdle(tester);
        expect(find.text('NYALAKAN PENGINGAT?'), findsNothing, reason: '$p');
      }
    });

    testWidgets('AUTH-012 first_joined_vault_triggers_prompt', (tester) async {
      await _open(
        tester,
        path: '/co-save/join?code=ABC234',
        responses: [
          FakeAdapter.json(204, null),
          FakeAdapter.json(200, <Object>[]),
          FakeAdapter.json(200, vaultJson(id: 'v-gabung')),
          FakeAdapter.json(200, vaultJson(id: 'v-gabung')),
          ledgerPage([]),
        ],
      );
      await tester.tap(find.text('GABUNG'));
      await _settle(tester);
      await _prefsIdle(tester);
      expect(find.text('NYALAKAN PENGINGAT?'), findsOneWidget);
      await _flushToast(tester);
    });

    testWidgets(
      'AUTH-012 first_created_subscription_triggers_prompt_but_edit_does_not',
      (tester) async {
        final tomorrow = dateOnly(DateTime.now()).add(const Duration(days: 1));
        await _open(
          tester,
          path: '/radar/new',
          responses: [
            FakeAdapter.json(204, null),
            FakeAdapter.json(201, subJson(name: 'Disney+')),
          ],
        );
        final fields = find.byType(EditableText);
        await tester.enterText(fields.at(0), 'Disney+');
        await tester.enterText(fields.at(1), '54000');
        await tester.pump();
        await tester.tap(find.bySemanticsLabel(RegExp('Tanggal tagih')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('${tomorrow.day}'));
        await tester.pump();
        await tester.tap(find.text('PILIH'));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('SIMPAN'));
        await tester.tap(find.text('SIMPAN'));
        await _settle(tester);
        expect(find.text('NYALAKAN PENGINGAT?'), findsOneWidget);
        await _flushToast(tester);
      },
    );
    testWidgets('AUTH-012 editing_a_subscription_does_not_trigger_prompt', (
      tester,
    ) async {
      await _open(
        tester,
        path: '/radar/01900000-0000-7000-8000-0000000000e1/edit',
        responses: [
          FakeAdapter.json(204, null),
          FakeAdapter.json(200, subJson(name: 'Spotify Duo')),
        ],
      );
      await tester.enterText(find.byType(EditableText).at(0), 'Spotify Duo');
      await tester.pump();
      await tester.ensureVisible(find.text('SIMPAN'));
      await tester.pump();
      await tester.tap(find.text('SIMPAN'));
      await _settle(tester);
      await _prefsIdle(tester);
      expect(find.text('NYALAKAN PENGINGAT?'), findsNothing);
      await _flushToast(tester);
    });
  });

  group('keluar', () {
    testWidgets('AUTH-011 sign_out_unregisters_token_before_signing_out', (
      tester,
    ) async {
      final (app, adapter, _, auth) = await _open(
        tester,
        path: '/settings',
        responses: [
          FakeAdapter.json(204, null),
          FakeAdapter.json(200, meJson()),
          FakeAdapter.json(204, null),
        ],
      );
      await tester.tap(find.text('KELUAR'));
      await _settle(tester);
      expect(
        adapter.requests.any(
          (r) => r.method == 'DELETE' && r.path == '/me/devices/tok-aaaaaaaaaa',
        ),
        isTrue,
      );
      expect(auth.calls, contains('signOut'));
      expect(app.location, startsWith('/login'));
    });

    testWidgets('AUTH-011 unregister_failure_does_not_block_sign_out', (
      tester,
    ) async {
      final (app, _, _, auth) = await _open(
        tester,
        path: '/settings',
        responses: [
          FakeAdapter.json(204, null),
          FakeAdapter.json(200, meJson()),
          FakeAdapter.json(503, {'code': 'UNAVAILABLE', 'message': 'x'}),
        ],
      );
      await tester.tap(find.text('KELUAR'));
      await _settle(tester);
      expect(auth.calls, contains('signOut'));
      expect(app.location, startsWith('/login'));
    });
  });

  test('NoopPushClient_has_no_token_and_is_granted', () async {
    const c = NoopPushClient();
    expect(await c.token(), isNull);
    expect(await c.permission(), PushPermission.granted);
    expect(maybeAskNotificationPermission, isNotNull);
    expect(AuthErrorCode.values, isNotEmpty);
  });
}
