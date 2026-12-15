@Tags(['golden'])
library;

import 'dart:ui' show Size;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show MaterialApp;
import 'package:stashly/core/api_providers.dart';
import 'package:stashly/features/radar/radar_providers.dart';

import '../support/app_harness.dart';
import '../support/fake_adapter.dart';
import '../support/fake_auth.dart';
import '../support/fixtures.dart';

/// Golden Family Plan (T004-13): Netflix 4/4 dengan 1 BELUM dan Spotify 5/6 dengan 2 BELUM.
/// PNG acuan dibuat di Linux lewat workflow "Mobile goldens".
Future<void> _shot(
  WidgetTester tester,
  List<Object?> plans,
  String file,
) async {
  final fake = fakeApi([FakeAdapter.json(200, plans)]);
  final app = await AppHarness.start(
    tester,
    FakeAuthRepository(initial: FakeAuthRepository.demo),
    overrides: [
      apiProvider.overrideWithValue(fake.api),
      subscriptionsProvider.overrideWith((ref) async => subList([])),
    ],
  );
  tester.view.physicalSize = const Size(390, 1400);
  app.router.go('/radar');
  await tester.pumpAndSettle();
  app.router.push('/family-plan');
  await tester.pumpAndSettle();
  await expectLater(find.byType(MaterialApp), matchesGoldenFile(file));
}

void main() {
  testWidgets('FAM-025 family_plan_netflix_4_4_and_spotify_5_6_golden', (
    tester,
  ) async {
    await _shot(tester, [
      referencePlanJson(0),
      referencePlanJson(1),
    ], 'goldens/family_plan_reference.png');
  });

  testWidgets('FAM-012 family_plan_empty_golden', (tester) async {
    tester.view.devicePixelRatio = 1;
    await _shot(tester, [], 'goldens/family_plan_empty.png');
  });
}
