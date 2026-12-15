import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show TextField;
import 'package:stashly/ui/bau_segmented.dart';
import 'package:stashly/ui/bau_stepper.dart';
import 'package:stashly/ui/bau_switch.dart';
import 'package:stashly/ui/bau_text_field.dart';
import 'package:stashly/ui/icons/bau_icons.dart';
import 'package:stashly/ui/tokens.dart';
import 'package:stashly/core/format/input_formatters.dart';

import '../support/host.dart';

void main() {
  testWidgets('text_field_money_shows_rp_prefix_and_dots_while_typing', (
    tester,
  ) async {
    final c = TextEditingController();
    await tester.pumpWidget(
      host(
        BauTextField(label: 'Nominal', kind: BauFieldKind.money, controller: c),
      ),
    );
    await tester.enterText(find.byType(TextField), '1250000');
    expect(c.text, '1.250.000');
    expect(parseRupiah(c.text), 1250000);
    expect(find.text('Rp'), findsOneWidget);
    expect(find.text('NOMINAL'), findsOneWidget);
  });

  testWidgets(
    'text_field_error_has_icon_text_and_error_border_not_color_only',
    (tester) async {
      await tester.pumpWidget(
        host(const BauTextField(label: 'Nama', errorText: 'Nama wajib diisi')),
      );
      expect(find.text('Nama wajib diisi'), findsOneWidget);
      final icons = tester.widgetList<BauIcon>(find.byType(BauIcon));
      expect(icons.single.kind, BauIconKind.warning);
      final box = tester
          .widgetList<Container>(find.byType(Container))
          .map((c) => c.decoration)
          .whereType<BoxDecoration>()
          .where(
            (d) =>
                d.border is Border &&
                (d.border! as Border).top.color == BauColors.error,
          );
      expect(box, isNotEmpty);
    },
  );

  testWidgets('text_field_code6_uppercases_and_limits', (tester) async {
    final c = TextEditingController();
    await tester.pumpWidget(
      host(
        BauTextField(label: 'Kode', kind: BauFieldKind.code6, controller: c),
      ),
    );
    await tester.enterText(find.byType(TextField), 'bal2k9zz');
    expect(c.text, 'BAL2K9');
  });

  testWidgets('text_field_disabled_blocks_input', (tester) async {
    final c = TextEditingController();
    await tester.pumpWidget(
      host(BauTextField(label: 'Nama', enabled: false, controller: c)),
    );
    expect(tester.widget<TextField>(find.byType(TextField)).enabled, isFalse);
  });

  testWidgets('GOAL-024 segmented_selects_option_and_marks_selected', (
    tester,
  ) async {
    final h = tester.ensureSemantics();
    String v = 'daily';
    await tester.pumpWidget(
      host(
        StatefulBuilder(
          builder: (_, set) => BauSegmented<String>(
            options: const {'daily': 'Harian', 'weekly': 'Mingguan'},
            value: v,
            onChanged: (x) => set(() => v = x),
          ),
        ),
      ),
    );
    expect(
      tester.getSemantics(find.bySemanticsLabel('Harian')),
      isSemantics(isSelected: true, isButton: true),
    );
    await tester.tap(find.text('MINGGUAN'));
    await tester.pump();
    expect(v, 'weekly');
    expect(
      tester.getSemantics(find.bySemanticsLabel('Mingguan')),
      isSemantics(isSelected: true, isButton: true),
    );
    expect(tester.getSize(find.text('HARIAN')).height, lessThan(48));
    expect(
      tester.getSize(find.byType(BauSegmented<String>)).height,
      greaterThanOrEqualTo(48),
    );
    h.dispose();
  });

  testWidgets('FAM-001 stepper_respects_min_2_max_10', (tester) async {
    var v = 2;
    await tester.pumpWidget(
      host(
        StatefulBuilder(
          builder: (_, set) =>
              BauStepper(value: v, onChanged: (x) => set(() => v = x)),
        ),
      ),
    );
    await tester.tap(find.bySemanticsLabel('Kurangi'));
    await tester.pump();
    expect(v, 2, reason: 'min');
    await tester.tap(find.bySemanticsLabel('Tambah'));
    await tester.pump();
    expect(v, 3);
    v = 10;
    await tester.pumpWidget(
      host(
        StatefulBuilder(
          builder: (_, set) =>
              BauStepper(value: v, onChanged: (x) => set(() => v = x)),
        ),
      ),
    );
    await tester.tap(find.bySemanticsLabel('Tambah'));
    await tester.pump();
    expect(v, 10, reason: 'max');
  });

  testWidgets('a11y_stepper_buttons_are_48', (tester) async {
    await tester.pumpWidget(host(BauStepper(value: 5, onChanged: (_) {})));
    expect(tester.getSize(find.bySemanticsLabel('Tambah')), const Size(48, 48));
  });

  testWidgets('switch_toggles_and_exposes_toggled_state', (tester) async {
    final h = tester.ensureSemantics();
    var on = false;
    await tester.pumpWidget(
      host(
        StatefulBuilder(
          builder: (_, set) => BauSwitch(
            label: 'Notifikasi',
            value: on,
            onChanged: (x) => set(() => on = x),
          ),
        ),
      ),
    );
    expect(find.text('OFF'), findsOneWidget);
    await tester.tap(find.text('Notifikasi'));
    await tester.pump();
    expect(on, isTrue);
    expect(find.text('ON'), findsOneWidget);
    expect(
      tester.getSemantics(find.bySemanticsLabel('Notifikasi')),
      isSemantics(isToggled: true, hasToggledState: true),
    );
    h.dispose();
  });
}
