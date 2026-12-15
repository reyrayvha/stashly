import 'package:flutter_test/flutter_test.dart';

import '../support/app_harness.dart';
import '../support/fake_auth.dart';

void main() {
  testWidgets('HOME-012 strip_shows_net_burn_and_daily_target', (tester) async {
    final app = await AppHarness.start(
      tester,
      FakeAuthRepository(initial: FakeAuthRepository.demo),
    );
    app.router.go('/home');
    await tester.pumpAndSettle();
    expect(find.text('BURN RATE BERSIH / BLN'), findsOneWidget);
    expect(find.text('Rp 143.400'), findsOneWidget);
    expect(find.text('TARGET HARIAN'), findsOneWidget);
    expect(find.text('Rp 75.000'), findsOneWidget);
  });
}
