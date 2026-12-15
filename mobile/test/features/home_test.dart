import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:stashly/api/stashly_api.dart';
import 'package:stashly/core/api_providers.dart';
import 'package:stashly/features/goals/goals_providers.dart';
import 'package:stashly/features/home/home_providers.dart';
import 'package:stashly/features/home/home_screen.dart';
import 'package:stashly/features/radar/radar_providers.dart';
import 'package:stashly/ui/bau_banner.dart';

import '../support/app_harness.dart';
import '../support/fake_adapter.dart';
import '../support/fake_auth.dart';
import '../support/fixtures.dart';

Future<(AppHarness, FakeAdapter)> _open(
  WidgetTester tester, {
  Map<String, Object?>? dash,
  List<Object> responses = const [],
  bool viaApi = false,
}) async {
  final fake = fakeApi([...responses]);
  final app = await AppHarness.start(
    tester,
    FakeAuthRepository(initial: FakeAuthRepository.demo),
    stubDashboard: false,
    overrides: <Override>[
      apiProvider.overrideWithValue(fake.api),
      if (!viaApi)
        dashboardProvider.overrideWith(
          (ref) async => Dashboard.fromJson(dash ?? dashboardJson()),
        ),
      goalsProvider.overrideWith((ref) async => referenceGoals()),
      subscriptionsProvider.overrideWith(
        (ref) async => referenceSubscriptions(),
      ),
    ],
  );
  app.router.go('/home');
  await _settle(tester);
  return (app, fake.adapter);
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

void main() {
  group('fungsi murni', () {
    test('HOME-003 HOME-004 growth_badge_null_is_baru_negative_is_red', () {
      expect(growthBadge(null).text, 'BARU');
      expect(growthBadge(12).text, '+12% BLN INI');
      expect(growthBadge(0).text, '+0% BLN INI');
      expect(growthBadge(-5).text, '-5% BLN INI');
    });

    test('HOME-002 subtitle', () {
      expect(homeSubtitle(2, 1), '2 Target Pribadi + 1 Brankas Bareng');
    });

    test('HOME-032 family_summary_omits_belum_when_zero', () {
      final plans = [
        for (final (n, f, t, u) in [
          ('Netflix', 4, 4, 1),
          ('Spotify', 5, 6, 2),
          ('Disney', 2, 3, 0),
        ])
          DashboardFamilyPlansItem(
            id: n,
            name: n,
            filledSlots: f,
            totalSlots: t,
            unpaidCount: u,
          ),
      ];
      expect(
        familySummary(plans),
        'Netflix 4/4 (1 Belum) \u2022 Spotify 5/6 (2 Belum) \u2022 Disney 2/3',
      );
    });
  });

  group('layar', () {
    testWidgets('HOME-040 reference_dataset_matches_mockup', (tester) async {
      await _open(tester);
      expect(find.text('Rp 14.850.000'), findsOneWidget);
      expect(find.text('+12% BLN INI'), findsOneWidget);
      expect(find.text('2 Target Pribadi + 1 Brankas Bareng'), findsOneWidget);
      expect(find.text('BURN RATE BERSIH / BLN'), findsOneWidget);
      expect(find.text('Rp 143.400'), findsOneWidget);
      expect(find.text('TARGET HARIAN'), findsOneWidget);
      expect(find.text('Rp 75.000'), findsOneWidget);
      expect(find.text('LAPTOP BARU'), findsOneWidget);
      expect(find.text('65%'), findsOneWidget);
      expect(find.text('Rp 7.800.000'), findsOneWidget);
      expect(find.text('DANA DARURAT'), findsOneWidget);
      expect(find.text('4 ANGGOTA'), findsOneWidget);
      expect(find.text('LIBURAN BARENG BALI'), findsOneWidget);
      expect(find.text('Rp 6.600.000 / Rp 10.000.000'), findsOneWidget);
      expect(
        find.text('Netflix 4/4 (1 Belum) \u2022 Spotify 5/6 (2 Belum)'),
        findsOneWidget,
      );
    });

    testWidgets('HOME-003 new_user_without_baseline_shows_baru', (
      tester,
    ) async {
      await _open(tester, dash: dashboardJson(growth: null));
      expect(find.text('BARU'), findsOneWidget);
      expect(find.textContaining('BLN INI'), findsNothing);
    });

    testWidgets('HOME-004 negative_growth_shows_minus', (tester) async {
      await _open(tester, dash: dashboardJson(growth: -5));
      expect(find.text('-5% BLN INI'), findsOneWidget);
    });

    testWidgets('HOME-020 banner_shows_nearest_with_days_label_and_amount', (
      tester,
    ) async {
      await _open(tester);
      expect(find.text('H-3 RENEWAL RADAR'), findsOneWidget);
      expect(find.text('3 HARI LAGI'), findsOneWidget);
      expect(find.text('SPOTIFY FAMILY \u2014 AUTO-DEBIT'), findsOneWidget);
      expect(
        find.text('Terpotong 16 Des dari Gopay Auto \u2022 Rp 86.900'),
        findsOneWidget,
      );
      expect(find.textContaining('lainnya'), findsNothing, reason: 'HOME-021');
    });

    testWidgets('HOME-021 more_than_one_adds_k_lainnya', (tester) async {
      await _open(
        tester,
        dash: dashboardJson(
          dueSoon: [
            subJson(name: 'A', days: 0, date: '2026-12-13'),
            subJson(name: 'B', days: 2),
            subJson(name: 'C', days: 3),
          ],
        ),
      );
      expect(find.text('HARI INI'), findsOneWidget);
      expect(find.text('+2 lainnya'), findsOneWidget);
    });

    testWidgets('HOME-022 no_due_soon_hides_banner', (tester) async {
      await _open(tester, dash: dashboardJson(dueSoon: []));
      expect(find.text('H-3 RENEWAL RADAR'), findsNothing);
    });

    testWidgets('HOME-031 vault_tile_shows_max_4_avatars_plus_n', (
      tester,
    ) async {
      final members = [
        for (final (i, n) in [
          'Raka',
          'Nadia',
          'Bima',
          'Siti',
          'Dewi',
          'Eko',
        ].indexed)
          vaultMember(
            n,
            100000,
            'blue',
            'circle',
            role: i == 0 ? 'owner' : 'member',
          ),
      ];
      await _open(
        tester,
        dash: dashboardJson(vaults: [vaultJson(members: members)]),
      );
      expect(find.text('6 ANGGOTA'), findsOneWidget);
      expect(find.text('+2'), findsOneWidget);
    });

    testWidgets('HOME-020 manual_renewal_says_jatuh_tempo_without_auto_debit', (
      tester,
    ) async {
      await _open(
        tester,
        dash: dashboardJson(
          dueSoon: [
            {
              ...subJson(
                name: 'Kos',
                amount: 900000,
                date: '2026-12-15',
                days: 2,
              ),
              'auto_renew': false,
            },
          ],
        ),
      );
      expect(find.text('KOS'), findsOneWidget);
      expect(find.text('Jatuh tempo 15 Des \u2022 Rp 900.000'), findsOneWidget);
      expect(find.textContaining('Auto-Debit'), findsNothing);
    });

    testWidgets('HOME-031 vault_tile_never_draws_more_than_4_avatars', (
      tester,
    ) async {
      final v = vaultJson(
        members: [
          for (final n in ['Raka', 'Nadia', 'Bima', 'Siti', 'Dewi', 'Eko'])
            vaultMember(n, 100000, 'blue', 'circle'),
        ],
      );
      v['avatars'] = [
        for (final n in ['R', 'N', 'B', 'S', 'D', 'E'])
          {'initial': n, 'accent': 'blue', 'shape': 'circle'},
      ];
      await _open(tester, dash: dashboardJson(vaults: [v]));
      expect(find.text('D'), findsNothing);
      expect(find.text('+2'), findsOneWidget);
    });

    testWidgets('HOME-030 one_goal_renders_single_tile', (tester) async {
      final one = dashboardJson(goalCount: 1)
        ..['goals'] = (dashboardJson()['goals']! as List).take(1).toList();
      await _open(tester, dash: one);
      expect(find.text('LAPTOP BARU'), findsOneWidget);
      expect(find.text('DANA DARURAT'), findsNothing);
    });
  });

  group('empty state', () {
    testWidgets('HOME-033 new_user_all_sections_offer_first_action', (
      tester,
    ) async {
      final (app, _) = await _open(
        tester,
        dash: dashboardJson(
          total: 0,
          growth: null,
          goalCount: 0,
          vaultCount: 0,
          burn: 0,
          daily: 0,
          dueSoon: [],
          goals: [],
          vaults: [],
          plans: [],
        ),
      );
      expect(find.text('Rp 0'), findsWidgets);
      expect(find.text('BELUM ADA TARGET'), findsOneWidget);
      expect(find.text('BELUM ADA BRANKAS BARENG'), findsOneWidget);
      expect(find.text('BELUM ADA FAMILY PLAN'), findsOneWidget);
      expect(find.text('LIHAT SEMUA'), findsNothing);
      await _tap(tester, find.text('BUAT TARGET'));
      expect(app.location, '/goals/new');
    });

    testWidgets('HOME-033 vault_and_plan_actions_navigate', (tester) async {
      final empty = dashboardJson(
        goals: [],
        vaults: [],
        plans: [],
        goalCount: 0,
        vaultCount: 0,
      );
      final (app, _) = await _open(tester, dash: empty);
      await _tap(tester, find.text('BUAT BRANKAS'));
      expect(app.location, '/co-save/new');
      app.router.go('/home');
      await _settle(tester);
      await _tap(tester, find.text('BUAT PLAN'));
      expect(app.location, '/family-plan/new');
    });
  });

  group('navigasi', () {
    testWidgets('HOME-020 banner_opens_radar', (tester) async {
      final (app, _) = await _open(tester);
      await _tap(tester, find.text('H-3 RENEWAL RADAR'));
      expect(app.location, '/radar');
    });

    testWidgets('HOME-030 lihat_semua_and_tile_navigate', (tester) async {
      final (app, _) = await _open(tester);
      await _tap(tester, find.text('LIHAT SEMUA'));
      expect(app.location, '/goals');
      app.router.go('/home');
      await _settle(tester);
      await _tap(tester, find.text('LAPTOP BARU'));
      expect(app.location, startsWith('/goals/'));
    });

    testWidgets('HOME-031 kelola_and_vault_tile_navigate', (tester) async {
      final (app, _) = await _open(tester);
      await _tap(tester, find.text('KELOLA'));
      expect(app.location, '/co-save');
      app.router.go('/home');
      await _settle(tester);
      await _tap(tester, find.text('LIBURAN BARENG BALI'));
      expect(app.location, '/co-save/v-bali');
    });

    testWidgets('HOME-032 family_shortcut_opens_family_plan', (tester) async {
      final (app, _) = await _open(tester);
      await _tap(tester, find.text('FAMILY PLAN PATUNGAN'));
      expect(app.location, '/family-plan');
    });

    testWidgets('HOME-033 quick_add_sheet_lists_four_and_navigates', (
      tester,
    ) async {
      final (app, _) = await _open(tester);
      await tester.tap(find.bySemanticsLabel('Tambah'));
      await _settle(tester);
      for (final t in [
        'TARGET BARU',
        'LANGGANAN BARU',
        'BRANKAS BARU',
        'FAMILY PLAN BARU',
      ]) {
        expect(find.text(t), findsOneWidget, reason: t);
      }
      await tester.tap(find.text('LANGGANAN BARU'));
      await _settle(tester);
      expect(app.location, '/radar/new');
    });
  });

  group('data', () {
    testWidgets('HOME-040 error_shows_banner_and_retry_reloads', (
      tester,
    ) async {
      final (_, adapter) = await _open(
        tester,
        viaApi: true,
        responses: [
          FakeAdapter.json(500, {
            'code': 'INTERNAL',
            'message': 'Gagal memuat.',
          }),
          FakeAdapter.json(200, dashboardJson()),
        ],
      );
      expect(find.byType(BauBanner), findsOneWidget);
      await _tap(tester, find.text('COBA LAGI'));
      expect(adapter.requests, hasLength(2));
      expect(find.text('Rp 14.850.000'), findsOneWidget);
    });

    testWidgets('HOME-040 revisiting_home_tab_reloads_dashboard', (
      tester,
    ) async {
      final (_, adapter) = await _open(
        tester,
        viaApi: true,
        responses: [
          FakeAdapter.json(200, dashboardJson()),
          FakeAdapter.json(200, dashboardJson(total: 15000000)),
        ],
      );
      expect(find.text('Rp 14.850.000'), findsOneWidget);
      await _tap(tester, find.text('GOALS'));
      await _tap(tester, find.text('HOME'));
      expect(
        adapter.requests.where((r) => r.path == '/dashboard'),
        hasLength(2),
      );
      expect(find.text('Rp 15.000.000'), findsOneWidget);
    });
  });
}
