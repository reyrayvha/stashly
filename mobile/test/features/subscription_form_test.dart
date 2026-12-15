import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:stashly/api/stashly_api.dart';
import 'package:stashly/core/api_providers.dart';
import 'package:stashly/core/format/date.dart';
import 'package:stashly/features/radar/radar_providers.dart';
import 'package:stashly/features/radar/subscription_validation.dart';
import 'package:stashly/ui/bau_banner.dart';

import '../support/app_harness.dart';
import '../support/fake_adapter.dart';
import '../support/fake_auth.dart';
import '../support/fixtures.dart';

DateTime get _tomorrow => dateOnly(DateTime.now()).add(const Duration(days: 1));

Future<(AppHarness, FakeAdapter, List<int>)> _open(
  WidgetTester tester,
  String path, {
  List<Object> responses = const [],
  SubscriptionList? subs,
}) async {
  final fake = fakeApi([...responses]);
  final loads = <int>[];
  final app = await AppHarness.start(
    tester,
    FakeAuthRepository(initial: FakeAuthRepository.demo),
    overrides: <Override>[
      apiProvider.overrideWithValue(fake.api),
      dioProvider.overrideWithValue(fake.dio),
      subscriptionsProvider.overrideWith((ref) async {
        loads.add(loads.length + 1);
        return subs ?? referenceSubscriptions();
      }),
    ],
  );
  app.router.go('/radar');
  await tester.pumpAndSettle();
  app.router.push(path);
  await tester.pumpAndSettle();
  return (app, fake.adapter, loads);
}

const _spotify = '/radar/01900000-0000-7000-8000-0000000000e1/edit';

Future<void> _pickTomorrow(WidgetTester tester) async {
  await tester.tap(find.bySemanticsLabel(RegExp('Tanggal tagih')));
  await tester.pumpAndSettle();
  await tester.tap(find.text('${_tomorrow.day}'));
  await tester.pump();
  await tester.tap(find.text('PILIH'));
  await tester.pumpAndSettle();
}

Future<void> _fillCreate(
  WidgetTester tester, {
  String name = 'Disney+',
  String amount = '54000',
  String? label,
}) async {
  final fields = find.byType(EditableText);
  await tester.enterText(fields.at(0), name);
  await tester.enterText(fields.at(1), amount);
  if (label != null) await tester.enterText(fields.at(2), label);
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
    SubscriptionFormErrors v({
      String name = 'A',
      int? amount = 1000,
      DateTime? date,
      String label = '',
      bool checkDate = true,
    }) => validateSubscriptionForm(
      name: name,
      amount: amount,
      date: date ?? DateTime(2026, 12, 15),
      label: label,
      today: today,
      checkDate: checkDate,
    );

    test('SUB-001 name_1_to_40_trimmed', () {
      expect(v(name: '  ').name, isNotNull);
      expect(v(name: 'x' * 40).name, isNull);
      expect(v(name: 'x' * 41).name, isNotNull);
    });

    test('SUB-001 amount_1000_to_100_million_inclusive', () {
      expect(v(amount: null).amount, isNotNull);
      expect(v(amount: 999).amount, isNotNull);
      expect(v(amount: 1000).amount, isNull);
      expect(v(amount: 100000000).amount, isNull);
      expect(v(amount: 100000001).amount, isNotNull);
    });

    test('SUB-001 due_date_today_is_allowed_yesterday_is_not', () {
      expect(v(date: DateTime(2026, 12, 15, 23, 59)).date, isNull);
      expect(v(date: DateTime(2026, 12, 14)).date, isNotNull);
      expect(v(checkDate: false, date: DateTime(2020, 1, 1)).date, isNull);
    });

    test('SUB-002 label_max_24_and_no_eight_digit_runs', () {
      expect(v(label: 'Gopay Auto').label, isNull);
      expect(v(label: 'x' * 24).label, isNull);
      expect(v(label: 'x' * 25).label, isNotNull);
      expect(v(label: 'Visa 4111').label, isNull, reason: '4 digit boleh');
      expect(v(label: 'Kartu 12345678').label, isNotNull);
      expect(
        v(label: '1234 5678').label,
        isNotNull,
        reason: 'spasi tidak memutus deret',
      );
      expect(v(label: '1234-5678').label, isNotNull);
      expect(v(label: '1234567').label, isNull, reason: '7 digit boleh');
    });
  });

  testWidgets(
    'SUB-001 create_sends_trimmed_values_int_amount_api_date_defaults',
    (tester) async {
      final (app, adapter, loads) = await _open(
        tester,
        '/radar/new',
        responses: [FakeAdapter.json(201, subJson(name: 'Disney+'))],
      );
      expect(find.text('LANGGANAN BARU'), findsOneWidget);
      expect(find.text('ARSIPKAN'), findsNothing);
      await _fillCreate(
        tester,
        name: '  Disney+  ',
        amount: '54000',
        label: '  Gopay Auto ',
      );
      expect(find.text('54.000'), findsOneWidget);
      await _pickTomorrow(tester);
      await _save(tester);

      expect(adapter.requests, hasLength(1));
      final r = adapter.requests.single;
      expect((r.method, r.path), ('POST', '/subscriptions'));
      expect(r.data, {
        'name': 'Disney+',
        'amount': 54000,
        'cycle': 'monthly',
        'next_due_date': toApiDate(_tomorrow),
        'payment_label': 'Gopay Auto',
        'accent': 'blue',
        'auto_renew': true,
      });
      expect(r.data['amount'], isA<int>());
      expect(app.location, '/radar');
      expect(find.text('Langganan dibuat.'), findsOneWidget);
      expect(loads.length, greaterThan(1), reason: 'daftar dimuat ulang');
      await _flushToast(tester);
    },
  );

  testWidgets('SUB-001 empty_submit_shows_errors_and_sends_nothing', (
    tester,
  ) async {
    final (_, adapter, _) = await _open(tester, '/radar/new');
    await _save(tester);
    expect(find.text('Nama langganan wajib diisi.'), findsOneWidget);
    expect(find.text('Nominal wajib diisi.'), findsOneWidget);
    expect(find.text('Tanggal tagih wajib dipilih.'), findsOneWidget);
    expect(adapter.requests, isEmpty);
  });

  testWidgets('SUB-002 card_number_label_is_blocked_on_client_before_sending', (
    tester,
  ) async {
    final (_, adapter, _) = await _open(tester, '/radar/new');
    await _fillCreate(tester, label: '4111 1111 1111 1111');
    await _pickTomorrow(tester);
    await _save(tester);
    expect(find.textContaining('Jangan masukkan nomor kartu'), findsOneWidget);
    expect(adapter.requests, isEmpty);
  });

  testWidgets('SUB-002 server_sensitive_label_error_goes_under_label_field', (
    tester,
  ) async {
    final (_, adapter, _) = await _open(
      tester,
      '/radar/new',
      responses: [
        FakeAdapter.json(422, {
          'code': 'PAYMENT_LABEL_LOOKS_SENSITIVE',
          'message': 'Label tidak boleh berisi nomor kartu.',
        }),
      ],
    );
    await _fillCreate(tester, label: 'Gopay Auto');
    await _pickTomorrow(tester);
    await _save(tester);
    expect(adapter.requests, hasLength(1));
    expect(find.text('Label tidak boleh berisi nomor kartu.'), findsOneWidget);
    expect(
      find.byType(BauBanner),
      findsNothing,
      reason: 'tidak ganda di banner',
    );
  });

  testWidgets(
    'SUB-001 server_422_fields_map_to_fields_and_unknown_go_to_banner',
    (tester) async {
      await _open(
        tester,
        '/radar/new',
        responses: [
          FakeAdapter.json(422, {
            'code': 'VALIDATION_FAILED',
            'message': 'Data tidak valid.',
            'fields': {
              'name': 'Nama sudah dipakai.',
              'body': 'Isi tidak lengkap.',
            },
          }),
        ],
      );
      await _fillCreate(tester);
      await _pickTomorrow(tester);
      await _save(tester);
      expect(find.text('Nama sudah dipakai.'), findsOneWidget);
      expect(find.text('Isi tidak lengkap.'), findsOneWidget);
    },
  );

  testWidgets('SUB-004 edit_prefills_and_unchanged_save_sends_nothing', (
    tester,
  ) async {
    final (app, adapter, _) = await _open(tester, _spotify);
    expect(find.text('UBAH LANGGANAN'), findsOneWidget);
    expect(find.text('Spotify Family'), findsOneWidget);
    expect(find.text('86.900'), findsOneWidget);
    expect(find.text('Gopay Auto'), findsOneWidget);
    expect(find.text('ARSIPKAN'), findsOneWidget);
    await _save(tester);
    expect(adapter.requests, isEmpty);
    expect(app.location, '/radar');
  });

  testWidgets('SUB-004 edit_patches_only_changed_fields', (tester) async {
    final (_, adapter, loads) = await _open(
      tester,
      _spotify,
      responses: [FakeAdapter.json(200, subJson(name: 'Spotify Duo'))],
    );
    await tester.enterText(find.byType(EditableText).at(1), '99000');
    await tester.pump();
    await _save(tester);
    final r = adapter.requests.single;
    expect(
      (r.method, r.path),
      ('PATCH', '/subscriptions/01900000-0000-7000-8000-0000000000e1'),
    );
    expect(r.data, {'amount': 99000});
    expect(loads.length, greaterThan(1));
    await _flushToast(tester);
  });

  testWidgets('SUB-004 clearing_label_sends_explicit_null', (tester) async {
    final (_, adapter, _) = await _open(
      tester,
      _spotify,
      responses: [FakeAdapter.json(200, subJson())],
    );
    await tester.enterText(find.byType(EditableText).at(2), '');
    await tester.pump();
    await _save(tester);
    final r = adapter.requests.single;
    expect(r.method, 'PATCH');
    expect(r.data, containsPair('payment_label', null));
    expect((r.data as Map).containsKey('payment_label'), isTrue);
    await _flushToast(tester);
  });

  testWidgets('SUB-004 edit_of_unknown_or_archived_id_shows_not_found', (
    tester,
  ) async {
    await _open(tester, '/radar/does-not-exist/edit');
    expect(find.text('LANGGANAN TIDAK DITEMUKAN'), findsOneWidget);
  });

  testWidgets(
    'SUB-005 archive_asks_confirm_then_calls_archive_and_returns_to_radar',
    (tester) async {
      final (app, adapter, loads) = await _open(
        tester,
        _spotify,
        responses: [FakeAdapter.json(204, null)],
      );
      await tester.ensureVisible(find.text('ARSIPKAN'));
      await tester.tap(find.text('ARSIPKAN'));
      await tester.pumpAndSettle();
      expect(find.text('ARSIPKAN LANGGANAN?'), findsOneWidget);
      expect(adapter.requests, isEmpty, reason: 'belum dikonfirmasi');
      await tester.tap(find.text('ARSIPKAN').last);
      await tester.pumpAndSettle();
      final r = adapter.requests.single;
      expect(
        (r.method, r.path),
        ('POST', '/subscriptions/01900000-0000-7000-8000-0000000000e1/archive'),
      );
      expect(app.location, '/radar');
      expect(find.text('Langganan diarsipkan.'), findsOneWidget);
      expect(loads.length, greaterThan(1));
      await _flushToast(tester);
    },
  );

  testWidgets('SUB-005 archive_cancelled_sends_nothing', (tester) async {
    final (app, adapter, _) = await _open(tester, _spotify);
    await tester.ensureVisible(find.text('ARSIPKAN'));
    await tester.tap(find.text('ARSIPKAN'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('BATAL'));
    await tester.pumpAndSettle();
    expect(adapter.requests, isEmpty);
    expect(app.location, _spotify);
  });

  testWidgets('SUB-004 edit_with_overdue_unchanged_date_is_not_blocked', (
    tester,
  ) async {
    final (_, adapter, _) = await _open(
      tester,
      '/radar/s-Lama/edit',
      subs: subList([subJson(name: 'Lama', date: '2020-01-01', days: 0)]),
      responses: [FakeAdapter.json(200, subJson(name: 'Lama'))],
    );
    await tester.enterText(find.byType(EditableText).at(1), '60000');
    await tester.pump();
    await _save(tester);
    expect(
      find.text('Tanggal tagih tidak boleh sebelum hari ini.'),
      findsNothing,
    );
    expect(adapter.requests.single.data, {'amount': 60000});
    await _flushToast(tester);
  });

  testWidgets('SUB-001 radar_entry_points_open_the_form', (tester) async {
    final (app, _, _) = await _open(tester, '/radar');
    // sudah di /radar via push; kembali lalu ketuk tombol dan baris
    app.router.go('/radar');
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('+ LANGGANAN BARU'), 200);
    await tester.tap(find.text('+ LANGGANAN BARU'));
    await tester.pumpAndSettle();
    expect(app.location, '/radar/new');
    app.router.go('/radar');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Netflix'));
    await tester.pumpAndSettle();
    expect(app.location, '/radar/01900000-0000-7000-8000-0000000000e2/edit');
  });
}
