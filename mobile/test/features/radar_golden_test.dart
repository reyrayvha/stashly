@Tags(['golden'])
library;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show MaterialApp;
import 'package:stashly/api/stashly_api.dart';
import 'package:stashly/core/clock.dart';
import 'package:stashly/features/radar/radar_providers.dart';

import '../support/app_harness.dart';
import '../support/fake_auth.dart';
import '../support/fixtures.dart';

/// Golden layar Radar (T002-13). Hari ini dikunci 13 Des 2026 dan `days_until_due` dari fixture.
/// PNG acuan dibuat di Linux lewat workflow "Mobile goldens".
Future<void> _shot(
  WidgetTester tester,
  SubscriptionList data,
  String file,
) async {
  final app = await AppHarness.start(
    tester,
    FakeAuthRepository(initial: FakeAuthRepository.demo),
    overrides: [
      subscriptionsProvider.overrideWith((ref) async => data),
      nowProvider.overrideWithValue(DateTime(2026, 12, 13)),
    ],
  );
  tester.view.physicalSize = const Size(390, 844);
  app.router.go('/radar');
  await tester.pumpAndSettle();
  await expectLater(find.byType(MaterialApp), matchesGoldenFile(file));
}

void main() {
  testWidgets('SUB-010 radar_four_reference_rows_golden', (tester) async {
    await _shot(
      tester,
      referenceSubscriptions(),
      'goldens/radar_reference.png',
    );
  });

  testWidgets('HOME-033 radar_empty_state_golden', (tester) async {
    await _shot(tester, subList([]), 'goldens/radar_empty.png');
  });

  testWidgets('SUB-010 radar_due_today_and_yearly_golden', (tester) async {
    await _shot(
      tester,
      subList([
        subJson(
          name: 'Hosting',
          amount: 60000,
          days: 0,
          accent: 'red',
          date: '2026-12-13',
          label: 'Gopay Auto',
        ),
        subJson(
          name: 'Domain',
          amount: 120000,
          cycle: 'yearly',
          monthly: 10000,
          days: 30,
          accent: 'yellow',
          date: '2027-01-12',
        ),
      ]),
      'goldens/radar_today_yearly.png',
    );
  });
}
