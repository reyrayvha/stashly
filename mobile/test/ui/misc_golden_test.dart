@Tags(['golden'])
library;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show Scaffold;
import 'package:stashly/ui/bau_app_bar.dart';
import 'package:stashly/ui/bau_avatar.dart';
import 'package:stashly/ui/bau_banner.dart';
import 'package:stashly/ui/empty_state.dart';
import 'package:stashly/ui/ledger_row.dart';
import 'package:stashly/ui/skeleton_block.dart';
import 'package:stashly/ui/tokens.dart';

import '../support/host.dart';

void main() {
  testWidgets('bau_overlay_misc_gallery_golden', (tester) async {
    tester.view.physicalSize = const Size(390, 860);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      host(
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            BauAppBar(onProfile: () {}, profileName: 'Raka'),
            Padding(
              padding: const EdgeInsets.all(BauSpace.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: BauSpace.md,
                children: [
                  const BauBanner('Netflix jatuh tempo H-3'),
                  const BauBanner(
                    'Gagal memuat data',
                    tone: BauBannerTone.error,
                  ),
                  const BauBanner(
                    'Anda sedang offline',
                    tone: BauBannerTone.offline,
                  ),
                  const BauBanner(
                    'Setoran tersimpan',
                    tone: BauBannerTone.success,
                  ),
                  const Row(
                    spacing: BauSpace.sm,
                    children: [
                      BauAvatar(
                        name: 'Raka',
                        accent: AvatarAccent.blue,
                        shape: AvatarShape.square,
                      ),
                      BauAvatar(
                        name: 'Nadia',
                        accent: AvatarAccent.red,
                        shape: AvatarShape.circle,
                      ),
                      BauAvatar(
                        name: 'Dewi',
                        accent: AvatarAccent.yellow,
                        shape: AvatarShape.triangle,
                      ),
                      BauAvatar(
                        name: 'Ayu',
                        accent: AvatarAccent.black,
                        shape: AvatarShape.circle,
                      ),
                    ],
                  ),
                  AvatarStack(
                    members: [
                      for (final n in ['A', 'B', 'C', 'D', 'E', 'F'])
                        AvatarMember(n, AvatarAccent.blue, AvatarShape.square),
                    ],
                  ),
                  const LedgerRow(
                    kind: LedgerKind.deposit,
                    amount: 300000,
                    who: 'Raka',
                    dateLabel: '16 Des',
                  ),
                  const LedgerRow(
                    kind: LedgerKind.deposit,
                    amount: 100000,
                    who: 'Dewi',
                    dateLabel: '14 Des',
                    reversed: true,
                  ),
                  const SkeletonBlock(width: 200, height: 20),
                  EmptyState(
                    title: 'Belum ada target',
                    message: 'Buat target pertamamu.',
                    actionLabel: 'Buat target',
                    onAction: () {},
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    await expectLater(
      find.byType(Scaffold),
      matchesGoldenFile('goldens/bau_misc.png'),
    );
  });
}
