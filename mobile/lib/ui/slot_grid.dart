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

/// Grid slot (FAM-025): selebar kartu. LUNAS kobalt + centang, BELUM merah sinyal + silang, kosong netral `-`.
/// Penanda bentuk (centang/silang/strip) menjaga status terbaca tanpa warna.
class SlotGrid extends StatelessWidget {
  const SlotGrid({super.key, required this.slots, this.columns = 6});

  final List<SlotCell> slots;

  /// Jumlah sel paling banyak per baris; sisanya turun ke baris berikutnya.
  final int columns;

  @override
  Widget build(BuildContext context) {
    const line = BorderSide(color: BauColors.ink, width: BauShape.border);
    return Column(
      children: [
        for (var row = 0; row < slots.length; row += columns)
          DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: BoxDecoration(
              border: row == 0 ? null : const Border(top: line),
            ),
            child: Row(
              children: [
                for (var i = row; i < row + columns && i < slots.length; i++)
                  Expanded(
                    child: DecoratedBox(
                      position: DecorationPosition.foreground,
                      decoration: BoxDecoration(
                        border: i == row ? null : const Border(left: line),
                      ),
                      child: _Cell(
                        slot: slots[i],
                        index: i + 1,
                        // Label `S1` hanya untuk grid pendek (mockup family-plan.html).
                        label: slots.length <= 4 ? 'S${i + 1}' : '${i + 1}',
                      ),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class _Cell extends StatelessWidget {
  const _Cell({required this.slot, required this.index, required this.label});

  final SlotCell slot;
  final int index;
  final String label;

  @override
  Widget build(BuildContext context) {
    final String semantic;
    final Widget mark;
    final Color bg;
    if (slot.isEmpty) {
      bg = BauColors.paper;
      semantic = 'Slot $index kosong';
      mark = Text(
        '-',
        style: BauText.labelSm.copyWith(color: BauColors.onSurfaceVariant),
      );
    } else {
      final (b, fg, status, icon) = payStatusStyle(slot.status!);
      bg = b;
      semantic = '${slot.name}, $status';
      // Pelat polos di belakang label supaya tetap terbaca di atas arsir.
      mark = ColoredBox(
        color: b,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 3),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: BauSpace.xs,
              children: [
                Text(label, style: BauText.labelSm.copyWith(color: fg)),
                BauIcon(icon, size: 12, color: fg),
              ],
            ),
          ),
        ),
      );
    }
    return Semantics(
      label: semantic,
      child: ExcludeSemantics(
        child: Container(
          height: label.startsWith('S') ? 40 : 32,
          alignment: Alignment.center,
          color: bg,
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
