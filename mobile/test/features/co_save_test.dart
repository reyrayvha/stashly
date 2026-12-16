import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:stashly/api/stashly_api.dart';
import 'package:stashly/core/api_providers.dart';
import 'package:stashly/core/failure.dart';
import 'package:stashly/core/format/date.dart';
import 'package:stashly/core/format/rupiah.dart';
import 'package:stashly/features/co_save/vault_detail_view.dart';
import 'package:stashly/features/co_save/vault_providers.dart';
import 'package:stashly/ui/accent_shape.dart';
import 'package:stashly/ui/bau_avatar.dart';
import 'package:stashly/ui/bau_banner.dart';
import 'package:stashly/ui/ledger_row.dart';
import 'package:stashly/ui/tokens.dart';

import '../support/app_harness.dart';
import '../support/fake_adapter.dart';
import '../support/fake_auth.dart';
import '../support/fixtures.dart';

Future<(AppHarness, FakeAdapter)> _open(
  WidgetTester tester,
  String path, {
  List<Map<String, Object?>>? vaults,
  Map<String, Map<String, Object?>>? details,
  Object? vaultsError,
  List<Object> entries = const [],
}) async {
  final fake = fakeApi([...entries]);
  final list = vaults ?? [vaultJson()];
  final app = await AppHarness.start(
    tester,
    FakeAuthRepository(initial: FakeAuthRepository.demo),
    overrides: <Override>[
      apiProvider.overrideWithValue(fake.api),
      vaultsProvider.overrideWith((ref) async {
        if (vaultsError != null) throw vaultsError;
        return [for (final v in list) VaultSummary.fromJson(v)];
      }),
      vaultProvider.overrideWith((ref, id) async {
        final j =
            (details ?? {for (final v in list) v['id']! as String: v})[id];
        if (j == null) throw const NotFoundFailure('Tidak ditemukan.');
        return VaultDetail.fromJson(j);
      }),
    ],
  );
  app.router.go(path);
  await tester.pumpAndSettle();
  // Permintaan ledger dimulai setelah detail tampil; beri waktu selesai (timer Dio).
  await tester.pump(const Duration(milliseconds: 50));
  await tester.pumpAndSettle();
  return (app, fake.adapter);
}

void main() {
  test('VLT-024 compact_rupiah_matches_examples_and_rounds_down', () {
    expect(formatCompactRupiah(1650000), '1,65jt');
    expect(formatCompactRupiah(1800000), '1,80jt');
    expect(formatCompactRupiah(850000), '850rb');
    expect(formatCompactRupiah(2000000), '2,00jt');
    expect(
      formatCompactRupiah(1999999),
      '1,99jt',
      reason: 'dibulatkan ke bawah',
    );
    expect(formatCompactRupiah(999999), '999rb');
    expect(formatCompactRupiah(1000), '1rb');
    expect(formatCompactRupiah(999), '999');
    expect(formatCompactRupiah(0), '0');
    expect(formatCompactRupiah(1250000000), '1,25M');
    expect(formatCompactRupiah(-850000), '-850rb');
  });

  test('VLT-022 segments_are_proportional_to_contribution_over_target_with_remainder', () {
    final segs = contributionSegments(vaultDetail());
    expect(segs.map((s) => s.$2).toList(), [
      1650000,
      1800000,
      1650000,
      1500000,
      3400000,
    ]);
    expect(segs.last.$1, BauColors.paper, reason: 'sisa bar kosong');
    expect(segs.first.$1, BauColors.cobalt);
    expect(segs[1].$1, BauColors.signalRed);
    expect(segs[2].$1, BauColors.cadmium);
    expect(segs[3].$1, BauColors.ink);
  });

  test('VLT-022 zero_and_negative_members_skipped_others_grey_no_remainder_when_full', () {
    final d = vaultDetail(
      vaultJson(
        total: 10000000,
        target: 10000000,
        percent: 100,
        others: 2000000,
        members: [
          vaultMember('A', 8000000, 'blue', 'circle', role: 'owner'),
          vaultMember('B', 0, 'red', 'square'),
          vaultMember('C', -500000, 'yellow', 'triangle'),
        ],
      ),
    );
    final segs = contributionSegments(d);
    expect(segs.map((s) => s.$2).toList(), [8000000, 2000000]);
    expect(segs.last.$1, BauColors.outlineVariant);
  });

  testWidgets('VLT-008 empty_tab_shows_empty_state', (tester) async {
    await _open(tester, '/co-save', vaults: []);
    expect(find.text('BELUM ADA BRANKAS BARENG'), findsOneWidget);
  });

  testWidgets(
    'VLT-020 VLT-022 VLT-024 single_vault_shows_detail_inline_matching_mockup',
    (tester) async {
      final (_, adapter) = await _open(
        tester,
        '/co-save',
        entries: [
          ledgerPage([
            entryJson(
              id: 'e1',
              author: 'Nadia',
              amount: 300000,
              at: DateTime(2026, 12, 12, 19, 40),
            ),
            entryJson(
              id: 'e2',
              author: 'Raka',
              amount: 250000,
              at: DateTime(2026, 12, 11, 9, 15),
            ),
            entryJson(
              id: 'e3',
              author: 'Bima',
              amount: 400000,
              at: DateTime(2026, 12, 10, 21, 5),
            ),
          ]),
        ],
      );
      expect(find.text('TABUNGAN BARENG'), findsOneWidget);
      expect(find.text('66%'), findsOneWidget);
      expect(find.text('LIBURAN BARENG BALI'), findsOneWidget);
      expect(find.text('Rp 6.600.000'), findsOneWidget);
      expect(
        find.text('Target Kolektif: Rp 10.000.000 • Berangkat 14 Feb'),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel(RegExp('Progres kolektif 66')),
        findsOneWidget,
      );
      expect(find.text('ANGGOTA (4)'), findsOneWidget);
      for (final t in [
        'RAKA',
        'NADIA',
        'BIMA',
        'SITI',
        '1,65jt',
        '1,80jt',
        '1,50jt',
      ]) {
        expect(find.text(t), findsWidgets, reason: t);
      }
      expect(find.text('CATATAN SETORAN TRANSPARAN'), findsOneWidget);
      expect(find.textContaining('12 Des 2026 • 19:40'), findsOneWidget);
      expect(find.textContaining('11 Des 2026 • 09:15'), findsOneWidget);
      expect(find.textContaining('Rp 300.000'), findsWidgets);
      expect(adapter.requests.single.path, '/vaults/v-bali/entries');
    },
  );

  testWidgets('VLT-023 member_tile_announces_owner_and_amount', (tester) async {
    await _open(tester, '/co-save', entries: [ledgerPage([])]);
    expect(
      find.bySemanticsLabel('Raka, pemilik, 1650000 rupiah'),
      findsOneWidget,
    );
    expect(find.bySemanticsLabel('Nadia, 1800000 rupiah'), findsOneWidget);
  });

  testWidgets('VLT-012 deleted_author_shows_anggota_terhapus', (tester) async {
    await _open(
      tester,
      '/co-save',
      entries: [
        ledgerPage([entryJson(author: null)]),
      ],
    );
    expect(find.textContaining('Anggota terhapus'), findsWidgets);
  });

  testWidgets('VLT-012 empty_ledger_shows_text', (tester) async {
    await _open(tester, '/co-save', entries: [ledgerPage([])]);
    expect(find.text('Belum ada setoran.'), findsOneWidget);
  });

  testWidgets('VLT-021 others_contribution_is_listed_when_positive', (
    tester,
  ) async {
    await _open(
      tester,
      '/co-save',
      vaults: [vaultJson(others: 500000)],
      entries: [ledgerPage([])],
    );
    expect(
      find.text('Mantan anggota dan akun terhapus: Rp 500.000'),
      findsOneWidget,
    );
  });

  testWidgets('VLT-012 ledger_paginates_with_cursor_and_appends', (
    tester,
  ) async {
    final (_, adapter) = await _open(
      tester,
      '/co-save',
      entries: [
        ledgerPage([entryJson(id: 'e1', author: 'Nadia')], next: 'CUR1'),
        ledgerPage([entryJson(id: 'e2', author: 'Raka', amount: 250000)]),
      ],
    );
    await tester.scrollUntilVisible(find.text('MUAT LAGI'), 300);
    await tester.tap(find.text('MUAT LAGI'));
    await tester.pumpAndSettle();
    expect(adapter.requests.last.queryParameters['cursor'], 'CUR1');
    expect(find.textContaining('Nadia'), findsWidgets);
    expect(find.textContaining('Raka'), findsWidgets);
    expect(find.text('MUAT LAGI'), findsNothing);
  });

  testWidgets('VLT-007 archived_vault_shows_readonly_banner', (tester) async {
    await _open(
      tester,
      '/co-save',
      vaults: [vaultJson(archived: true)],
      entries: [ledgerPage([])],
    );
    expect(find.text('Brankas ini sudah diarsipkan.'), findsOneWidget);
  });

  testWidgets('VLT-008 multiple_vaults_show_list_and_tap_opens_detail_route', (
    tester,
  ) async {
    final (app, _) = await _open(
      tester,
      '/co-save',
      vaults: [
        vaultJson(),
        vaultJson(
          id: 'v-kado',
          name: 'Kado Teman',
          total: 500000,
          target: 2000000,
          percent: 25,
        ),
      ],
      entries: [ledgerPage([])],
    );
    expect(find.text('BRANKAS BARENG'), findsOneWidget);
    expect(find.text('2 BRANKAS'), findsOneWidget);
    expect(find.text('KADO TEMAN'), findsOneWidget);
    expect(find.text('25%'), findsOneWidget);
    await tester.tap(find.text('KADO TEMAN'));
    await tester.pumpAndSettle();
    expect(app.location, '/co-save/v-kado');
    expect(find.text('TABUNGAN BARENG'), findsOneWidget);
    expect(find.text('Rp 500.000'), findsOneWidget);
  });

  testWidgets('VLT-008 detail_of_unknown_vault_shows_not_found', (
    tester,
  ) async {
    await _open(tester, '/co-save/hilang');
    expect(find.text('BRANKAS TIDAK DITEMUKAN'), findsOneWidget);
  });

  testWidgets('co_save_list_error_shows_banner_and_retry_reloads', (
    tester,
  ) async {
    var n = 0;
    final fake = fakeApi([ledgerPage([])]);
    final app = await AppHarness.start(
      tester,
      FakeAuthRepository(initial: FakeAuthRepository.demo),
      overrides: <Override>[
        apiProvider.overrideWithValue(fake.api),
        vaultsProvider.overrideWith((ref) async {
          n++;
          if (n == 1) throw const NetworkFailure();
          return [VaultSummary.fromJson(vaultJson())];
        }),
        vaultProvider.overrideWith(
          (ref, id) async => VaultDetail.fromJson(vaultJson()),
        ),
      ],
    );
    app.router.go('/co-save');
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.byType(BauBanner), findsOneWidget);
    await tester.tap(find.text('COBA LAGI'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pumpAndSettle();
    expect(n, 2);
    expect(find.text('LIBURAN BARENG BALI'), findsOneWidget);
  });

  testWidgets('VLT-020 patungan_button_opens_family_plan', (tester) async {
    final (app, _) = await _open(tester, '/co-save', entries: [ledgerPage([])]);
    await tester.ensureVisible(find.text('PATUNGAN'));
    await tester.pump();
    await tester.tap(find.text('PATUNGAN'));
    await tester.pump();
    expect(app.location, '/family-plan');
    await tester.pumpAndSettle(const Duration(seconds: 1));
  });

  test('formatDateTime_pads_and_formats', () {
    expect(
      formatDateTime(DateTime(2026, 12, 1, 7, 5)),
      startsWith('1 Des 2026 • 07:05'),
    );
  });

  testWidgets(
    'VLT-012 ledger_marker_uses_member_accent_and_is_neutral_when_unknown',
    (tester) async {
      await _open(
        tester,
        '/co-save',
        entries: [
          ledgerPage([
            entryJson(id: 'e1', author: 'Nadia'),
            entryJson(id: 'e2', author: 'Orang Lain'),
          ]),
        ],
      );
      final rows = find.byType(LedgerRow);
      expect(rows, findsNWidgets(2));
      AccentShape? marker(int i) {
        final w = tester.widget<LedgerRow>(rows.at(i)).leading;
        return w is AccentShape ? w : null;
      }

      expect(marker(0)?.accent, AvatarAccent.red);
      expect(marker(0)?.shape, AvatarShape.square);
      expect(
        marker(1),
        isNull,
        reason: 'penyetor tak dikenal = penanda netral',
      );
    },
  );

  testWidgets('VLT-020 menu_link_opens_vault_menu', (tester) async {
    await _open(tester, '/co-save', entries: [ledgerPage([])]);
    final link = find.text('MENU');
    await tester.ensureVisible(link);
    await tester.pump();
    expect(
      tester
          .getSize(
            find
                .ancestor(of: link, matching: find.byType(GestureDetector))
                .first,
          )
          .height,
      greaterThanOrEqualTo(48),
    );
    await tester.tap(link);
    await tester.pumpAndSettle();
    expect(find.text('BRANKAS'), findsOneWidget);
  });
}
