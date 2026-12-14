import 'package:flutter_test/flutter_test.dart';
import 'package:stashly/app.dart';

void main() {
  testWidgets('app_smoke_boots_in_indonesian_locale', (tester) async {
    await tester.pumpWidget(const StashlyApp());
    expect(find.text('STASHLY'), findsOneWidget);
  });
}
