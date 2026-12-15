@Tags(['golden'])
library;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show MaterialApp;
import 'package:stashly/features/goals/goals_providers.dart';

import '../support/app_harness.dart';
import '../support/fake_auth.dart';
import '../support/fixtures.dart';

/// Golden layar Goals (T001-14). Angka berasal dari server (`days_left` dan lainnya ada di fixture),
/// jadi hasilnya tidak bergantung pada tanggal hari ini. PNG acuan dibuat di Linux lewat
/// workflow "Mobile goldens" (docs/mobile-plan.md), bukan di Windows.
Future<void> _shot(
  WidgetTester tester,
  List<dynamic> goals,
  String file, {
  double height = 1180,
}) async {
  final app = await AppHarness.start(
    tester,
    FakeAuthRepository(initial: FakeAuthRepository.demo),
    overrides: [goalsProvider.overrideWith((ref) async => goals.cast())],
  );
  tester.view.physicalSize = Size(390, height);
  app.router.go('/goals');
  await tester.pumpAndSettle();
  await expectLater(find.byType(MaterialApp), matchesGoldenFile(file));
}

void main() {
  testWidgets('GOAL-031 goals_two_reference_goals_golden', (tester) async {
    await _shot(tester, referenceGoals(), 'goldens/goals_reference.png');
  });

  testWidgets('HOME-033 goals_empty_state_golden', (tester) async {
    await _shot(tester, <dynamic>[], 'goldens/goals_empty.png', height: 844);
  });

  testWidgets('GOAL-022 goals_reached_and_overdue_golden', (tester) async {
    await _shot(tester, [
      goalWith(
        name: 'Liburan',
        target: 1000000,
        saved: 1000000,
        percent: 100,
        state: 'reached',
        daysLeft: 12,
      ),
      goalWith(
        name: 'Sepeda',
        target: 2000000,
        saved: 300000,
        percent: 15,
        state: 'overdue',
        daysLeft: 0,
        accent: 'black',
        shape: 'circle',
      ),
    ], 'goldens/goals_reached_overdue.png');
  });
}
