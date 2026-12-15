@Tags(['golden'])
library;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show Scaffold;
import 'package:stashly/ui/bau_segmented.dart';
import 'package:stashly/ui/bau_stepper.dart';
import 'package:stashly/ui/bau_switch.dart';
import 'package:stashly/ui/bau_text_field.dart';
import 'package:stashly/ui/slot_grid.dart';
import 'package:stashly/ui/status_toggle.dart';
import 'package:stashly/ui/tokens.dart';

import '../support/host.dart';

void main() {
  testWidgets('bau_form_widgets_gallery_golden', (tester) async {
    tester.view.physicalSize = const Size(390, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final money = TextEditingController(text: '1.250.000');
    await tester.pumpWidget(
      host(
        Padding(
          padding: const EdgeInsets.all(BauSpace.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: BauSpace.md,
            children: [
              BauTextField(
                label: 'Nominal',
                kind: BauFieldKind.money,
                controller: money,
                helperText: 'Maksimal Rp 1.000.000.000',
              ),
              const BauTextField(
                label: 'Nama target',
                errorText: 'Nama wajib diisi',
              ),
              BauTextField(
                label: 'Kode undangan',
                kind: BauFieldKind.code6,
                controller: TextEditingController(text: 'BAL2K9'),
              ),
              BauSegmented<String>(
                options: const {'d': 'Harian', 'w': 'Mingguan'},
                value: 'd',
                onChanged: (_) {},
              ),
              BauStepper(value: 6, onChanged: (_) {}),
              BauSwitch(label: 'Pengingat H-3', value: true, onChanged: (_) {}),
              const BauSwitch(
                label: 'Auto-renew',
                value: false,
                onChanged: null,
              ),
              Row(
                spacing: BauSpace.sm,
                children: [
                  StatusToggle(status: PayStatus.paid, onPressed: () {}),
                  StatusToggle(status: PayStatus.unpaid, onPressed: () {}),
                  const StatusToggle(status: PayStatus.paid, isHost: true),
                ],
              ),
              const SlotGrid(
                slots: [
                  SlotCell.filled('Raka', PayStatus.paid),
                  SlotCell.filled('Dewi', PayStatus.unpaid),
                  SlotCell.filled('Ayu', PayStatus.paid),
                  SlotCell.empty(),
                  SlotCell.empty(),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    await expectLater(
      find.byType(Scaffold),
      matchesGoldenFile('goldens/bau_forms.png'),
    );
  });
}
