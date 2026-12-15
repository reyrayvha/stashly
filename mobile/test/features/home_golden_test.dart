@Tags(['golden'])
library;

import 'dart:ui' show Size;

import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show MaterialApp;
import 'package:stashly/api/stashly_api.dart';
import 'package:stashly/features/home/home_providers.dart';

import '../support/app_harness.dart';
import '../support/fake_auth.dart';
import '../support/fixtures.dart';

/// Golden Home (T005-13): data acuan mockup dan pengguna baru (semua kosong).
/// PNG acuan dibuat di Linux lewat workflow "Mobile goldens".
Future<void> _shot(
  WidgetTester tester,
  Map<String, Object?> dash,
  String file,
) async {
  final app = await AppHarness.start(
    tester,
    FakeAuthRepository(initial: FakeAuthRepository.demo),
    stubDashboard: false,
    overrides: <Override>[
      dashboardProvider.overrideWith((ref) async => Dashboard.fromJson(dash)),
    ],
  );
  tester.view.physicalSize = const Size(390, 1500);
  app.router.go('/home');
  await tester.pumpAndSettle();
  await tester.pump(const Duration(milliseconds: 50));
  await tester.pumpAndSettle();
  await expectLater(find.byType(MaterialApp), matchesGoldenFile(file));
}

void main() {
  testWidgets('HOME-040 home_reference_golden', (tester) async {
    await _shot(tester, dashboardJson(), 'goldens/home_reference.png');
  });

  testWidgets('HOME-033 home_new_user_golden', (tester) async {
    await _shot(
      tester,
      dashboardJson(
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
      'goldens/home_new_user.png',
    );
  });
}
