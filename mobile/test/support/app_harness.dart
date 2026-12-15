import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:stashly/app.dart';
import 'package:stashly/core/auth/auth_providers.dart';
import 'package:stashly/core/router.dart';

import 'fake_auth.dart';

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
  }) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [
          authRepositoryProvider.overrideWithValue(auth),
          ...overrides,
        ],
        child: const StashlyApp(),
      ),
    );
    await tester.pumpAndSettle();
    return AppHarness(tester, auth);
  }
}
