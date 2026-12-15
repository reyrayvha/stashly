import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:stashly/core/api_providers.dart';
import 'package:stashly/features/goals/goals_providers.dart';
import 'package:stashly/ui/bau_banner.dart';
import 'package:stashly/ui/ledger_row.dart';

import '../support/app_harness.dart';
import '../support/fake_adapter.dart';
import '../support/fake_auth.dart';
import '../support/fixtures.dart';

const _gid = '01900000-0000-7000-8000-0000000000a1'; // Laptop Baru

Map<String, Object?> _entry(
  String id,
  String kind,
  int amount, {
  String? note,
  bool reversed = false,
  bool mine = true,
  String? reverses,
}) => {
  'id': id,
  'kind': kind,
  'amount': amount,
  'note': note,
  'occurred_at': '2026-12-14T05:00:00Z',
  'reversed': reversed,
  'reverses_id': reverses,
  'author_name': null,
  'is_mine': mine,
};

ResponseBody _page(List<Map<String, Object?>> items, {String? next}) =>
    FakeAdapter.json(200, {'items': items, 'next_cursor': next});

Future<(AppHarness, FakeAdapter, List<int>)> _open(
  WidgetTester tester,
  String path,
  List<Object> responses,
) async {
  final fake = fakeApi([...responses]);
  final loads = <int>[];
  final app = await AppHarness.start(
    tester,
    FakeAuthRepository(initial: FakeAuthRepository.demo),
    overrides: <Override>[
      apiProvider.overrideWithValue(fake.api),
      goalsProvider.overrideWith((ref) async {
        loads.add(loads.length + 1);
        return referenceGoals();
      }),
    ],
  );
  app.router.go('/goals');
  await tester.pumpAndSettle();
  app.router.push(path);
  await tester.pumpAndSettle();
  return (app, fake.adapter, loads);
}

Future<void> _flushToast(WidgetTester tester) =>
    tester.pump(const Duration(seconds: 5));

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.tap(f);
  await tester.pumpAndSettle();
}

void main() {
  group('LedgerRow', () {
    Future<void> pump(WidgetTester t, Widget w) => t.pumpWidget(
      Directionality(textDirection: TextDirection.ltr, child: w),
    );

    testWidgets('GOAL-012 reverse_button_is_drawn_tappable_and_labelled', (
      tester,
    ) async {
      var taps = 0;
      await pump(
        tester,
        LedgerRow(
          kind: LedgerKind.deposit,
          amount: 300000,
          who: 'Kamu',
          dateLabel: '14 Des 2026',
          onReverse: () => taps++,
        ),
      );
      expect(find.text('BATALKAN'), findsOneWidget);
      await tester.tap(find.text('BATALKAN'));
      expect(taps, 1);
      expect(
        find.bySemanticsLabel('Batalkan setoran 300000 rupiah'),
        findsOneWidget,
      );
    });

    testWidgets('GOAL-013 no_reverse_button_when_reversed_or_not_allowed', (
      tester,
    ) async {
      await pump(
        tester,
        LedgerRow(
          kind: LedgerKind.deposit,
          amount: 1,
          who: 'Kamu',
          dateLabel: 'x',
          reversed: true,
          onReverse: () {},
        ),
      );
      expect(find.text('BATALKAN'), findsNothing);
      expect(find.text('DIBATALKAN'), findsOneWidget);
      await pump(
        tester,
        const LedgerRow(
          kind: LedgerKind.deposit,
          amount: 1,
          who: 'Kamu',
          dateLabel: 'x',
          note: 'gaji',
        ),
      );
      expect(find.text('BATALKAN'), findsNothing);
      expect(find.text('gaji'), findsOneWidget);
    });
  });

  testWidgets(
    'GOAL-013 history_lists_entries_newest_first_marks_reversed_and_hides_actions_when_not_allowed',
    (tester) async {
      await _open(tester, '/goals/$_gid', [
        _page([
          _entry('e4', 'deposit', 300000, note: 'bonus'),
          _entry('e3', 'reversal', 50000, reverses: 'e2'),
          _entry('e2', 'deposit', 50000, reversed: true),
          _entry('e1', 'withdrawal', 20000, mine: false),
        ]),
      ]);
      expect(find.text('RIWAYAT'), findsOneWidget);
      expect(find.text('+Rp 300.000'), findsOneWidget);
      expect(find.text('-Rp 20.000'), findsOneWidget);
      expect(find.text('bonus'), findsOneWidget);
      expect(find.text('DIBATALKAN'), findsOneWidget);
      expect(
        find.text('BATALKAN'),
        findsOneWidget,
        reason: 'hanya e4; e3 reversal, e2 sudah dibatalkan, e1 bukan milik sendiri',
      );
    },
  );

  testWidgets('GOAL-013 empty_history_shows_empty_state', (tester) async {
    await _open(tester, '/goals/$_gid', [_page([])]);
    expect(find.text('BELUM ADA SETORAN'), findsOneWidget);
  });

  testWidgets('GOAL-013 load_more_follows_cursor_and_hides_button_at_end', (
    tester,
  ) async {
    final (_, adapter, _) = await _open(tester, '/goals/$_gid', [
      _page([_entry('e2', 'deposit', 200000)], next: 'c2'),
      _page([_entry('e1', 'deposit', 100000)]),
    ]);
    expect(find.text('+Rp 100.000'), findsNothing);
    await _tap(tester, find.text('MUAT LAGI'));
    expect(adapter.requests.last.queryParameters['cursor'], 'c2');
    expect(find.text('+Rp 200.000'), findsOneWidget);
    expect(find.text('+Rp 100.000'), findsOneWidget);
    expect(find.text('MUAT LAGI'), findsNothing);
  });

  testWidgets('GOAL-013 load_more_failure_keeps_rows_and_allows_retry', (
    tester,
  ) async {
    await _open(tester, '/goals/$_gid', [
      _page([_entry('e2', 'deposit', 200000)], next: 'c2'),
      (RequestOptions o) => DioException(
        requestOptions: o,
        type: DioExceptionType.connectionError,
      ),
      _page([_entry('e1', 'deposit', 100000)]),
    ]);
    await _tap(tester, find.text('MUAT LAGI'));
    expect(find.textContaining('internet'), findsOneWidget);
    expect(find.text('+Rp 200.000'), findsOneWidget);
    await _tap(tester, find.text('MUAT LAGI'));
    expect(find.text('+Rp 100.000'), findsOneWidget);
    expect(find.textContaining('internet'), findsNothing);
  });

  testWidgets('GOAL-012 reverse_asks_confirmation_posts_and_refreshes', (
    tester,
  ) async {
    final (_, adapter, loads) = await _open(tester, '/goals/$_gid', [
      _page([_entry('e4', 'deposit', 300000)]),
      FakeAdapter.json(201, referenceGoalJson(0)),
      _page([
        _entry('e5', 'reversal', 300000, reverses: 'e4'),
        _entry('e4', 'deposit', 300000, reversed: true),
      ]),
    ]);
    await _tap(tester, find.text('BATALKAN'));
    expect(find.text('BATALKAN SETORAN?'), findsOneWidget);
    expect(
      adapter.requests,
      hasLength(1),
      reason: 'belum dikirim sebelum konfirmasi',
    );
    await _tap(tester, find.text('BATALKAN').last);
    final r = adapter.requests[1];
    expect((r.method, r.path), ('POST', '/goals/$_gid/entries/e4/reverse'));
    expect(adapter.requests, hasLength(3), reason: 'riwayat dimuat ulang');
    expect(find.text('DIBATALKAN'), findsOneWidget);
    expect(find.text('Dibatalkan.'), findsOneWidget);
    expect(
      loads.length,
      greaterThan(1),
      reason: 'saldo di daftar dimuat ulang',
    );
    await _flushToast(tester);
  });

  testWidgets('GOAL-012 cancelling_the_confirmation_sends_nothing', (
    tester,
  ) async {
    final (_, adapter, _) = await _open(tester, '/goals/$_gid', [
      _page([_entry('e4', 'deposit', 300000)]),
    ]);
    await _tap(tester, find.text('BATALKAN'));
    await _tap(tester, find.text('BATAL'));
    expect(adapter.requests, hasLength(1));
  });

  testWidgets(
    'GOAL-012 already_reversed_409_shows_server_message_and_refreshes',
    (tester) async {
      final (_, adapter, _) = await _open(tester, '/goals/$_gid', [
        _page([_entry('e4', 'deposit', 300000)]),
        FakeAdapter.json(409, {
          'code': 'ALREADY_REVERSED',
          'message': 'Entri ini sudah dibatalkan.',
        }),
        _page([_entry('e4', 'deposit', 300000, reversed: true)]),
      ]);
      await _tap(tester, find.text('BATALKAN'));
      await _tap(tester, find.text('BATALKAN').last);
      expect(find.text('Entri ini sudah dibatalkan.'), findsOneWidget);
      expect(adapter.requests, hasLength(3));
      expect(find.text('DIBATALKAN'), findsOneWidget);
      await _flushToast(tester);
    },
  );

  testWidgets('GOAL-005 archive_confirms_posts_and_returns_to_list', (
    tester,
  ) async {
    final (app, adapter, _) = await _open(tester, '/goals/$_gid', [
      _page([]),
      FakeAdapter.json(204, null),
    ]);
    await _tap(tester, find.text('ARSIPKAN'));
    expect(find.text('ARSIPKAN TARGET?'), findsOneWidget);
    await _tap(tester, find.text('ARSIPKAN').last);
    final r = adapter.requests.last;
    expect((r.method, r.path), ('POST', '/goals/$_gid/archive'));
    expect(app.location, '/goals');
    expect(find.text('Target diarsipkan.'), findsOneWidget);
    await _flushToast(tester);
  });

  testWidgets('GOAL-005 archive_cancel_and_failure_keep_the_screen', (
    tester,
  ) async {
    final (app, adapter, _) = await _open(tester, '/goals/$_gid', [
      _page([]),
      FakeAdapter.json(404, {
        'code': 'NOT_FOUND',
        'message': 'Target tidak ditemukan.',
      }),
    ]);
    await _tap(tester, find.text('ARSIPKAN'));
    await _tap(tester, find.text('BATAL'));
    expect(adapter.requests, hasLength(1));
    await _tap(tester, find.text('ARSIPKAN'));
    await _tap(tester, find.text('ARSIPKAN').last);
    expect(app.location, '/goals/$_gid');
    expect(find.text('Target tidak ditemukan.'), findsOneWidget);
    await _flushToast(tester);
  });

  testWidgets('goal_detail_unknown_goal_shows_not_found', (tester) async {
    await _open(tester, '/goals/tidak-ada', []);
    expect(find.text('TARGET TIDAK DITEMUKAN'), findsOneWidget);
    expect(find.text('RIWAYAT'), findsNothing);
  });

  testWidgets('goal_detail_edit_button_opens_edit_form', (tester) async {
    final (app, _, _) = await _open(tester, '/goals/$_gid', [_page([])]);
    await _tap(tester, find.text('UBAH'));
    expect(app.location, '/goals/$_gid/edit');
  });

  group('sheet Setor/Tarik', () {
    Future<void> openFromCard(WidgetTester tester) async {
      await tester.tap(find.text('+ SETOR').first);
      await tester.pumpAndSettle();
    }

    testWidgets(
      'GOAL-010 deposit_sends_int_amount_and_trimmed_note_then_refreshes_and_toasts',
      (tester) async {
        final (_, adapter, loads) = await _open(tester, '/goals', [
          FakeAdapter.json(201, referenceGoalJson(0)),
        ]);
        await openFromCard(tester);
        final fields = find.byType(EditableText);
        await tester.enterText(fields.at(0), '250000');
        await tester.enterText(fields.at(1), '  gaji  ');
        await tester.pump();
        expect(find.text('250.000'), findsOneWidget);
        await _tap(tester, find.text('SIMPAN SETORAN'));
        final r = adapter.requests.single;
        expect((r.method, r.path), ('POST', '/goals/$_gid/entries'));
        expect(r.data, {'kind': 'deposit', 'amount': 250000, 'note': 'gaji'});
        expect(
          find.text('SIMPAN SETORAN'),
          findsNothing,
          reason: 'sheet tertutup',
        );
        expect(find.text('Setoran tercatat.'), findsOneWidget);
        expect(loads.length, greaterThan(1));
        await _flushToast(tester);
      },
    );

    testWidgets('GOAL-010 blank_note_is_not_sent', (tester) async {
      final (_, adapter, _) = await _open(tester, '/goals', [
        FakeAdapter.json(201, referenceGoalJson(0)),
      ]);
      await openFromCard(tester);
      await tester.enterText(find.byType(EditableText).at(0), '1000');
      await tester.pump();
      await _tap(tester, find.text('SIMPAN SETORAN'));
      expect(adapter.requests.single.data, {'kind': 'deposit', 'amount': 1000});
      await _flushToast(tester);
    });

    testWidgets('GOAL-010 empty_or_zero_amount_is_rejected_without_request', (
      tester,
    ) async {
      final (_, adapter, _) = await _open(tester, '/goals', []);
      await openFromCard(tester);
      await _tap(tester, find.text('SIMPAN SETORAN'));
      expect(
        find.text('Nominal antara Rp 1 dan Rp 1.000.000.000.'),
        findsOneWidget,
      );
      await tester.enterText(find.byType(EditableText).at(0), '0');
      await _tap(tester, find.text('SIMPAN SETORAN'));
      expect(
        find.text('Nominal antara Rp 1 dan Rp 1.000.000.000.'),
        findsOneWidget,
      );
      expect(adapter.requests, isEmpty);
    });

    testWidgets('GOAL-011 withdrawal_toggle_sends_kind_withdrawal', (
      tester,
    ) async {
      final (_, adapter, _) = await _open(tester, '/goals', [
        FakeAdapter.json(201, referenceGoalJson(0)),
      ]);
      await openFromCard(tester);
      await tester.tap(find.text('TARIK'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(EditableText).at(0), '5000');
      await tester.pump();
      await _tap(tester, find.text('SIMPAN PENARIKAN'));
      expect(adapter.requests.single.data['kind'], 'withdrawal');
      expect(find.text('Penarikan tercatat.'), findsOneWidget);
      await _flushToast(tester);
    });

    testWidgets(
      'GOAL-011 insufficient_saved_422_is_shown_under_amount_and_sheet_stays_open',
      (tester) async {
        await _open(tester, '/goals', [
          FakeAdapter.json(422, {
            'code': 'INSUFFICIENT_SAVED',
            'message': 'Penarikan melebihi saldo target.',
          }),
        ]);
        await openFromCard(tester);
        await tester.tap(find.text('TARIK'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(EditableText).at(0), '99999999');
        await tester.pump();
        await _tap(tester, find.text('SIMPAN PENARIKAN'));
        expect(find.text('Penarikan melebihi saldo target.'), findsOneWidget);
        expect(
          find.byType(BauBanner),
          findsNothing,
          reason: 'menempel di field, bukan banner',
        );
        expect(find.text('SIMPAN PENARIKAN'), findsOneWidget);
        expect(find.text('Penarikan tercatat.'), findsNothing);
      },
    );

    testWidgets('GOAL-010 archived_409_shows_banner_with_server_message', (
      tester,
    ) async {
      await _open(tester, '/goals', [
        FakeAdapter.json(409, {
          'code': 'GOAL_ARCHIVED',
          'message': 'Target ini sudah diarsipkan.',
        }),
      ]);
      await openFromCard(tester);
      await tester.enterText(find.byType(EditableText).at(0), '1000');
      await tester.pump();
      await _tap(tester, find.text('SIMPAN SETORAN'));
      expect(find.text('Target ini sudah diarsipkan.'), findsOneWidget);
      expect(find.text('SIMPAN SETORAN'), findsOneWidget);
    });

    testWidgets('GOAL-010 detail_button_opens_same_sheet_and_history_reloads', (
      tester,
    ) async {
      final (_, adapter, _) = await _open(tester, '/goals/$_gid', [
        _page([]),
        FakeAdapter.json(201, referenceGoalJson(0)),
        _page([_entry('e9', 'deposit', 7000)]),
      ]);
      await _tap(tester, find.text('+ SETOR / TARIK'));
      await tester.enterText(find.byType(EditableText).at(0), '7000');
      await tester.pump();
      await _tap(tester, find.text('SIMPAN SETORAN'));
      expect(adapter.requests, hasLength(3));
      expect(find.text('+Rp 7.000'), findsOneWidget);
      await _flushToast(tester);
    });
  });
}
