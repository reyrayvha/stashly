import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('fonts_are_bundled_and_declared', () async {
    for (final f in [
      'SpaceGrotesk.ttf',
      'InstrumentSans.ttf',
      'SpaceMono-Regular.ttf',
      'SpaceMono-Bold.ttf',
    ]) {
      final data = await rootBundle.load('assets/fonts/$f');
      expect(data.lengthInBytes, greaterThan(50000), reason: f);
    }
    for (final l in ['SpaceGrotesk', 'InstrumentSans', 'SpaceMono']) {
      final lic = await rootBundle.loadString(
        'assets/fonts/licenses/OFL-$l.txt',
      );
      expect(lic, contains('SIL Open Font License'), reason: l);
    }
  });
}
