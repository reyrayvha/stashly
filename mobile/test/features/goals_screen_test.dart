import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stashly/core/failure.dart';
import 'package:stashly/features/goals/goal_card.dart';
import 'package:stashly/features/goals/goals_providers.dart';
import 'package:stashly/ui/bau_badge.dart';
import 'package:stashly/ui/segment_bar.dart';
import 'package:stashly/ui/tokens.dart';

import '../support/app_harness.dart';
import '../support/fake_auth.dart';
import '../support/fixtures.dart';

Future<AppHarness> _open(
  WidgetTester tester,
  Future<List<dynamic>> Function() load,
) async {
  final app = await AppHarness.start(
    tester,
    FakeAuthRepository(initial: FakeAuthRepository.demo),
    overrides: [
      goalsProvider.overrideWith((ref) async => (await load()).cast()),
    ],
  );
  app.router.go('/goals');
  await tester.pumpAndSettle();
  return app;
}

void main() {
  testWidgets('GOAL-006 header_shows_active_count_badge', (tester) async {
    await _open(tester, () async => referenceGoals());
    expect(find.text('TARGET & SIMULASI'), findsOneWidget);
    expect(find.text('2 AKTIF'), findsOneWidget);
  });

  testWidgets(
    'GOAL-031 cards_show_percent_saved_remaining_and_days_for_reference_data',
    (tester) async {
      await _open(tester, () async => referenceGoals());
      for (final t in [
        'Laptop Baru',
        'Dana Darurat',
        '65%',
        '45%',
        'Rp 7.800.000',
        'Rp 5.400.000',
        'Kurang Rp 4.200.000',
        'Kurang Rp 6.600.000',
        'Target: Rp 12.000.000 · 170 hari lagi',
        'Target: Rp 12.000.000 · 132 hari lagi',
      ]) {
        expect(
          find.descendant(of: find.byType(GoalCard), matching: find.text(t)),
          findsOneWidget,
          reason: t,
        );
      }
    },
  );

  testWidgets(
    'GOAL-030 reference_progress_bars_use_goal_accent_and_yellow_partial',
    (tester) async {
      await _open(tester, () async => referenceGoals());
      int count(Color c, int card) => tester
          .widgetList<DecoratedBox>(
            find.descendant(
              of: find.byType(SegmentBar).at(card),
              matching: find.byType(DecoratedBox),
            ),
          )
          .where((d) => (d.decoration as BoxDecoration).color == c)
          .length;
      expect(
        (count(BauColors.cobalt, 0), count(BauColors.cadmium, 0)),
        (6, 1),
        reason: 'Laptop 65%: 6 biru + 1 kuning',
      );
      expect(
        (count(BauColors.signalRed, 1), count(BauColors.cadmium, 1)),
        (4, 1),
        reason: 'Dana 45%: 4 merah + 1 kuning',
      );
    },
  );

  testWidgets('GOAL-024 pills_follow_cadence_daily_and_weekly', (tester) async {
    final app = await _open(tester, () async => referenceGoals());
    expect(find.text('Rp 25.000 / HARI'), findsOneWidget);
    expect(find.text('Rp 50.000 / HARI'), findsOneWidget);
    app.container.read(cadenceProvider.notifier).set(Cadence.weekly);
    await tester.pumpAndSettle();
    expect(find.text('Rp 175.000 / MINGGU'), findsOneWidget);
    expect(find.text('Rp 350.000 / MINGGU'), findsOneWidget);
    expect(find.text('Rp 25.000 / HARI'), findsNothing);
  });

  test('GOAL-022 reached_goal_shows_target_tercapai_instead_of_amount', () {
    final g = goalWith(saved: 1000000, percent: 100, state: 'reached');
    final pill = simulationPill(g, Cadence.daily);
    expect(pill.text, 'TARGET TERCAPAI!');
    expect(pill.tone, BauBadgeTone.cobalt);
    expect(goalSubtitle(g), contains('tercapai'));
  });

  test('GOAL-023 overdue_goal_prompts_to_change_the_date', () {
    final g = goalWith(
      saved: 100000,
      percent: 10,
      state: 'overdue',
      daysLeft: 0,
    );
    final pill = simulationPill(g, Cadence.weekly);
    expect(pill.text, 'LEWAT TARGET. UBAH TANGGAL?');
    expect(pill.tone, BauBadgeTone.red);
    expect(goalSubtitle(g), isNot(contains('hari lagi')));
  });

  testWidgets('GOAL-022 reached_card_hides_remaining', (tester) async {
    await _open(
      tester,
      () async => [
        goalWith(
          name: 'Selesai',
          saved: 1000000,
          percent: 100,
          state: 'reached',
        ),
      ],
    );
    expect(find.text('TARGET TERCAPAI!'), findsOneWidget);
    expect(find.textContaining('Kurang'), findsNothing);
    expect(find.text('100%'), findsOneWidget);
  });

  testWidgets('GOAL-031 percent_is_capped_at_100', (tester) async {
    await _open(
      tester,
      () async => [goalWith(saved: 1200000, percent: 120, state: 'reached')],
    );
    expect(find.text('100%'), findsOneWidget);
    expect(find.text('120%'), findsNothing);
  });

  testWidgets('HOME-033 empty_state_when_no_goals', (tester) async {
    await _open(tester, () async => <dynamic>[]);
    expect(find.text('BELUM ADA TARGET'), findsOneWidget);
    expect(find.text('0 AKTIF'), findsOneWidget);
  });

  testWidgets('goals_error_shows_server_message_and_retry_reloads', (
    tester,
  ) async {
    var attempts = 0;
    await _open(tester, () async {
      attempts++;
      if (attempts == 1) {
        throw const UnavailableFailure(
          'Layanan sedang gangguan. Coba lagi sebentar.',
        );
      }
      return referenceGoals();
    });
    expect(
      find.text('Layanan sedang gangguan. Coba lagi sebentar.'),
      findsOneWidget,
    );
    expect(find.text('2 AKTIF'), findsNothing);
    await tester.tap(find.text('COBA LAGI'));
    await tester.pumpAndSettle();
    expect(attempts, 2);
    expect(find.text('Laptop Baru'), findsOneWidget);
    expect(find.text('2 AKTIF'), findsOneWidget);
  });

  testWidgets('goals_loading_shows_skeletons_not_stale_empty_state', (
    tester,
  ) async {
    final app = await AppHarness.start(
      tester,
      FakeAuthRepository(initial: FakeAuthRepository.demo),
      overrides: [
        goalsProvider.overrideWith(
          (ref) => Future.delayed(
            const Duration(seconds: 5),
            () => referenceGoals(),
          ),
        ),
      ],
    );
    app.router.go('/goals');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(
      find.bySemanticsLabel('Memuat'),
      findsNWidgets(2),
      reason: 'dua skeleton kartu',
    );
    expect(find.text('BELUM ADA TARGET'), findsNothing);
    expect(find.text('Laptop Baru'), findsNothing);
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    expect(find.text('Laptop Baru'), findsOneWidget);
  });
}
