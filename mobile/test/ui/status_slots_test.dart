import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stashly/ui/icons/bau_icons.dart';
import 'package:stashly/ui/slot_grid.dart';
import 'package:stashly/ui/status_toggle.dart';
import 'package:stashly/ui/tokens.dart';

import '../support/host.dart';

Color? _bg(WidgetTester t, Finder f) =>
    (t.widget<Container>(f).decoration! as BoxDecoration).color;

void main() {
  test('FAM-025 status_style_paid_cobalt_unpaid_signal_red', () {
    final paid = payStatusStyle(PayStatus.paid);
    final unpaid = payStatusStyle(PayStatus.unpaid);
    expect((paid.$1, paid.$3), (BauColors.cobalt, 'LUNAS'));
    expect((unpaid.$1, unpaid.$3), (BauColors.signalRed, 'BELUM'));
    expect(
      paid.$4,
      isNot(unpaid.$4),
      reason: 'ikon beda: status terbaca tanpa warna',
    );
  });

  testWidgets('FAM-021 status_toggle_taps_for_non_host', (tester) async {
    var taps = 0;
    await tester.pumpWidget(
      host(StatusToggle(status: PayStatus.unpaid, onPressed: () => taps++)),
    );
    expect(find.text('BELUM'), findsOneWidget);
    await tester.tap(find.byType(StatusToggle));
    expect(taps, 1);
  });

  testWidgets(
    'FAM-022 host_status_is_always_lunas_label_host_and_not_tappable',
    (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        host(
          StatusToggle(
            status: PayStatus.unpaid,
            isHost: true,
            onPressed: () => taps++,
          ),
        ),
      );
      expect(find.text('HOST'), findsOneWidget);
      expect(find.text('BELUM'), findsNothing);
      await tester.tap(find.byType(StatusToggle));
      expect(taps, 0);
    },
  );

  testWidgets('status_toggle_loading_or_stale_blocks_taps', (tester) async {
    var taps = 0;
    await tester.pumpWidget(
      host(
        StatusToggle(
          status: PayStatus.paid,
          loading: true,
          onPressed: () => taps++,
        ),
      ),
    );
    await tester.tap(find.byType(StatusToggle));
    await tester.pumpWidget(host(const StatusToggle(status: PayStatus.paid)));
    await tester.tap(find.byType(StatusToggle));
    expect(taps, 0);
  });

  testWidgets('a11y_status_toggle_touch_target_48', (tester) async {
    await tester.pumpWidget(
      host(StatusToggle(status: PayStatus.paid, onPressed: () {})),
    );
    expect(
      tester.getSize(find.byType(StatusToggle)).height,
      greaterThanOrEqualTo(48),
    );
  });

  testWidgets('FAM-025 slot_grid_hatch_only_on_unpaid_cells', (tester) async {
    await tester.pumpWidget(
      host(
        const SlotGrid(
          slots: [
            SlotCell.filled('Raka', PayStatus.paid),
            SlotCell.filled('Dewi', PayStatus.unpaid),
            SlotCell.filled('Sari', PayStatus.unpaid),
            SlotCell.empty(),
          ],
        ),
      ),
    );
    expect(find.byKey(const ValueKey('slot-hatch')), findsNWidgets(2));
  });

  testWidgets('FAM-025 slot_grid_colors_marks_and_labels', (tester) async {
    final h = tester.ensureSemantics();
    await tester.pumpWidget(
      host(
        const SlotGrid(
          slots: [
            SlotCell.filled('Raka', PayStatus.paid),
            SlotCell.filled('Dewi', PayStatus.unpaid),
            SlotCell.empty(),
          ],
        ),
      ),
    );
    final cells = find.descendant(
      of: find.byType(SlotGrid),
      matching: find.byType(Container),
    );
    expect(_bg(tester, cells.at(0)), BauColors.cobalt);
    expect(_bg(tester, cells.at(1)), BauColors.signalRed);
    expect(_bg(tester, cells.at(2)), BauColors.surfaceContainer);
    expect(find.text('-'), findsOneWidget);
    expect(
      tester.widgetList<BauIcon>(find.byType(BauIcon)).map((i) => i.kind),
      [BauIconKind.check, BauIconKind.cross],
    );
    expect(find.bySemanticsLabel('Raka, LUNAS'), findsOneWidget);
    expect(find.bySemanticsLabel('Dewi, BELUM'), findsOneWidget);
    expect(find.bySemanticsLabel('Slot 3 kosong'), findsOneWidget);
    h.dispose();
  });
}
