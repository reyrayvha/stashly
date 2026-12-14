/// Format uang: `Rp 1.250.000` (spasi setelah Rp, titik ribuan, tanpa desimal).
/// Uang selalu `int` Rupiah utuh, tidak pernah double.
String formatRupiah(int amount) {
  final digits = _group(amount.abs());
  return amount < 0 ? '-Rp $digits' : 'Rp $digits';
}

/// Bertanda untuk ledger: `+Rp 300.000`, `-Rp 50.000`. Nol tampil tanpa tanda.
String formatRupiahSigned(int amount) {
  if (amount == 0) return formatRupiah(0);
  return amount > 0 ? '+${formatRupiah(amount)}' : formatRupiah(amount);
}

String _group(int n) {
  final s = n.toString();
  final out = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) out.write('.');
    out.write(s[i]);
  }
  return out.toString();
}
