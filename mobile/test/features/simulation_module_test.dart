import 'package:flutter/widgets.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stashly/core/cache/app_database.dart';
import 'package:stashly/features/goals/goal_card.dart';
import 'package:stashly/features/goals/goals_providers.dart';
import 'package:stashly/features/goals/simulation_module.dart';

import '../support/app_harness.dart';
import '../support/fake_auth.dart';
import '../support/fixtures.dart';

Future<AppHarness> _open(
  WidgetTester tester,
  List<dynamic> goals, {
  AppDatabase? db,
}) async {
  final app = await AppHarness.start(
    tester,
    FakeAuthRepository(initial: FakeAuthRepository.demo),
    db: db,
    overrides: [goalsProvider.overrideWith((ref) async => goals.cast())],
  );
  app.router.go('/goals');
  await tester.pumpAndSettle();
  return app;
}

void main() {
  test('GOAL-025 default_is_smallest_days_left_among_unreached', () {
    final a = goalWith(name: 'A', daysLeft: 100);
    final b = goalWith(name: 'B', daysLeft: 20);
    final reached = goalWith(
      name: 'C',
      daysLeft: 5,
      state: 'reached',
      saved: 1000000,
      percent: 100,
    );
    expect(
      defaultSimulationGoal([a, b, reached])!.name,
      'B',
      reason: 'yang sudah tercapai dilewati',
    );
    expect(defaultSimulationGoal([reached, a])!.name, 'A');
    expect(
      defaultSimulationGoal([reached])!.name,
      'C',
      reason: 'semua tercapai: target pertama',
    );
    expect(defaultSimulationGoal([]), isNull);
  });

  test(
    'GOAL-025 tie_on_days_left_keeps_api_order_nearest_target_date_first',
    () {
      final x = goalWith(name: 'X', daysLeft: 30);
      final y = goalWith(name: 'Y', daysLeft: 30);
      expect(defaultSimulationGoal([x, y])!.name, 'X');
    },
  );

  test('GOAL-020 GOAL-022 GOAL-023 output_sentences', () {
    final on = goalWith(daily: 25000, weekly: 175000);
    expect(simulationOutput(on, Cadence.daily), 'Sisihkan Rp 25.000 / hari');
    expect(
      simulationOutput(on, Cadence.weekly),
      'Sisihkan Rp 175.000 / minggu',
    );
    expect(
      simulationOutput(
        goalWith(state: 'reached', saved: 1000000, percent: 100),
        Cadence.daily,
      ),
      'Target tercapai!',
    );
    expect(
      simulationOutput(goalWith(state: 'overdue', daysLeft: 0), Cadence.weekly),
      'Lewat target. Ubah tanggal?',
    );
  });

  testWidgets(
    'GOAL-025 module_defaults_to_goal_with_smallest_days_left_for_reference_data',
    (tester) async {
      await _open(tester, referenceGoals());
      expect(find.text('AUTO-SIMULASI TARGET'), findsOneWidget);
      expect(
        find.text('Sisihkan Rp 50.000 / hari'),
        findsOneWidget,
        reason: 'Dana Darurat (132 hari) < Laptop (170 hari)',
      );
      expect(
        find.bySemanticsLabel('Pilih target: Dana Darurat'),
        findsOneWidget,
      );
    },
  );

  testWidgets('GOAL-025 picker_switches_module_target_without_touching_cards', (
    tester,
  ) async {
    await _open(tester, referenceGoals());
    await tester.tap(find.bySemanticsLabel('Pilih target: Dana Darurat'));
    await tester.pumpAndSettle();
    expect(find.text('PILIH TARGET'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Laptop Baru').last);
    await tester.pumpAndSettle();
    expect(find.text('Sisihkan Rp 25.000 / hari'), findsOneWidget);
    expect(find.bySemanticsLabel('Pilih target: Laptop Baru'), findsOneWidget);
    expect(find.byType(GoalCard), findsNWidgets(2));
  });

  testWidgets('GOAL-025 single_goal_has_no_picker', (tester) async {
    await _open(tester, [goalWith(name: 'Mobil', daily: 12000, weekly: 84000)]);
    expect(find.text('Untuk capai Mobil tepat waktu:'), findsOneWidget);
    expect(find.textContaining('Pilih target'), findsNothing);
    expect(find.text('Sisihkan Rp 12.000 / hari'), findsOneWidget);
  });

  testWidgets('no_goals_means_no_simulation_module', (tester) async {
    await _open(tester, <dynamic>[]);
    expect(find.text('AUTO-SIMULASI TARGET'), findsNothing);
  });

  testWidgets('GOAL-024 toggle_changes_module_and_all_card_pills_together', (
    tester,
  ) async {
    await _open(tester, referenceGoals());
    expect(find.text('Rp 25.000 / HARI'), findsOneWidget);
    await tester.tap(find.text('MINGGUAN'));
    await tester.pumpAndSettle();
    expect(find.text('Sisihkan Rp 350.000 / minggu'), findsOneWidget);
    expect(find.text('Rp 175.000 / MINGGU'), findsOneWidget);
    expect(find.text('Rp 350.000 / MINGGU'), findsOneWidget);
    expect(find.textContaining('/ HARI'), findsNothing);
    await tester.tap(find.text('HARIAN'));
    await tester.pumpAndSettle();
    expect(find.text('Sisihkan Rp 50.000 / hari'), findsOneWidget);
  });

  testWidgets('GOAL-024 choice_is_saved_and_restored_on_next_app_open', (
    tester,
  ) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await _open(tester, referenceGoals(), db: db);
    await tester.tap(find.text('MINGGUAN'));
    await tester.pumpAndSettle();
    expect(await db.getPref('goals.cadence'), 'weekly');

    // "buka app lagi": scope baru, database yang sama.
    await tester.pumpWidget(const SizedBox());
    await _open(tester, referenceGoals(), db: db);
    expect(find.text('Sisihkan Rp 350.000 / minggu'), findsOneWidget);
    expect(find.text('Rp 175.000 / MINGGU'), findsOneWidget);
  });

  testWidgets(
    'GOAL-024 unreadable_or_unknown_saved_value_falls_back_to_daily',
    (tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      await db.setPref('goals.cadence', 'bulanan');
      await _open(tester, referenceGoals(), db: db);
      expect(find.text('Sisihkan Rp 50.000 / hari'), findsOneWidget);
    },
  );

  testWidgets('GOAL-022 reached_goal_in_module_shows_target_tercapai', (
    tester,
  ) async {
    await _open(tester, [
      goalWith(name: 'Selesai', saved: 1000000, percent: 100, state: 'reached'),
    ]);
    expect(find.text('Target tercapai!'), findsOneWidget);
  });
}
