import 'package:flutter/widgets.dart';

import '../core/format/rupiah.dart';
import 'tokens.dart';

enum RupiahStyle { full, signed }

/// Semua nominal tampil lewat widget ini (angka tabular, format `Rp 1.250.000`).
class RupiahText extends StatelessWidget {
  const RupiahText(
    this.amount, {
    super.key,
    this.style = BauText.titleMd,
    this.mode = RupiahStyle.full,
  });

  final int amount;
  final TextStyle style;
  final RupiahStyle mode;

  @override
  Widget build(BuildContext context) {
    final text = mode == RupiahStyle.signed
        ? formatRupiahSigned(amount)
        : formatRupiah(amount);
    return Text(text, style: style);
  }
}
