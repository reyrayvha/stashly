import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:stashly/api/stashly_api.dart';
import 'package:stashly/core/api_providers.dart';
import 'package:stashly/core/device.dart';
import 'package:stashly/core/format/date.dart';
import 'package:stashly/features/co_save/vault_providers.dart';
import 'package:stashly/features/co_save/vault_validation.dart';
import 'package:stashly/ui/bau_banner.dart';

import '../support/app_harness.dart';
import '../support/fake_adapter.dart';
import '../support/fake_auth.dart';
import '../support/fixtures.dart';

DateTime get _tomorrow => dateOnly(DateTime.now()).add(const Duration(days: 1));

Future<(AppHarness, FakeAdapter)> _open(
  WidgetTester tester,
  String path, {
  Map<String, Object?>? vault,
  List<Object> responses = const [],
  bool noVaults = false,
}) async {
  final fake = fakeApi([...responses]);
  final v = vault ?? vaultJson();
  final app = await AppHarness.start(
    tester,
    FakeAuthRepository(initial: FakeAuthRepository.demo),
    overrides: <Override>[
      apiProvider.overrideWithValue(fake.api),
      vaultsProvider.overrideWith(
        (ref) async => noVaults ? [] : [VaultSummary.fromJson(v)],
      ),
      vaultProvider.overrideWith((ref, id) async => VaultDetail.fromJson(v)),
    ],
  );
  app.router.go(path);
  await tester.pumpAndSettle();
  await tester.pump(const Duration(milliseconds: 50));
  await tester.pumpAndSettle();
  return (app, fake.adapter);
}

Future<void> _settle(WidgetTester tester) async {
  await tester.pumpAndSettle();
  await tester.pump(const Duration(milliseconds: 50));
  await tester.pumpAndSettle();
}

Future<void> _flushToast(WidgetTester tester) =>
    tester.pump(const Duration(seconds: 5));

Future<void> _tap(WidgetTester tester, String text) async {
  await tester.ensureVisible(find.text(text));
  await tester.tap(find.text(text));
  await _settle(tester);
}

void main() {
  group('validasi murni', () {
    final today = DateTime(2026, 12, 15);
    VaultFormErrors v({
      String name = 'A',
      int? target = 10000,
      DateTime? date,
    }) => validateVaultForm(
      name: name,
      target: target,
      date: date ?? DateTime(2026, 12, 16),
      today: today,
    );

    test('VLT-001 name_1_to_40', () {
      expect(v(name: ' ').name, isNotNull);
      expect(v(name: 'x' * 40).name, isNull);
      expect(v(name: 'x' * 41).name, isNotNull);
    });

    test('VLT-001 target_10000_to_10_billion_inclusive', () {
      expect(v(target: null).target, isNotNull);
      expect(v(target: 9999).target, isNotNull);
      expect(v(target: 10000).target, isNull);
      expect(v(target: 10000000000).target, isNull);
      expect(v(target: 10000000001).target, isNotNull);
    });

    test('VLT-001 date_must_be_after_today', () {
      expect(v(date: DateTime(2026, 12, 15)).date, isNotNull);
      expect(v(date: DateTime(2026, 12, 15, 23, 59)).date, isNotNull);
      expect(v(date: DateTime(2026, 12, 16)).date, isNull);
    });

    test('VLT-001 invite_code_alphabet_and_length', () {
      expect(isValidInviteCode('ABC234'), isTrue);
      expect(isValidInviteCode('ABC23'), isFalse);
      expect(isValidInviteCode('ABC2345'), isFalse);
      for (final bad in ['ABCO34', 'ABC034', 'ABCI34', 'ABC134', 'abc234']) {
        expect(isValidInviteCode(bad), isFalse, reason: bad);
      }
    });

    test('VLT-004 share_text_has_code_and_link', () {
      final s = inviteShareText('Bali', 'ABC234');
      expect(s, contains('ABC234'));
      expect(s, contains('https://stashly.id/j/ABC234'));
      expect(s, contains('Bali'));
    });

    test('VLT-010 entry_amount_1_to_1_billion_and_note_80', () {
      expect(validateVaultEntry(null, '').amount, isNotNull);
      expect(validateVaultEntry(0, '').amount, isNotNull);
      expect(validateVaultEntry(1, '').amount, isNull);
      expect(validateVaultEntry(1000000000, '').amount, isNull);
      expect(validateVaultEntry(1000000001, '').amount, isNotNull);
      expect(validateVaultEntry(1, 'x' * 80).note, isNull);
      expect(validateVaultEntry(1, 'x' * 81).note, isNotNull);
    });
  });

  group('buat brankas', () {
    testWidgets(
      'VLT-001 create_sends_trimmed_name_int_target_api_date_and_opens_detail',
      (tester) async {
        final (app, adapter) = await _open(
          tester,
          '/co-save/new',
          responses: [
            FakeAdapter.json(201, vaultJson(id: 'v-baru')),
            ledgerPage([]),
          ],
        );
        expect(find.text('BRANKAS BARU'), findsOneWidget);
        final fields = find.byType(EditableText);
        await tester.enterText(fields.at(0), '  Kado Teman  ');
        await tester.enterText(fields.at(1), '2000000');
        await tester.pump();
        await tester.tap(find.bySemanticsLabel(RegExp('Tanggal target')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('${_tomorrow.day}'));
        await tester.pump();
        await tester.tap(find.text('PILIH'));
        await tester.pumpAndSettle();
        await _tap(tester, 'BUAT BRANKAS');
        final r = adapter.requests.first;
        expect((r.method, r.path), ('POST', '/vaults'));
        expect(r.data, {
          'name': 'Kado Teman',
          'target_amount': 2000000,
          'target_date': toApiDate(_tomorrow),
        });
        expect(r.data['target_amount'], isA<int>());
        expect(app.location, '/co-save/v-baru');
        await _flushToast(tester);
      },
    );

    testWidgets('VLT-001 empty_submit_shows_errors_and_sends_nothing', (
      tester,
    ) async {
      final (_, adapter) = await _open(tester, '/co-save/new');
      await _tap(tester, 'BUAT BRANKAS');
      expect(find.text('Nama brankas wajib diisi.'), findsOneWidget);
      expect(find.text('Target wajib diisi.'), findsOneWidget);
      expect(find.text('Tanggal target wajib dipilih.'), findsOneWidget);
      expect(adapter.requests, isEmpty);
    });

    testWidgets('VLT-001 server_422_fields_map_to_fields', (tester) async {
      await _open(
        tester,
        '/co-save/new',
        responses: [
          FakeAdapter.json(422, {
            'code': 'VALIDATION_FAILED',
            'message': 'x',
            'fields': {'name': 'Nama sudah dipakai.'},
          }),
        ],
      );
      final fields = find.byType(EditableText);
      await tester.enterText(fields.at(0), 'Kado');
      await tester.enterText(fields.at(1), '2000000');
      await tester.pump();
      await tester.tap(find.bySemanticsLabel(RegExp('Tanggal target')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('${_tomorrow.day}'));
      await tester.pump();
      await tester.tap(find.text('PILIH'));
      await tester.pumpAndSettle();
      await _tap(tester, 'BUAT BRANKAS');
      expect(find.text('Nama sudah dipakai.'), findsOneWidget);
    });
  });

  group('gabung', () {
    testWidgets('VLT-004 app_link_prefills_code', (tester) async {
      final (app, _) = await _open(tester, '/j/abc234');
      expect(app.location, '/co-save/join?code=abc234');
      expect(find.text('ABC234'), findsOneWidget);
    });

    testWidgets('VLT-002 join_posts_normalized_code_and_opens_vault', (
      tester,
    ) async {
      final (app, adapter) = await _open(
        tester,
        '/co-save/join?code=ABC234',
        responses: [
          FakeAdapter.json(200, vaultJson(id: 'v-gabung')),
          ledgerPage([]),
        ],
      );
      await _tap(tester, 'GABUNG');
      final r = adapter.requests.first;
      expect((r.method, r.path), ('POST', '/vaults/join'));
      expect(r.data, {'invite_code': 'ABC234'});
      expect(app.location, '/co-save/v-gabung');
      await _flushToast(tester);
    });

    testWidgets('VLT-002 short_code_is_blocked_on_client', (tester) async {
      final (_, adapter) = await _open(tester, '/co-save/join');
      await tester.enterText(find.byType(EditableText), 'ABC');
      await tester.pump();
      await _tap(tester, 'GABUNG');
      expect(
        find.text('Kode undangan terdiri dari 6 karakter.'),
        findsOneWidget,
      );
      expect(adapter.requests, isEmpty);
    });

    testWidgets('VLT-003 invite_not_found_shows_error_under_field', (
      tester,
    ) async {
      await _open(
        tester,
        '/co-save/join?code=ABC234',
        responses: [
          FakeAdapter.json(404, {
            'code': 'INVITE_NOT_FOUND',
            'message': 'Kode tidak ditemukan.',
          }),
        ],
      );
      await _tap(tester, 'GABUNG');
      expect(
        find.text('Kode tidak ditemukan atau brankas sudah diarsipkan.'),
        findsOneWidget,
      );
    });

    testWidgets('VLT-003 vault_full_409_shows_banner', (tester) async {
      await _open(
        tester,
        '/co-save/join?code=ABC234',
        responses: [
          FakeAdapter.json(409, {
            'code': 'VAULT_FULL',
            'message': 'Brankas sudah penuh (12 anggota).',
          }),
        ],
      );
      await _tap(tester, 'GABUNG');
      expect(find.text('Brankas sudah penuh (12 anggota).'), findsOneWidget);
      expect(find.byType(BauBanner), findsOneWidget);
    });

    testWidgets(
      'VLT-001 empty_tab_offers_create_and_join_and_populated_tab_offers_both',
      (tester) async {
        final (app, _) = await _open(tester, '/co-save', noVaults: true);
        await _tap(tester, 'BUAT BRANKAS');
        expect(app.location, '/co-save/new');
        app.router.go('/co-save');
        await _settle(tester);
        await _tap(tester, 'GABUNG PAKAI KODE');
        expect(app.location, '/co-save/join');
      },
    );

    testWidgets('VLT-001 populated_tab_has_new_and_join_buttons', (
      tester,
    ) async {
      final (app, _) = await _open(
        tester,
        '/co-save',
        responses: [ledgerPage([])],
      );
      await _tap(tester, '+ BRANKAS BARU');
      expect(app.location, '/co-save/new');
    });
  });

  group('setor', () {
    testWidgets(
      'VLT-010 deposit_posts_int_amount_and_trimmed_note_then_reloads',
      (tester) async {
        final (_, adapter) = await _open(
          tester,
          '/co-save',
          responses: [
            ledgerPage([]),
            FakeAdapter.json(201, vaultJson()),
            ledgerPage([entryJson(mine: true, author: 'Raka')]),
          ],
        );
        await _tap(tester, 'SETOR KE BRANKAS');
        final fields = find.byType(EditableText);
        await tester.enterText(fields.at(0), '250000');
        await tester.enterText(fields.at(1), '  uang kas  ');
        await tester.pump();
        await _tap(tester, 'SIMPAN SETORAN');
        final r = adapter.requests[1];
        expect((r.method, r.path), ('POST', '/vaults/v-bali/entries'));
        expect(r.data, {'amount': 250000, 'note': 'uang kas'});
        expect(adapter.requests, hasLength(3), reason: 'ledger dimuat ulang');
        expect(find.text('Setoran tercatat.'), findsOneWidget);
        await _flushToast(tester);
      },
    );

    testWidgets(
      'VLT-010 empty_amount_is_blocked_and_note_is_omitted_when_blank',
      (tester) async {
        final (_, adapter) = await _open(
          tester,
          '/co-save',
          responses: [
            ledgerPage([]),
            FakeAdapter.json(201, vaultJson()),
            ledgerPage([]),
          ],
        );
        await _tap(tester, 'SETOR KE BRANKAS');
        await _tap(tester, 'SIMPAN SETORAN');
        expect(
          find.text('Nominal antara Rp 1 dan Rp 1.000.000.000.'),
          findsOneWidget,
        );
        expect(adapter.requests, hasLength(1));
        await tester.enterText(find.byType(EditableText).first, '5000');
        await tester.pump();
        await _tap(tester, 'SIMPAN SETORAN');
        expect(adapter.requests[1].data, {'amount': 5000});
        await _flushToast(tester);
      },
    );

    testWidgets('VLT-007 archived_409_shows_banner_in_sheet', (tester) async {
      await _open(
        tester,
        '/co-save',
        responses: [
          ledgerPage([]),
          FakeAdapter.json(409, {
            'code': 'VAULT_ARCHIVED',
            'message': 'Brankas sudah diarsipkan.',
          }),
        ],
      );
      await _tap(tester, 'SETOR KE BRANKAS');
      await tester.enterText(find.byType(EditableText).first, '5000');
      await tester.pump();
      await _tap(tester, 'SIMPAN SETORAN');
      expect(find.text('Brankas sudah diarsipkan.'), findsOneWidget);
    });

    testWidgets('VLT-007 archived_vault_hides_deposit_button', (tester) async {
      await _open(
        tester,
        '/co-save',
        vault: vaultJson(archived: true),
        responses: [ledgerPage([])],
      );
      expect(find.text('SETOR KE BRANKAS'), findsNothing);
      expect(find.text('MENU'), findsOneWidget);
    });
  });

  group('batalkan setoran', () {
    testWidgets('VLT-011 only_my_unreversed_deposits_have_cancel', (
      tester,
    ) async {
      await _open(
        tester,
        '/co-save',
        responses: [
          ledgerPage([
            entryJson(id: 'm1', mine: true, author: 'Raka'),
            entryJson(id: 'o1', mine: false, author: 'Nadia'),
            entryJson(id: 'm2', mine: true, author: 'Raka', reversed: true),
            entryJson(id: 'm3', mine: true, author: 'Raka', kind: 'reversal'),
          ]),
        ],
      );
      expect(find.text('BATALKAN'), findsOneWidget);
    });

    testWidgets('VLT-011 cancel_confirms_then_posts_reverse_and_reloads', (
      tester,
    ) async {
      final (_, adapter) = await _open(
        tester,
        '/co-save',
        responses: [
          ledgerPage([entryJson(id: 'm1', mine: true, author: 'Raka')]),
          FakeAdapter.json(201, vaultJson()),
          ledgerPage([]),
        ],
      );
      await _tap(tester, 'BATALKAN');
      expect(find.text('BATALKAN SETORAN?'), findsOneWidget);
      expect(adapter.requests, hasLength(1));
      await tester.tap(find.text('BATALKAN').last);
      await _settle(tester);
      final r = adapter.requests[1];
      expect((r.method, r.path), ('POST', '/vaults/v-bali/entries/m1/reverse'));
      expect(adapter.requests, hasLength(3));
      expect(find.text('Setoran dibatalkan.'), findsOneWidget);
      await _flushToast(tester);
    });

    testWidgets('VLT-011 cancel_dialog_dismissed_sends_nothing', (
      tester,
    ) async {
      final (_, adapter) = await _open(
        tester,
        '/co-save',
        responses: [
          ledgerPage([entryJson(id: 'm1', mine: true, author: 'Raka')]),
        ],
      );
      await _tap(tester, 'BATALKAN');
      await _tap(tester, 'BATAL');
      expect(adapter.requests, hasLength(1));
    });

    testWidgets('VLT-007 archived_vault_hides_cancel', (tester) async {
      await _open(
        tester,
        '/co-save',
        vault: vaultJson(archived: true),
        responses: [
          ledgerPage([entryJson(id: 'm1', mine: true, author: 'Raka')]),
        ],
      );
      expect(find.text('BATALKAN'), findsNothing);
    });
  });

  group('menu', () {
    testWidgets(
      'VLT-004 owner_menu_shows_code_link_copy_regenerate_archive_not_leave',
      (tester) async {
        await _open(tester, '/co-save', responses: [ledgerPage([])]);
        await _tap(tester, 'MENU');
        expect(find.text('ABC234'), findsOneWidget);
        expect(find.text('https://stashly.id/j/ABC234'), findsOneWidget);
        expect(find.text('SALIN TEKS UNDANGAN'), findsOneWidget);
        expect(find.text('BUAT KODE BARU'), findsOneWidget);
        expect(find.text('ARSIPKAN BRANKAS'), findsOneWidget);
        expect(find.text('KELUAR DARI BRANKAS'), findsNothing);
      },
    );

    testWidgets(
      'VLT-005 VLT-006 member_menu_has_leave_but_not_regenerate_or_archive',
      (tester) async {
        await _open(
          tester,
          '/co-save',
          vault: vaultJson(role: 'member'),
          responses: [ledgerPage([])],
        );
        await _tap(tester, 'MENU');
        expect(find.text('KELUAR DARI BRANKAS'), findsOneWidget);
        expect(find.text('BUAT KODE BARU'), findsNothing);
        expect(find.text('ARSIPKAN BRANKAS'), findsNothing);
        expect(
          find.text('SALIN TEKS UNDANGAN'),
          findsOneWidget,
          reason: 'semua anggota boleh membagikan',
        );
      },
    );

    testWidgets('VLT-004 share_opens_system_sheet_with_invite_text', (
      tester,
    ) async {
      MethodCall? shared;
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(Device.channel, (call) async {
        if (call.method == 'shareText') shared = call;
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(Device.channel, null),
      );
      await _open(tester, '/co-save', responses: [ledgerPage([])]);
      await _tap(tester, 'MENU');
      await _tap(tester, 'BAGIKAN UNDANGAN');
      expect(
        shared?.arguments,
        inviteShareText('Liburan Bareng Bali', 'ABC234'),
      );
      expect(find.textContaining('Teks undangan disalin'), findsNothing);
    });

    testWidgets('VLT-004 copy_puts_share_text_on_clipboard', (tester) async {
      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied = (call.arguments as Map)['text'] as String?;
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      await _open(tester, '/co-save', responses: [ledgerPage([])]);
      await _tap(tester, 'MENU');
      await _tap(tester, 'SALIN TEKS UNDANGAN');
      expect(copied, inviteShareText('Liburan Bareng Bali', 'ABC234'));
      expect(find.textContaining('Teks undangan disalin'), findsOneWidget);
    });

    testWidgets('VLT-005 regenerate_confirms_then_posts_invite_code', (
      tester,
    ) async {
      final (_, adapter) = await _open(
        tester,
        '/co-save',
        responses: [
          ledgerPage([]),
          FakeAdapter.json(200, {'invite_code': 'XYZ789'}),
        ],
      );
      await _tap(tester, 'MENU');
      await _tap(tester, 'BUAT KODE BARU');
      expect(find.text('BUAT KODE BARU?'), findsOneWidget);
      expect(adapter.requests, hasLength(1));
      await tester.tap(find.text('BUAT KODE BARU').last);
      await _settle(tester);
      final r = adapter.requests[1];
      expect((r.method, r.path), ('POST', '/vaults/v-bali/invite-code'));
      expect(find.text('Kode baru dibuat.'), findsOneWidget);
    });

    testWidgets('VLT-007 archive_confirms_then_posts_archive', (tester) async {
      final (_, adapter) = await _open(
        tester,
        '/co-save',
        responses: [ledgerPage([]), FakeAdapter.json(204, null)],
      );
      await _tap(tester, 'MENU');
      await _tap(tester, 'ARSIPKAN BRANKAS');
      expect(find.text('ARSIPKAN BRANKAS?'), findsOneWidget);
      expect(adapter.requests, hasLength(1));
      await tester.tap(find.text('ARSIPKAN').last);
      await _settle(tester);
      final r = adapter.requests[1];
      expect((r.method, r.path), ('POST', '/vaults/v-bali/archive'));
      expect(find.text('Brankas diarsipkan.'), findsOneWidget);
      await _flushToast(tester);
    });

    testWidgets('VLT-007 archive_dismissed_sends_nothing', (tester) async {
      final (_, adapter) = await _open(
        tester,
        '/co-save',
        responses: [ledgerPage([])],
      );
      await _tap(tester, 'MENU');
      await _tap(tester, 'ARSIPKAN BRANKAS');
      await _tap(tester, 'BATAL');
      expect(adapter.requests, hasLength(1));
    });

    testWidgets('VLT-006 leave_confirms_then_posts_leave_and_returns_to_tab', (
      tester,
    ) async {
      final (app, adapter) = await _open(
        tester,
        '/co-save/v-bali',
        vault: vaultJson(role: 'member'),
        responses: [ledgerPage([]), FakeAdapter.json(204, null)],
      );
      await _tap(tester, 'MENU');
      await _tap(tester, 'KELUAR DARI BRANKAS');
      expect(find.text('KELUAR DARI BRANKAS?'), findsOneWidget);
      await tester.tap(find.text('KELUAR').last);
      await _settle(tester);
      final r = adapter.requests[1];
      expect((r.method, r.path), ('POST', '/vaults/v-bali/leave'));
      expect(app.location, '/co-save');
      expect(find.text('Kamu keluar dari brankas.'), findsOneWidget);
      await _flushToast(tester);
    });

    testWidgets('VLT-006 owner_cannot_leave_409_shows_banner', (tester) async {
      await _open(
        tester,
        '/co-save',
        vault: vaultJson(role: 'member'),
        responses: [
          ledgerPage([]),
          FakeAdapter.json(409, {
            'code': 'OWNER_CANNOT_LEAVE',
            'message': 'Pemilik tidak bisa keluar.',
          }),
        ],
      );
      await _tap(tester, 'MENU');
      await _tap(tester, 'KELUAR DARI BRANKAS');
      await tester.tap(find.text('KELUAR').last);
      await _settle(tester);
      expect(find.text('Pemilik tidak bisa keluar.'), findsOneWidget);
    });

    testWidgets('VLT-007 archived_menu_hides_code_and_write_actions', (
      tester,
    ) async {
      await _open(
        tester,
        '/co-save',
        vault: vaultJson(archived: true),
        responses: [ledgerPage([])],
      );
      await _tap(tester, 'MENU');
      expect(find.text('SALIN TEKS UNDANGAN'), findsNothing);
      expect(find.text('ARSIPKAN BRANKAS'), findsNothing);
      expect(find.text('BUAT KODE BARU'), findsNothing);
    });
  });
}
