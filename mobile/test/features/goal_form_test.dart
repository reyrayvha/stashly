import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:stashly/core/api_providers.dart';
import 'package:stashly/core/format/date.dart';
import 'package:stashly/features/goals/goal_validation.dart';
import 'package:stashly/features/goals/goals_providers.dart';

import '../support/app_harness.dart';
import '../support/fake_adapter.dart';
import '../support/fake_auth.dart';
import '../support/fixtures.dart';

DateTime get _tomorrow => dateOnly(DateTime.now()).add(const Duration(days: 1));

Future<(AppHarness, FakeAdapter, List<int>)> _open(
  WidgetTester tester,
  String path, {
  List<Object> responses = const [],
  List<dynamic>? goals,
}) async {
  final fake = fakeApi([...responses]);
  final loads = <int>[];
  final app = await AppHarness.start(
    tester,
    FakeAuthRepository(initial: FakeAuthRepository.demo),
    overrides: <Override>[
      apiProvider.overrideWithValue(fake.api),
      goalsProvider.overrideWith((ref) async {
        loads.add(loads.length + 1);
        return (goals ?? referenceGoals()).cast();
      }),
    ],
  );
  app.router.go('/goals');
  await tester.pumpAndSettle();
  app.router.push(path);
  await tester.pumpAndSettle();
  return (app, fake.adapter, loads);
}

Future<void> _pickTomorrow(WidgetTester tester) async {
  await tester.tap(find.bySemanticsLabel(RegExp('Tanggal target')));
  await tester.pumpAndSettle();
  await tester.tap(find.text('${_tomorrow.day}'));
  await tester.pump();
  await tester.tap(find.text('PILIH'));
  await tester.pumpAndSettle();
}

Future<void> _fillCreate(
  WidgetTester tester, {
  String name = 'Motor Baru',
  String amount = '5000000',
}) async {
  final fields = find.byType(EditableText);
  await tester.enterText(fields.at(0), name);
  await tester.enterText(fields.at(1), amount);
  await tester.pump();
}

Future<void> _save(WidgetTester tester) async {
  await tester.ensureVisible(find.text('SIMPAN'));
  await tester.tap(find.text('SIMPAN'));
  await tester.pumpAndSettle();
}

Future<void> _flushToast(WidgetTester tester) =>
    tester.pump(const Duration(seconds: 5));

void main() {
  group('validasi murni', () {
    final today = DateTime(2026, 12, 15);
    GoalFormErrors v({String name = 'A', int? amount = 1000, DateTime? date}) =>
        validateGoalForm(
          name: name,
          amount: amount,
          date: date ?? DateTime(2026, 12, 16),
          today: today,
        );

    test('GOAL-001 name_1_to_40_characters_trimmed', () {
      expect(v(name: '').name, isNotNull);
      expect(v(name: '   ').name, isNotNull);
      expect(v(name: 'A').name, isNull);
      expect(v(name: 'x' * 40).name, isNull);
      expect(v(name: 'x' * 41).name, isNotNull);
      expect(v(name: '  ${'x' * 40}  ').name, isNull);
    });

    test('GOAL-002 amount_range_1000_to_10_billion_inclusive', () {
      expect(v(amount: null).amount, isNotNull);
      expect(v(amount: 999).amount, isNotNull);
      expect(v(amount: 1000).amount, isNull);
      expect(v(amount: 10000000000).amount, isNull);
      expect(v(amount: 10000000001).amount, isNotNull);
    });

    test('GOAL-002 date_must_be_strictly_after_today', () {
      expect(
        v(date: DateTime(2026, 12, 15)).date,
        isNotNull,
        reason: 'hari ini ditolak',
      );
      expect(v(date: DateTime(2026, 12, 14)).date, isNotNull);
      expect(v(date: DateTime(2026, 12, 16)).date, isNull);
      expect(
        v(date: DateTime(2026, 12, 15, 23, 59)).date,
        isNotNull,
        reason: 'jam diabaikan',
      );
      expect(
        validateGoalForm(
          name: 'A',
          amount: 1000,
          date: null,
          today: today,
        ).date,
        isNotNull,
      );
    });
  });

  group('format tanggal', () {
    test('indonesian_month_names_and_api_roundtrip', () {
      expect(formatDate(DateTime(2026, 12, 16)), '16 Des 2026');
      expect(formatDate(DateTime(2027, 5, 4)), '4 Mei 2027');
      expect(toApiDate(DateTime(2027, 5, 4)), '2027-05-04');
      expect(parseApiDate('2027-05-04'), DateTime(2027, 5, 4));
    });

    test('invalid_dates_are_rejected_not_rolled_over', () {
      expect(parseApiDate('2027-02-30'), isNull);
      expect(parseApiDate('2027-13-01'), isNull);
      expect(parseApiDate('4 Mei 2027'), isNull);
      expect(parseApiDate(''), isNull);
    });
  });

  testWidgets(
    'GOAL-001 create_sends_trimmed_name_int_amount_api_date_accent_and_shape',
    (tester) async {
      final (app, adapter, loads) = await _open(
        tester,
        '/goals/new',
        responses: [FakeAdapter.json(201, referenceGoalJson(0))],
      );
      expect(find.text('TARGET BARU'), findsOneWidget);
      await _fillCreate(tester, name: '  Motor Baru  ', amount: '5000000');
      expect(
        find.text('5.000.000'),
        findsOneWidget,
        reason: 'diformat saat mengetik',
      );
      await _pickTomorrow(tester);
      expect(find.text(formatDate(_tomorrow)), findsOneWidget);
      await tester.ensureVisible(find.bySemanticsLabel('Warna Merah'));
      await tester.tap(find.bySemanticsLabel('Warna Merah'));
      await tester.tap(find.bySemanticsLabel('Bentuk Lingkaran'));
      await tester.pump();
      await _save(tester);

      expect(adapter.requests, hasLength(1));
      final r = adapter.requests.single;
      expect((r.method, r.path), ('POST', '/goals'));
      expect(r.data, {
        'name': 'Motor Baru',
        'target_amount': 5000000,
        'target_date': toApiDate(_tomorrow),
        'accent': 'red',
        'shape': 'circle',
      });
      expect(r.data['target_amount'], isA<int>());
      expect(app.location, '/goals', reason: 'kembali ke daftar');
      expect(find.text('Target dibuat.'), findsOneWidget);
      expect(
        loads.length,
        greaterThan(1),
        reason: 'daftar dimuat ulang setelah simpan',
      );
      await _flushToast(tester);
    },
  );

  testWidgets('GOAL-001 empty_submit_shows_field_errors_and_sends_nothing', (
    tester,
  ) async {
    final (_, adapter, _) = await _open(tester, '/goals/new');
    await _save(tester);
    expect(find.text('Nama target wajib diisi.'), findsOneWidget);
    expect(find.text('Nominal wajib diisi.'), findsOneWidget);
    expect(find.text('Tanggal target wajib dipilih.'), findsOneWidget);
    expect(adapter.requests, isEmpty);
  });

  testWidgets('GOAL-002 amount_below_minimum_is_rejected_on_client', (
    tester,
  ) async {
    final (_, adapter, _) = await _open(tester, '/goals/new');
    await _fillCreate(tester, amount: '999');
    await _pickTomorrow(tester);
    await _save(tester);
    expect(
      find.text('Nominal antara Rp 1.000 dan Rp 10.000.000.000.'),
      findsOneWidget,
    );
    expect(adapter.requests, isEmpty);
  });

  testWidgets('GOAL-001 name_field_stops_at_40_characters', (tester) async {
    await _open(tester, '/goals/new');
    await tester.enterText(find.byType(EditableText).at(0), 'x' * 55);
    await tester.pump();
    final text = tester
        .widget<EditableText>(find.byType(EditableText).at(0))
        .controller
        .text;
    expect(text.length, 40);
  });

  testWidgets('GOAL-002 picker_cannot_choose_today_or_earlier', (tester) async {
    await _open(tester, '/goals/new');
    await tester.tap(find.bySemanticsLabel(RegExp('Tanggal target')));
    await tester.pumpAndSettle();
    final today = dateOnly(DateTime.now());
    if (today.month == _tomorrow.month) {
      // hari ini ada di kalender yang sama tetapi tidak bisa dipilih
      await tester.tap(find.text('${today.day}'), warnIfMissed: false);
      await tester.pump();
      await tester.tap(find.text('PILIH'));
      await tester.pumpAndSettle();
      expect(find.text(formatDate(today)), findsNothing);
    }
    expect(
      find.text('PILIH TANGGAL'),
      findsNothing,
      reason: 'dialog menutup setelah PILIH',
    );
  });

  testWidgets(
    'GOAL-002 server_422_fields_are_shown_under_their_fields_and_unknown_go_to_banner',
    (tester) async {
      final (_, adapter, _) = await _open(
        tester,
        '/goals/new',
        responses: [
          FakeAdapter.json(422, {
            'code': 'VALIDATION_FAILED',
            'message': 'Data tidak valid.',
            'fields': {
              'target_date': 'Tanggal target harus setelah hari ini.',
              'name': 'Nama sudah dipakai.',
              'body': 'Isi tidak lengkap.',
            },
          }),
        ],
      );
      await _fillCreate(tester);
      await _pickTomorrow(tester);
      await _save(tester);
      expect(adapter.requests, hasLength(1));
      expect(find.text('Nama sudah dipakai.'), findsOneWidget);
      expect(
        find.text('Tanggal target harus setelah hari ini.'),
        findsOneWidget,
      );
      expect(
        find.text('Isi tidak lengkap.'),
        findsOneWidget,
        reason: 'field di luar form -> banner',
      );
      expect(find.text('TARGET BARU'), findsOneWidget, reason: 'tetap di form');
    },
  );

  testWidgets(
    'goal_form_network_error_shows_banner_keeps_input_and_allows_retry',
    (tester) async {
      final (_, adapter, _) = await _open(
        tester,
        '/goals/new',
        responses: [
          (RequestOptions o) => DioException(
            requestOptions: o,
            type: DioExceptionType.connectionError,
          ),
          FakeAdapter.json(201, referenceGoalJson(0)),
        ],
      );
      await _fillCreate(tester, name: 'Motor');
      await _pickTomorrow(tester);
      await _save(tester);
      expect(find.textContaining('internet'), findsOneWidget);
      expect(find.text('Motor'), findsOneWidget, reason: 'isian tidak hilang');
      await _save(tester);
      expect(adapter.requests, hasLength(2));
      expect(find.text('Target dibuat.'), findsOneWidget);
      await _flushToast(tester);
    },
  );

  testWidgets('GOAL-004 edit_prefills_and_patch_sends_only_changed_fields', (
    tester,
  ) async {
    final laptop = referenceGoals().first;
    final (app, adapter, _) = await _open(
      tester,
      '/goals/${laptop.id}/edit',
      responses: [FakeAdapter.json(200, referenceGoalJson(0))],
    );
    expect(find.text('UBAH TARGET'), findsOneWidget);
    expect(find.text('Laptop Baru'), findsOneWidget);
    expect(find.text('12.000.000'), findsOneWidget);
    expect(find.text('4 Mei 2027'), findsOneWidget);
    await tester.enterText(find.byType(EditableText).at(1), '15000000');
    await tester.pump();
    await _save(tester);
    final r = adapter.requests.single;
    expect((r.method, r.path), ('PATCH', '/goals/${laptop.id}'));
    expect(r.data, {'target_amount': 15000000});
    expect(app.location, '/goals');
    expect(find.text('Target disimpan.'), findsOneWidget);
    await _flushToast(tester);
  });

  testWidgets('GOAL-004 saving_without_changes_sends_nothing_and_goes_back', (
    tester,
  ) async {
    final (app, adapter, _) = await _open(
      tester,
      '/goals/${referenceGoals().first.id}/edit',
    );
    await _save(tester);
    expect(adapter.requests, isEmpty);
    expect(app.location, '/goals');
    expect(find.text('Target disimpan.'), findsNothing);
  });

  testWidgets(
    'GOAL-004 overdue_goal_can_rename_without_touching_its_past_date',
    (tester) async {
      final overdue = goalWith(
        name: 'Lama',
        state: 'overdue',
        daysLeft: 0,
        saved: 100000,
        percent: 10,
        date: '2020-01-01',
      );
      final (_, adapter, _) = await _open(
        tester,
        '/goals/${overdue.id}/edit',
        goals: [overdue],
        responses: [FakeAdapter.json(200, referenceGoalJson(0))],
      );
      await tester.enterText(find.byType(EditableText).at(0), 'Lama banget');
      await tester.pump();
      await _save(tester);
      expect(find.text('Tanggal target harus setelah hari ini.'), findsNothing);
      expect(adapter.requests.single.data, {
        'name': 'Lama banget',
      }, reason: 'tanggal lama tidak ikut dikirim');
      await _flushToast(tester);
    },
  );

  testWidgets(
    'GOAL-004 goal_that_no_longer_exists_shows_not_found_not_an_empty_form',
    (tester) async {
      await _open(tester, '/goals/tidak-ada/edit');
      expect(find.text('TARGET TIDAK DITEMUKAN'), findsOneWidget);
      expect(find.text('SIMPAN'), findsNothing);
      await tester.tap(find.text('KEMBALI'));
      await tester.pumpAndSettle();
      expect(find.text('TARGET & SIMULASI'), findsOneWidget);
    },
  );

  testWidgets(
    'goals_screen_opens_the_form_from_new_button_and_detail_from_card',
    (tester) async {
      final (app, _, _) = await _open(tester, '/goals/new');
      await tester.tap(find.bySemanticsLabel('Kembali'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('LAPTOP BARU').last);
      await tester.pumpAndSettle();
      expect(app.location, '/goals/${referenceGoals().first.id}');
      await tester.tap(find.bySemanticsLabel('Kembali'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('+ TARGET BARU'), 300);
      await tester.tap(find.text('+ TARGET BARU'));
      await tester.pumpAndSettle();
      expect(app.location, '/goals/new');
    },
  );

  testWidgets('goals_empty_state_has_create_action', (tester) async {
    final (app, _, _) = await _open(tester, '/goals/new', goals: []);
    await tester.tap(find.bySemanticsLabel('Kembali'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('BUAT TARGET'));
    await tester.pumpAndSettle();
    expect(app.location, '/goals/new');
  });
}
