import 'package:flutter/widgets.dart';

import 'icons/bau_icons.dart';
import 'status_toggle.dart';
import 'tokens.dart';

/// Isi satu slot family plan. `null` status = slot kosong.
class SlotCell {
  const SlotCell.filled(this.name, this.status) : assert(name != '');
  const SlotCell.empty() : name = null, status = null;

  final String? name;
  final PayStatus? status;
  bool get isEmpty => name == null;
}

/// Grid slot (FAM-025): LUNAS kobalt + centang, BELUM merah sinyal + silang, kosong netral `-`.
/// Penanda bentuk (centang/silang/strip) menjaga status terbaca tanpa warna.
class SlotGrid extends StatelessWidget {
  const SlotGrid({super.key, required this.slots, this.columns = 5});

  final List<SlotCell> slots;
  final int columns;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: BauSpace.sm,
      runSpacing: BauSpace.sm,
      children: [
        for (var i = 0; i < slots.length; i++)
          _Cell(slot: slots[i], index: i + 1),
      ],
    );
  }
}

class _Cell extends StatelessWidget {
  const _Cell({required this.slot, required this.index});

  final SlotCell slot;
  final int index;

  @override
  Widget build(BuildContext context) {
    final String semantic;
    final Widget mark;
    final Color bg;
    if (slot.isEmpty) {
      bg = BauColors.surfaceContainer;
      semantic = 'Slot $index kosong';
      mark = Text(
        '-',
        style: BauText.headlineMd.copyWith(color: BauColors.onSurfaceVariant),
      );
    } else {
      final (b, fg, label, icon) = payStatusStyle(slot.status!);
      bg = b;
      semantic = '${slot.name}, $label';
      mark = BauIcon(icon, size: 20, color: fg);
    }
    return Semantics(
      label: semantic,
      child: ExcludeSemantics(
        child: Container(
          width: BauShape.minTouch,
          height: BauShape.minTouch,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: bg,
            border: Border.all(color: BauColors.ink, width: BauShape.border),
          ),
          child: slot.status == PayStatus.unpaid
              ? CustomPaint(
                  key: const ValueKey('slot-hatch'),
                  painter: const _HatchPainter(),
                  child: Center(child: mark),
                )
              : mark,
        ),
      ),
    );
  }
}

/// Arsir diagonal ink 45 derajat (1,5 px tiap 8 px) pada sel BELUM, penanda selain warna (D-11).
class _HatchPainter extends CustomPainter {
  const _HatchPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    final paint = Paint()
      ..color = BauColors.ink
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke;
    const gap = 8.0;
    for (var x = -size.height; x < size.width; x += gap) {
      canvas.drawLine(
        Offset(x, size.height),
        Offset(x + size.height, 0),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_HatchPainter old) => false;
}
