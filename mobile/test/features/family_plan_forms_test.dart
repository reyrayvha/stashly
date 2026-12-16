import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:stashly/api/stashly_api.dart';
import 'package:stashly/core/api_providers.dart';
import 'package:stashly/features/family_plan/family_validation.dart';
import 'package:stashly/features/radar/radar_providers.dart';
import 'package:stashly/ui/bau_banner.dart';

import '../support/app_harness.dart';
import '../support/fake_adapter.dart';
import '../support/fake_auth.dart';
import '../support/fixtures.dart';

Object _plans(List<Map<String, Object?>> plans) => FakeAdapter.json(200, plans);

Future<(AppHarness, FakeAdapter)> _open(
  WidgetTester tester,
  String path, {
  List<Object> responses = const [],
  SubscriptionList? subs,
}) async {
  final fake = fakeApi([...responses]);
  final app = await AppHarness.start(
    tester,
    FakeAuthRepository(initial: FakeAuthRepository.demo),
    overrides: <Override>[
      apiProvider.overrideWithValue(fake.api),
      dioProvider.overrideWithValue(fake.dio),
      subscriptionsProvider.overrideWith(
        (ref) async =>
            subs ??
            subList([
              subJson(name: 'Netflix', amount: 186000, monthly: 186000),
              subJson(name: 'Disney', amount: 54000, monthly: 54000),
            ]),
      ),
    ],
  );
  app.router.go('/radar');
  await tester.pumpAndSettle();
  app.router.push(path);
  await tester.pumpAndSettle();
  return (app, fake.adapter);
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
    PlanFormErrors v({
      String name = 'A',
      int? price = 1000,
      bool linked = false,
    }) => validatePlanForm(
      name: name,
      price: price,
      priceFromSubscription: linked,
    );

    test('FAM-001 name_1_to_40_trimmed', () {
      expect(v(name: '  ').name, isNotNull);
      expect(v(name: 'x' * 40).name, isNull);
      expect(v(name: 'x' * 41).name, isNotNull);
    });

    test('FAM-001 price_1000_to_10_million_inclusive', () {
      expect(v(price: null).price, isNotNull);
      expect(v(price: 999).price, isNotNull);
      expect(v(price: 1000).price, isNull);
      expect(v(price: 10000000).price, isNull);
      expect(v(price: 10000001).price, isNotNull);
    });

    test('FAM-002 linked_plan_ignores_price_input', () {
      expect(v(price: null, linked: true).price, isNull);
      expect(v(price: 5, linked: true).price, isNull);
    });

    test('FAM-004 member_name_1_to_24', () {
      expect(validateMemberName(''), isNotNull);
      expect(validateMemberName('   '), isNotNull);
      expect(validateMemberName('x' * 24), isNull);
      expect(validateMemberName('x' * 25), isNotNull);
    });
  });

  testWidgets('FAM-001 create_sends_name_int_price_and_default_4_slots', (
    tester,
  ) async {
    final (app, adapter) = await _open(
      tester,
      '/family-plan/new',
      responses: [FakeAdapter.json(201, referencePlanJson(0))],
    );
    expect(find.text('PLAN BARU'), findsOneWidget);
    expect(find.text('HAPUS PLAN'), findsNothing);
    final fields = find.byType(EditableText);
    await tester.enterText(fields.at(0), '  Disney+ Hotstar  ');
    await tester.enterText(fields.at(1), '90000');
    await tester.pump();
    await _save(tester);
    final r = adapter.requests.single;
    expect((r.method, r.path), ('POST', '/family-plans'));
    expect(r.data, {
      'name': 'Disney+ Hotstar',
      'price': 90000,
      'total_slots': 4,
    });
    expect(r.data['price'], isA<int>());
    expect(app.location, '/radar');
    expect(find.text('Plan dibuat.'), findsOneWidget);
    await _flushToast(tester);
  });

  testWidgets('FAM-001 stepper_changes_total_slots_within_2_to_10', (
    tester,
  ) async {
    final (_, adapter) = await _open(
      tester,
      '/family-plan/new',
      responses: [FakeAdapter.json(201, referencePlanJson(0))],
    );
    await tester.tap(find.bySemanticsLabel('Tambah'));
    await tester.pump();
    await tester.tap(find.bySemanticsLabel('Tambah'));
    await tester.pump();
    final fields = find.byType(EditableText);
    await tester.enterText(fields.at(0), 'Plan');
    await tester.enterText(fields.at(1), '90000');
    await tester.pump();
    await _save(tester);
    expect(adapter.requests.single.data['total_slots'], 6);
    await _flushToast(tester);
  });

  testWidgets('FAM-001 empty_submit_shows_errors_and_sends_nothing', (
    tester,
  ) async {
    final (_, adapter) = await _open(tester, '/family-plan/new');
    await _save(tester);
    expect(find.text('Nama plan wajib diisi.'), findsOneWidget);
    expect(find.text('Harga wajib diisi.'), findsOneWidget);
    expect(adapter.requests, isEmpty);
  });

  testWidgets(
    'FAM-002 linking_a_subscription_hides_price_and_sends_subscription_id_without_price',
    (tester) async {
      final (_, adapter) = await _open(
        tester,
        '/family-plan/new',
        responses: [FakeAdapter.json(201, referencePlanJson(0))],
      );
      await tester.enterText(
        find.byType(EditableText).at(0),
        'Netflix Premium',
      );
      await tester.enterText(find.byType(EditableText).at(1), '90000');
      await tester.pump();
      await tester.tap(find.bySemanticsLabel('Langganan Netflix'));
      await tester.pump();
      expect(find.text('Mengikuti langganan yang ditautkan.'), findsOneWidget);
      expect(find.text('Rp 186.000'), findsWidgets);
      expect(
        find.byType(EditableText),
        findsOneWidget,
        reason: 'field harga hilang',
      );
      await _save(tester);
      expect(adapter.requests.single.data, {
        'name': 'Netflix Premium',
        'total_slots': 4,
        'subscription_id': 's-Netflix',
      });
      await _flushToast(tester);
    },
  );

  testWidgets('FAM-002 subscriptions_linked_to_other_plans_are_not_offered', (
    tester,
  ) async {
    await _open(
      tester,
      '/family-plan/new',
      subs: subList([
        subJson(name: 'Dipakai', plan: 'plan-lain'),
        subJson(name: 'Bebas'),
      ]),
    );
    expect(find.bySemanticsLabel('Langganan Bebas'), findsOneWidget);
    expect(find.bySemanticsLabel('Langganan Dipakai'), findsNothing);
  });

  testWidgets('FAM-002 server_409_already_linked_shows_message_not_field', (
    tester,
  ) async {
    await _open(
      tester,
      '/family-plan/new',
      responses: [
        FakeAdapter.json(409, {
          'code': 'SUBSCRIPTION_ALREADY_LINKED',
          'message': 'Langganan ini sudah tertaut ke plan lain.',
        }),
      ],
    );
    await tester.enterText(find.byType(EditableText).at(0), 'Plan');
    await tester.pump();
    await tester.tap(find.bySemanticsLabel('Langganan Netflix'));
    await tester.pump();
    await _save(tester);
    expect(
      find.text('Langganan ini sudah tertaut ke plan lain.'),
      findsOneWidget,
    );
    expect(find.byType(BauBanner), findsOneWidget);
  });

  testWidgets('FAM-001 server_422_fields_map_to_fields', (tester) async {
    await _open(
      tester,
      '/family-plan/new',
      responses: [
        FakeAdapter.json(422, {
          'code': 'VALIDATION_FAILED',
          'message': 'Data tidak valid.',
          'fields': {
            'name': 'Nama sudah dipakai.',
            'subscription_id': 'Harga di luar rentang.',
          },
        }),
      ],
    );
    final fields = find.byType(EditableText);
    await tester.enterText(fields.at(0), 'Plan');
    await tester.enterText(fields.at(1), '90000');
    await tester.pump();
    await _save(tester);
    expect(find.text('Nama sudah dipakai.'), findsOneWidget);
    expect(
      find.text('Harga di luar rentang.'),
      findsOneWidget,
      reason: 'field tak dikenal masuk banner',
    );
  });

  testWidgets(
    'FAM-005 edit_prefills_and_unchanged_save_sends_only_the_list_request',
    (tester) async {
      final (app, adapter) = await _open(
        tester,
        '/family-plan/01900000-0000-7000-8000-0000000000f1/edit',
        responses: [
          _plans([referencePlanJson(1)]),
        ],
        subs: subList([
          subJson(
            name: 'Spotify Family',
            plan: '01900000-0000-7000-8000-0000000000f1',
          ),
        ]),
      );
      expect(find.text('UBAH PLAN'), findsOneWidget);
      expect(find.text('Spotify Family'), findsWidgets);
      expect(find.text('HAPUS PLAN'), findsOneWidget);
      await _save(tester);
      expect(adapter.requests, hasLength(1));
      expect(app.location, '/radar');
    },
  );

  testWidgets('FAM-005 edit_patches_only_changed_slots', (tester) async {
    final (_, adapter) = await _open(
      tester,
      '/family-plan/01900000-0000-7000-8000-0000000000f2/edit',
      responses: [
        _plans([referencePlanJson(0)]),
        FakeAdapter.json(200, referencePlanJson(0)),
      ],
      subs: subList([
        subJson(name: 'Netflix', plan: '01900000-0000-7000-8000-0000000000f2'),
      ]),
    );
    await tester.tap(find.bySemanticsLabel('Tambah'));
    await tester.pump();
    await _save(tester);
    final r = adapter.requests[1];
    expect(
      (r.method, r.path),
      ('PATCH', '/family-plans/01900000-0000-7000-8000-0000000000f2'),
    );
    expect(r.data, {'total_slots': 5});
    await _flushToast(tester);
  });

  testWidgets('FAM-005 server_409_slots_in_use_shows_message', (tester) async {
    await _open(
      tester,
      '/family-plan/01900000-0000-7000-8000-0000000000f2/edit',
      responses: [
        _plans([referencePlanJson(0)]),
        FakeAdapter.json(409, {
          'code': 'SLOTS_IN_USE',
          'message': 'Kosongkan slot 4 dulu.',
        }),
        _plans([referencePlanJson(0)]),
      ],
      subs: subList([
        subJson(name: 'Netflix', plan: '01900000-0000-7000-8000-0000000000f2'),
      ]),
    );
    await tester.tap(find.bySemanticsLabel('Kurangi'));
    await tester.pump();
    await _save(tester);
    expect(find.text('Kosongkan slot 4 dulu.'), findsOneWidget);
  });

  testWidgets('FAM-002 unlinking_sends_explicit_null_subscription_id', (
    tester,
  ) async {
    final (_, adapter) = await _open(
      tester,
      '/family-plan/01900000-0000-7000-8000-0000000000f2/edit',
      responses: [
        _plans([referencePlanJson(0)]),
        FakeAdapter.json(200, referencePlanJson(0)),
      ],
      subs: subList([
        subJson(name: 'Netflix', plan: '01900000-0000-7000-8000-0000000000f2'),
      ]),
    );
    await tester.ensureVisible(
      find.bySemanticsLabel('Langganan Tanpa langganan'),
    );
    await tester.tap(find.bySemanticsLabel('Langganan Tanpa langganan'));
    await tester.pump();
    await tester.enterText(find.byType(EditableText).at(1), '186000');
    await tester.pump();
    await _save(tester);
    final r = adapter.requests[1];
    expect(r.method, 'PATCH');
    expect((r.data as Map).containsKey('subscription_id'), isTrue);
    expect(r.data['subscription_id'], isNull);
    await _flushToast(tester);
  });

  testWidgets('FAM-007 delete_asks_confirm_then_deletes_and_returns', (
    tester,
  ) async {
    final (app, adapter) = await _open(
      tester,
      '/family-plan/01900000-0000-7000-8000-0000000000f2/edit',
      responses: [
        _plans([referencePlanJson(0)]),
        FakeAdapter.json(204, null),
      ],
    );
    await tester.ensureVisible(find.text('HAPUS PLAN'));
    await tester.tap(find.text('HAPUS PLAN'));
    await tester.pumpAndSettle();
    expect(find.text('HAPUS PLAN?'), findsOneWidget);
    expect(adapter.requests, hasLength(1), reason: 'belum dikonfirmasi');
    await tester.tap(find.text('HAPUS').last);
    await tester.pumpAndSettle();
    final r = adapter.requests[1];
    expect(
      (r.method, r.path),
      ('DELETE', '/family-plans/01900000-0000-7000-8000-0000000000f2'),
    );
    expect(app.location, '/radar');
    expect(find.text('Plan dihapus.'), findsOneWidget);
    await _flushToast(tester);
  });

  testWidgets('FAM-007 delete_cancelled_sends_nothing', (tester) async {
    final (_, adapter) = await _open(
      tester,
      '/family-plan/01900000-0000-7000-8000-0000000000f2/edit',
      responses: [
        _plans([referencePlanJson(0)]),
      ],
    );
    await tester.ensureVisible(find.text('HAPUS PLAN'));
    await tester.tap(find.text('HAPUS PLAN'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('BATAL'));
    await tester.pumpAndSettle();
    expect(adapter.requests, hasLength(1));
  });

  testWidgets('FAM-005 edit_of_unknown_plan_shows_not_found', (tester) async {
    await _open(
      tester,
      '/family-plan/nope/edit',
      responses: [
        _plans([referencePlanJson(0)]),
      ],
    );
    expect(find.text('PLAN TIDAK DITEMUKAN'), findsOneWidget);
  });

  group('slot', () {
    Future<(AppHarness, FakeAdapter)> openList(
      WidgetTester tester,
      List<Object> more,
    ) => _open(
      tester,
      '/family-plan',
      responses: [
        _plans([referencePlanJson(0), referencePlanJson(1)]),
        ...more,
      ],
    );

    testWidgets('FAM-004 fill_slot_posts_trimmed_name_and_reloads', (
      tester,
    ) async {
      final (_, adapter) = await openList(tester, [
        FakeAdapter.json(201, referencePlanJson(1)),
        _plans([referencePlanJson(0), referencePlanJson(1)]),
      ]);
      await tester.ensureVisible(find.text('+ ISI SLOT'));
      await tester.tap(find.text('+ ISI SLOT'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(EditableText), '  Rina  ');
      await tester.pump();
      await tester.tap(find.text('ISI SLOT').last);
      await tester.pumpAndSettle();
      final post = adapter.requests[1];
      expect(
        (post.method, post.path),
        ('POST', '/family-plans/01900000-0000-7000-8000-0000000000f1/members'),
      );
      expect(post.data, {'display_name': 'Rina'});
      expect(adapter.requests, hasLength(3), reason: 'daftar dimuat ulang');
      expect(find.text('Anggota ditambahkan.'), findsOneWidget);
      await _flushToast(tester);
    });

    testWidgets('FAM-004 only_plans_with_empty_slots_offer_fill', (
      tester,
    ) async {
      await openList(tester, []);
      expect(
        find.text('+ ISI SLOT'),
        findsOneWidget,
        reason: 'Netflix 4/4 penuh',
      );
    });

    testWidgets('FAM-004 empty_or_too_long_name_is_blocked_on_client', (
      tester,
    ) async {
      final (_, adapter) = await openList(tester, []);
      await tester.ensureVisible(find.text('+ ISI SLOT'));
      await tester.tap(find.text('+ ISI SLOT'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('ISI SLOT').last);
      await tester.pumpAndSettle();
      expect(find.text('Nama wajib diisi.'), findsOneWidget);
      expect(adapter.requests, hasLength(1));
    });

    testWidgets('FAM-005 plan_full_409_shows_banner_in_sheet_and_reloads', (
      tester,
    ) async {
      final (_, adapter) = await openList(tester, [
        FakeAdapter.json(409, {
          'code': 'PLAN_FULL',
          'message': 'Semua slot sudah terisi.',
        }),
        _plans([referencePlanJson(0), referencePlanJson(0)]),
      ]);
      await tester.ensureVisible(find.text('+ ISI SLOT'));
      await tester.tap(find.text('+ ISI SLOT'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(EditableText), 'Rina');
      await tester.pump();
      await tester.tap(find.text('ISI SLOT').last);
      await tester.pumpAndSettle();
      expect(find.text('Semua slot sudah terisi.'), findsOneWidget);
      expect(adapter.requests, hasLength(3));
    });

    testWidgets('FAM-006 rename_patches_member_name', (tester) async {
      final (_, adapter) = await openList(tester, [
        FakeAdapter.json(200, referencePlanJson(0)),
        _plans([referencePlanJson(0), referencePlanJson(1)]),
      ]);
      await tester.tap(find.text('Bima'));
      await tester.pumpAndSettle();
      expect(find.text('UBAH ANGGOTA'), findsOneWidget);
      expect(find.text('Bima'), findsWidgets);
      await tester.enterText(find.byType(EditableText), 'Bimo');
      await tester.pump();
      await tester.tap(find.text('SIMPAN'));
      await tester.pumpAndSettle();
      final r = adapter.requests[1];
      expect(
        (r.method, r.path),
        (
          'PATCH',
          '/family-plans/01900000-0000-7000-8000-0000000000f2/members/m-n3',
        ),
      );
      expect(r.data, {'display_name': 'Bimo'});
      expect(find.text('Nama disimpan.'), findsOneWidget);
      await _flushToast(tester);
    });

    testWidgets('FAM-006 unchanged_name_closes_without_request', (
      tester,
    ) async {
      final (_, adapter) = await openList(tester, []);
      await tester.tap(find.text('Bima'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('SIMPAN'));
      await tester.pumpAndSettle();
      expect(adapter.requests, hasLength(1));
      expect(find.text('UBAH ANGGOTA'), findsNothing);
    });

    testWidgets('FAM-006 clear_slot_confirms_then_deletes_member', (
      tester,
    ) async {
      final (_, adapter) = await openList(tester, [
        FakeAdapter.json(204, null),
        _plans([referencePlanJson(0), referencePlanJson(1)]),
      ]);
      await tester.tap(find.text('Bima'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('KOSONGKAN SLOT'));
      await tester.pumpAndSettle();
      expect(find.text('KOSONGKAN SLOT?'), findsOneWidget);
      expect(adapter.requests, hasLength(1), reason: 'belum dikonfirmasi');
      await tester.tap(find.text('KOSONGKAN'));
      await tester.pumpAndSettle();
      final r = adapter.requests[1];
      expect(
        (r.method, r.path),
        (
          'DELETE',
          '/family-plans/01900000-0000-7000-8000-0000000000f2/members/m-n3',
        ),
      );
      expect(find.text('Slot dikosongkan.'), findsOneWidget);
      await _flushToast(tester);
    });

    testWidgets('FAM-006 clear_slot_cancelled_sends_nothing', (tester) async {
      final (_, adapter) = await openList(tester, []);
      await tester.tap(find.text('Bima'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('KOSONGKAN SLOT'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('BATAL'));
      await tester.pumpAndSettle();
      expect(adapter.requests, hasLength(1));
    });

    testWidgets('FAM-006 host_row_has_no_edit_action', (tester) async {
      await openList(tester, []);
      await tester.tap(find.text('Raka (Host)').first);
      await tester.pumpAndSettle();
      expect(find.text('UBAH ANGGOTA'), findsNothing);
    });

    testWidgets('FAM-006 host_slot_409_shows_banner', (tester) async {
      await openList(tester, [
        FakeAdapter.json(409, {
          'code': 'HOST_SLOT',
          'message': 'Slot host tidak bisa dikosongkan.',
        }),
        _plans([referencePlanJson(0), referencePlanJson(1)]),
      ]);
      await tester.tap(find.text('Bima'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('KOSONGKAN SLOT'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('KOSONGKAN'));
      await tester.pumpAndSettle();
      expect(find.text('Slot host tidak bisa dikosongkan.'), findsOneWidget);
    });
  });

  group('pintu masuk', () {
    testWidgets('FAM-001 create_button_and_empty_state_open_new_plan_form', (
      tester,
    ) async {
      final (app, _) = await _open(
        tester,
        '/family-plan',
        responses: [_plans([])],
      );
      await tester.tap(find.text('+ BUAT PLAN'));
      await tester.pumpAndSettle();
      expect(app.location, '/family-plan/new');
    });

    testWidgets('FAM-005 header_ubah_opens_edit_form', (tester) async {
      final (app, _) = await _open(
        tester,
        '/family-plan',
        responses: [
          _plans([referencePlanJson(0)]),
        ],
      );
      await tester.tap(find.bySemanticsLabel('Ubah plan Netflix Premium'));
      await tester.pumpAndSettle();
      expect(
        app.location,
        '/family-plan/01900000-0000-7000-8000-0000000000f2/edit',
      );
    });
  });
}
