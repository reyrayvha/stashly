import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stashly/app.dart';

void main() {
  testWidgets('app_smoke_boots_to_login_when_unconfigured', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: StashlyApp()));
    await tester.pumpAndSettle();
    expect(find.text('STASHLY'), findsOneWidget);
    expect(find.text('MASUK DENGAN GOOGLE'), findsOneWidget);
  });
}
