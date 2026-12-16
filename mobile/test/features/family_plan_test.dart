import 'dart:convert';

import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:stashly/api/stashly_api.dart';
import 'package:stashly/core/api_providers.dart';
import 'package:stashly/core/format/date.dart';
import 'package:stashly/features/radar/radar_providers.dart';
import 'package:stashly/features/family_plan/family_plan_screen.dart';
import 'package:stashly/ui/bau_banner.dart';
import 'package:stashly/ui/slot_grid.dart';
import 'package:stashly/ui/status_toggle.dart';

import '../support/app_harness.dart';
import '../support/fake_adapter.dart';
import '../support/fake_auth.dart';
import '../support/fixtures.dart';

Future<(AppHarness, FakeAdapter)> _open(
  WidgetTester tester, {
  List<Object> responses = const [],
}) async {
  final fake = fakeApi([...responses]);
  final app = await AppHarness.start(
    tester,
    FakeAuthRepository(initial: FakeAuthRepository.demo),
    overrides: <Override>[
      apiProvider.overrideWithValue(fake.api),
      subscriptionsProvider.overrideWith((ref) async => subList([])),
    ],
  );
  app.router.go('/radar');
  await tester.pumpAndSettle();
  app.router.push('/family-plan');
  await tester.pumpAndSettle();
  return (app, fake.adapter);
}

Object _list(List<Object?> plans) => FakeAdapter.json(200, plans);

Future<void> _flushToast(WidgetTester tester) =>
    tester.pump(const Duration(seconds: 5));

void main() {
  test('FAM-012 price_and_slot_lines_match_mockup_format', () {
    final plans = referenceFamilyPlans();
    expect(priceLine(plans[0]), 'Rp 186.000 / bln → Rp 46.500 / org');
    expect(slotsLabel(plans[0]), '4/4 SLOTS');
    expect(priceLine(plans[1]), 'Rp 86.900 / bln → Rp 14.500 / org');
    expect(slotsLabel(plans[1]), '5/6 SLOTS');
  });

  test('FAM-025 slot_cells_follow_slot_number_with_empty_slot_last', () {
    final cells = slotCells(referenceFamilyPlans()[1]);
    expect(cells, hasLength(6));
    expect(cells.map((c) => c.status).toList(), [
      PayStatus.paid,
      PayStatus.unpaid,
      PayStatus.unpaid,
      PayStatus.paid,
      PayStatus.paid,
      null,
    ]);
    expect(cells[5].isEmpty, isTrue);
  });

  test(
    'FAM-025 slot_cells_use_slot_no_not_list_order_and_leave_gaps_empty',
    () {
      final p = referenceFamilyPlans()[1];
      final shuffled = FamilyPlan.fromJson({
        ...referencePlanJson(1),
        'members': [
          for (final m
              in (referencePlanJson(1)['members']! as List<Object?>).reversed
                  .where((m) => (m! as Map)['slot_no'] != 3))
            m,
        ],
      });
      expect(shuffled.members.length, p.members.length - 1);
      final cells = slotCells(shuffled);
      expect(cells[2].isEmpty, isTrue, reason: 'slot 3 dikosongkan');
      expect(cells[0].name, 'Raka');
      expect(cells[3].name, 'Nadia');
    },
  );

  test('FAM-020 period_label', () {
    expect(formatPeriod('2026-12'), 'DES 2026');
    expect(formatPeriod('2027-01'), 'JAN 2027');
    expect(formatPeriod('abc'), 'abc');
  });

  testWidgets(
    'FAM-012 FAM-020 reference_plans_show_header_price_slots_and_period',
    (tester) async {
      await _open(
        tester,
        responses: [
          _list(
            jsonDecode(jsonEncode([referencePlanJson(0), referencePlanJson(1)]))
                as List<Object?>,
          ),
        ],
      );
      expect(find.text('NETFLIX PREMIUM'), findsOneWidget);
      expect(find.text('Rp 186.000 / bln → Rp 46.500 / org'), findsOneWidget);
      expect(find.text('4/4 SLOTS'), findsOneWidget);
      expect(find.text('SPOTIFY FAMILY'), findsOneWidget);
      expect(find.text('Rp 86.900 / bln → Rp 14.500 / org'), findsOneWidget);
      expect(find.text('5/6 SLOTS'), findsOneWidget);
      expect(find.text('DES 2026'), findsOneWidget);
      expect(find.text('Raka (Host)'), findsNWidgets(2));
      expect(find.text('1 slot kosong tersedia'), findsOneWidget);
    },
  );

  testWidgets(
    'FAM-022 host_shows_HOST_not_a_pay_status_and_cannot_be_toggled',
    (tester) async {
      final (_, adapter) = await _open(
        tester,
        responses: [
          _list([referencePlanJson(0)]),
        ],
      );
      expect(find.text('HOST'), findsOneWidget);
      await tester.tap(find.text('HOST'));
      await tester.pump();
      expect(adapter.requests, hasLength(1), reason: 'hanya GET daftar');
    },
  );

  testWidgets('FAM-025 statuses_use_baku_labels_LUNAS_and_BELUM', (
    tester,
  ) async {
    await _open(
      tester,
      responses: [
        _list([referencePlanJson(0), referencePlanJson(1)]),
      ],
    );
    expect(find.text('LUNAS'), findsNWidgets(4), reason: 'host berlabel HOST');
    expect(find.text('BELUM'), findsNWidgets(3));
    expect(find.byType(SlotGrid), findsNWidgets(2));
  });

  testWidgets(
    'FAM-021 tapping_BELUM_sends_paid_for_current_period_and_updates_row',
    (tester) async {
      final updated = {
        ...referencePlanJson(0),
        'unpaid_count': 0,
        'members': [
          for (final m in referencePlanJson(0)['members']! as List<Object?>)
            (m! as Map)['id'] == 'm-n3'
                ? {...(m as Map<String, Object?>), 'status': 'paid'}
                : m,
        ],
      };
      final (_, adapter) = await _open(
        tester,
        responses: [
          _list([referencePlanJson(0)]),
          FakeAdapter.json(200, updated),
        ],
      );
      expect(find.text('BELUM'), findsOneWidget);
      await tester.tap(find.text('BELUM'));
      await tester.pumpAndSettle();
      final r = adapter.requests.last;
      expect(
        (r.method, r.path),
        (
          'PUT',
          '/family-plans/01900000-0000-7000-8000-0000000000f2/members/m-n3/payments/2026-12',
        ),
      );
      expect(r.data, {'status': 'paid'});
      expect(find.text('BELUM'), findsNothing);
      expect(find.text('LUNAS'), findsNWidgets(3));
    },
  );

  testWidgets('FAM-021 tapping_LUNAS_sends_unpaid', (tester) async {
    final (_, adapter) = await _open(
      tester,
      responses: [
        _list([referencePlanJson(0)]),
        FakeAdapter.json(200, referencePlanJson(0)),
      ],
    );
    await tester.tap(find.text('LUNAS').first);
    await tester.pumpAndSettle();
    expect(adapter.requests.last.data, {'status': 'unpaid'});
  });

  testWidgets('FAM-021 failed_toggle_keeps_state_and_shows_toast', (
    tester,
  ) async {
    final (_, adapter) = await _open(
      tester,
      responses: [
        _list([referencePlanJson(0)]),
        FakeAdapter.json(422, {
          'code': 'VALIDATION_FAILED',
          'message': 'Periode bukan yang berjalan.',
        }),
      ],
    );
    await tester.tap(find.text('BELUM'));
    await tester.pumpAndSettle();
    expect(adapter.requests, hasLength(2));
    expect(find.text('BELUM'), findsOneWidget);
    expect(find.text('Periode bukan yang berjalan.'), findsOneWidget);
    await _flushToast(tester);
  });

  testWidgets('FAM-021 404_on_toggle_reloads_the_list', (tester) async {
    final (_, adapter) = await _open(
      tester,
      responses: [
        _list([referencePlanJson(0)]),
        FakeAdapter.json(404, {
          'code': 'NOT_FOUND',
          'message': 'Tidak ditemukan.',
        }),
        _list([]),
      ],
    );
    await tester.tap(find.text('BELUM'));
    await tester.pumpAndSettle();
    expect(adapter.requests, hasLength(3), reason: 'daftar dimuat ulang');
    expect(find.text('BELUM ADA FAMILY PLAN'), findsOneWidget);
    await _flushToast(tester);
  });

  testWidgets(
    'FAM-025 member_rows_follow_slot_number_even_if_api_order_differs',
    (tester) async {
      final shuffled = {
        ...referencePlanJson(0),
        'members': (referencePlanJson(0)['members']! as List<Object?>).reversed
            .toList(),
      };
      await _open(
        tester,
        responses: [
          _list([shuffled]),
        ],
      );
      final ys = [
        'Raka (Host)',
        'Nadia',
        'Bima',
        'Siti',
      ].map((n) => tester.getTopLeft(find.text(n)).dy).toList();
      expect(ys, [...ys]..sort());
    },
  );

  testWidgets('family_plan_empty_state', (tester) async {
    await _open(tester, responses: [_list([])]);
    expect(find.text('BELUM ADA FAMILY PLAN'), findsOneWidget);
  });

  testWidgets('family_plan_error_shows_banner_and_retry_reloads', (
    tester,
  ) async {
    final (_, adapter) = await _open(
      tester,
      responses: [
        FakeAdapter.json(500, {'code': 'INTERNAL', 'message': 'x'}),
        _list([referencePlanJson(0)]),
      ],
    );
    expect(find.byType(BauBanner), findsOneWidget);
    await tester.tap(find.text('COBA LAGI'));
    await tester.pumpAndSettle();
    expect(adapter.requests, hasLength(2));
    expect(find.text('NETFLIX PREMIUM'), findsOneWidget);
  });

  testWidgets('FAM-021 double_tap_while_saving_sends_one_request', (
    tester,
  ) async {
    final (_, adapter) = await _open(
      tester,
      responses: [
        _list([referencePlanJson(0)]),
        FakeAdapter.json(200, referencePlanJson(0)),
      ],
    );
    await tester.tap(find.text('BELUM'));
    await tester.tap(find.text('BELUM'));
    await tester.pumpAndSettle();
    expect(adapter.requests.where((r) => r.method == 'PUT'), hasLength(1));
  });
}
