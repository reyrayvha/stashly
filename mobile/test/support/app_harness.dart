import 'package:flutter/widgets.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:stashly/api/stashly_api.dart';
import 'package:stashly/app.dart';
import 'package:stashly/core/auth/auth_providers.dart';
import 'package:stashly/core/cache/app_database.dart';
import 'package:stashly/core/cache/db_providers.dart';
import 'package:stashly/core/router.dart';
import 'package:stashly/features/family_plan/family_plan_providers.dart';
import 'package:stashly/features/home/home_providers.dart';

import 'fake_auth.dart';
import 'fixtures.dart';

class AppHarness {
  AppHarness(this.tester, this.auth);

  final WidgetTester tester;
  final FakeAuthRepository auth;

  ProviderContainer get container =>
      ProviderScope.containerOf(tester.element(find.byType(StashlyApp)));
  GoRouter get router => container.read(routerProvider);
  String get location => router.state.uri.toString();

  static Future<AppHarness> start(
    WidgetTester tester,
    FakeAuthRepository auth, {
    List<Override> overrides = const [],
    AppDatabase? db,
    bool stubDashboard = true,
    bool stubFamilySlots = true,
  }) async {
    final database = db ?? AppDatabase(NativeDatabase.memory());
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [
          authRepositoryProvider.overrideWithValue(auth),
          appDatabaseProvider.overrideWithValue(database),
          // Home dibuka lebih dulu setelah login; tanpa stub ia memakan respons palsu milik layar yang diuji.
          if (stubDashboard)
            dashboardProvider.overrideWith(
              (ref) async => Dashboard.fromJson(dashboardJson()),
            ),
          // Radar meminta jumlah slot plan; stub supaya tidak ikut memakan respons palsu.
          if (stubFamilySlots)
            familySlotsProvider.overrideWith(
              (ref) async => referenceFamilySlots,
            ),
          ...overrides,
        ],
        child: const StashlyApp(),
      ),
    );
    await tester.pumpAndSettle();
    return AppHarness(tester, auth);
  }
}
