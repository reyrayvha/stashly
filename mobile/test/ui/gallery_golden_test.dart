@Tags(['golden'])
library;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show Scaffold;
import 'package:stashly/ui/bau_badge.dart';
import 'package:stashly/ui/bau_bottom_nav.dart';
import 'package:stashly/ui/bau_button.dart';
import 'package:stashly/ui/bau_card.dart';
import 'package:stashly/ui/icons/bau_icons.dart';
import 'package:stashly/ui/rupiah_text.dart';
import 'package:stashly/ui/segment_bar.dart';
import 'package:stashly/ui/tokens.dart';

import '../support/host.dart';

Widget _gallery() => Padding(
  padding: const EdgeInsets.all(BauSpace.lg),
  child: Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: BauSpace.md,
    children: [
      const BauCard(
        variant: BauCardVariant.elevated,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: BauSpace.sm,
          children: [
            Row(
              spacing: BauSpace.sm,
              children: [
                BauBadge('2 AKTIF', tone: BauBadgeTone.cobalt),
                BauBadge('H-3', tone: BauBadgeTone.red, mono: true),
                BauBadge('HARI INI', tone: BauBadgeTone.yellow),
              ],
            ),
            RupiahText(14850000, style: BauText.headlineLg),
            SegmentBar(percent: 0),
            SegmentBar(percent: 45),
            SegmentBar(percent: 65, accent: BauColors.signalRed),
            SegmentBar(percent: 100),
          ],
        ),
      ),
      Row(
        spacing: BauSpace.sm,
        children: [
          BauButton(label: 'Setor', onPressed: () {}),
          BauButton(
            label: 'Hapus',
            variant: BauButtonVariant.danger,
            onPressed: () {},
          ),
          BauButton(
            label: 'Batal',
            variant: BauButtonVariant.neutral,
            onPressed: () {},
          ),
        ],
      ),
      Row(
        spacing: BauSpace.sm,
        children: [
          BauButton(
            label: 'Ink',
            variant: BauButtonVariant.ink,
            onPressed: () {},
          ),
          const BauButton(label: 'Mati', onPressed: null),
          BauButton(label: 'Muat', onPressed: () {}, loading: true),
        ],
      ),
      const Row(
        spacing: BauSpace.md,
        children: [
          BauIcon(BauIconKind.home, size: 32),
          BauIcon(BauIconKind.goals, size: 32),
          BauIcon(BauIconKind.radar, size: 32),
          BauIcon(BauIconKind.coSave, size: 32),
          BauIcon(BauIconKind.plus, size: 32),
        ],
      ),
      BauBottomNav(
        items: const [
          BauNavItem('Home', BauIconKind.home),
          BauNavItem('Goals', BauIconKind.goals),
          BauNavItem('Radar', BauIconKind.radar),
          BauNavItem('Co-Save', BauIconKind.coSave),
        ],
        currentIndex: 0,
        onTap: (_) {},
        onQuickAdd: () {},
      ),
    ],
  ),
);

void main() {
  testWidgets('bau_widget_gallery_golden', (tester) async {
    tester.view.physicalSize = const Size(390, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(host(_gallery()));
    await expectLater(
      find.byType(Scaffold),
      matchesGoldenFile('goldens/bau_gallery.png'),
    );
  });
}
