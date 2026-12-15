import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stashly/ui/segment_bar.dart';
import 'package:stashly/ui/tokens.dart';

import '../support/host.dart';

int _count(WidgetTester t, Color c) => t
    .widgetList<DecoratedBox>(
      find.descendant(
        of: find.byType(SegmentBar),
        matching: find.byType(DecoratedBox),
      ),
    )
    .where((d) => (d.decoration as BoxDecoration).color == c)
    .length;

void main() {
  test('GOAL-030 segment_fill_rules', () {
    expect(segmentFill(0), (full: 0, partial: false));
    expect(segmentFill(45), (full: 4, partial: true));
    expect(segmentFill(65), (full: 6, partial: true));
    expect(segmentFill(60), (full: 6, partial: false));
    expect(segmentFill(100), (full: 10, partial: false));
    expect(segmentFill(150), (
      full: 10,
      partial: false,
    ), reason: 'dibatasi 100');
    expect(segmentFill(-5), (full: 0, partial: false));
  });

  testWidgets('GOAL-030 bar 10 segmen 65% = 6 penuh + 1 kuning', (
    tester,
  ) async {
    await tester.pumpWidget(host(const SegmentBar(percent: 65)));
    expect(_count(tester, BauColors.cobalt), 6);
    expect(_count(tester, BauColors.cadmium), 1);
  });

  testWidgets('GOAL-030 bar 0% dan 100%', (tester) async {
    await tester.pumpWidget(host(const SegmentBar(percent: 0)));
    expect(_count(tester, BauColors.cobalt), 0);
    expect(_count(tester, BauColors.cadmium), 0);
    await tester.pumpWidget(host(const SegmentBar(percent: 100)));
    expect(_count(tester, BauColors.cobalt), 10);
    expect(_count(tester, BauColors.cadmium), 0);
  });

  testWidgets('segment_bar_exposes_percent_to_screen_reader', (tester) async {
    final h = tester.ensureSemantics();
    await tester.pumpWidget(host(const SegmentBar(percent: 45)));
    expect(find.bySemanticsLabel('Progres 45 persen'), findsOneWidget);
    h.dispose();
  });
}
