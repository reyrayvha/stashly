import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stashly/core/format/rupiah.dart';
import 'package:stashly/ui/bau_badge.dart';
import 'package:stashly/ui/bau_bottom_nav.dart';
import 'package:stashly/ui/bau_card.dart';
import 'package:stashly/ui/icons/bau_icons.dart';
import 'package:stashly/ui/rupiah_text.dart';
import 'package:stashly/ui/tokens.dart';

import '../support/host.dart';

const _items = [
  BauNavItem('Home', BauIconKind.home),
  BauNavItem('Goals', BauIconKind.goals),
  BauNavItem('Radar', BauIconKind.radar),
  BauNavItem('Co-Save', BauIconKind.coSave),
];

void main() {
  testWidgets(
    'card_has_2px_ink_border_radius_0_and_hard_shadow_when_elevated',
    (tester) async {
      await tester.pumpWidget(
        host(const BauCard(variant: BauCardVariant.elevated, child: Text('x'))),
      );
      final d =
          tester
                  .widget<DecoratedBox>(
                    find
                        .descendant(
                          of: find.byType(BauCard),
                          matching: find.byType(DecoratedBox),
                        )
                        .first,
                  )
                  .decoration
              as BoxDecoration;
      expect(d.borderRadius, isNull);
      expect((d.border! as Border).top.width, 2);
      expect(d.boxShadow!.single.blurRadius, 0, reason: 'bayangan keras');
      await tester.pumpWidget(host(const BauCard(child: Text('x'))));
      final flat =
          tester
                  .widget<DecoratedBox>(
                    find
                        .descendant(
                          of: find.byType(BauCard),
                          matching: find.byType(DecoratedBox),
                        )
                        .first,
                  )
                  .decoration
              as BoxDecoration;
      expect(flat.boxShadow, isNull);
    },
  );

  testWidgets('badge_shows_label_with_tone_colors', (tester) async {
    await tester.pumpWidget(
      host(const BauBadge('H-3', tone: BauBadgeTone.red, mono: true)),
    );
    expect(find.text('H-3'), findsOneWidget);
    final d =
        tester
                .widget<DecoratedBox>(
                  find.descendant(
                    of: find.byType(BauBadge),
                    matching: find.byType(DecoratedBox),
                  ),
                )
                .decoration
            as BoxDecoration;
    expect(d.color, BauColors.signalRed);
  });

  testWidgets('rupiah_text_renders_reference_amounts', (tester) async {
    await tester.pumpWidget(
      host(
        const Column(
          children: [
            RupiahText(14850000),
            RupiahText(300000, mode: RupiahStyle.signed),
          ],
        ),
      ),
    );
    expect(find.text(formatRupiah(14850000)), findsOneWidget);
    expect(find.text('+Rp 300.000'), findsOneWidget);
  });

  testWidgets('bottom_nav_taps_tabs_and_quick_add', (tester) async {
    int? tapped;
    var add = 0;
    await tester.pumpWidget(
      host(
        BauBottomNav(
          items: _items,
          currentIndex: 0,
          onTap: (i) => tapped = i,
          onQuickAdd: () => add++,
        ),
      ),
    );
    await tester.tap(find.text('RADAR'));
    expect(tapped, 2);
    await tester.tap(find.bySemanticsLabel('Tambah'));
    expect(add, 1);
  });

  testWidgets('a11y_bottom_nav_selected_tab_and_touch_targets', (tester) async {
    final h = tester.ensureSemantics();
    await tester.pumpWidget(
      host(
        BauBottomNav(
          items: _items,
          currentIndex: 1,
          onTap: (_) {},
          onQuickAdd: () {},
        ),
      ),
    );
    expect(
      tester.getSemantics(find.bySemanticsLabel('Goals')),
      isSemantics(
        label: 'Goals',
        isButton: true,
        isSelected: true,
        hasTapAction: true,
      ),
    );
    expect(
      tester.getSize(find.bySemanticsLabel('Tambah')).height,
      greaterThanOrEqualTo(48),
    );
    h.dispose();
  });

  testWidgets('selected_tab_has_yellow_background', (tester) async {
    await tester.pumpWidget(
      host(
        BauBottomNav(
          items: _items,
          currentIndex: 0,
          onTap: (_) {},
          onQuickAdd: () {},
        ),
      ),
    );
    final yellow = tester
        .widgetList<Container>(find.byType(Container))
        .where(
          (c) => (c.decoration as BoxDecoration?)?.color == BauColors.cadmium,
        );
    expect(yellow.length, 1);
  });
}
