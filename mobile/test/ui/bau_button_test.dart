import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stashly/ui/bau_button.dart';
import 'package:stashly/ui/tokens.dart';

import '../support/host.dart';

void main() {
  testWidgets('button_tap_calls_onPressed', (tester) async {
    var taps = 0;
    await tester.pumpWidget(
      host(BauButton(label: 'Setor', onPressed: () => taps++)),
    );
    await tester.tap(find.byType(BauButton));
    expect(taps, 1);
    expect(find.text('SETOR'), findsOneWidget);
  });

  testWidgets('button_disabled_and_loading_ignore_taps', (tester) async {
    var taps = 0;
    await tester.pumpWidget(
      host(const BauButton(label: 'Setor', onPressed: null)),
    );
    await tester.tap(find.byType(BauButton));
    await tester.pumpWidget(
      host(BauButton(label: 'Setor', onPressed: () => taps++, loading: true)),
    );
    await tester.tap(find.byType(BauButton));
    expect(taps, 0);
  });

  testWidgets('a11y_button_touch_target_at_least_48', (tester) async {
    await tester.pumpWidget(host(BauButton(label: 'OK', onPressed: () {})));
    final size = tester.getSize(find.byType(BauButton));
    expect(size.height, greaterThanOrEqualTo(48));
    expect(size.width, greaterThanOrEqualTo(48));
  });

  testWidgets('button_press_moves_by_shadow_offset_and_drops_shadow', (
    tester,
  ) async {
    await tester.pumpWidget(host(BauButton(label: 'Setor', onPressed: () {})));
    BoxDecoration deco() =>
        tester
                .widget<AnimatedContainer>(find.byType(AnimatedContainer))
                .decoration!
            as BoxDecoration;
    final label = find.text('SETOR');
    final before = tester.getTopLeft(label);
    expect(deco().boxShadow, BauShadow.sm);
    final g = await tester.startGesture(
      tester.getCenter(find.byType(BauButton)),
    );
    await tester.pump();
    expect(tester.getTopLeft(label) - before, const Offset(2, 2));
    expect(deco().boxShadow, isNull);
    await g.up();
    await tester.pump();
    expect(tester.getTopLeft(label), before);
  });

  testWidgets('button_uses_bauhaus_border_and_zero_radius', (tester) async {
    await tester.pumpWidget(host(BauButton(label: 'Setor', onPressed: () {})));
    final d =
        tester
                .widget<AnimatedContainer>(find.byType(AnimatedContainer))
                .decoration!
            as BoxDecoration;
    expect(d.borderRadius, isNull);
    expect((d.border! as Border).top.width, 2);
    expect((d.border! as Border).top.color, BauColors.ink);
  });
}
