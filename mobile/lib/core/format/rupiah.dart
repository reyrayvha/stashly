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

/// Nominal ringkas untuk ruang sempit (VLT-024): `850rb`, `1,65jt`, `2,00jt`, `1,25M`. Dibulatkan ke bawah
/// (tidak pernah melebihi nilai asli). Di bawah seribu ditulis apa adanya; negatif diberi tanda minus.
String formatCompactRupiah(int amount) {
  if (amount < 0) return '-${formatCompactRupiah(-amount)}';
  String scaled(int divisor, String unit) {
    final hundredths = amount * 100 ~/ divisor;
    return '${hundredths ~/ 100},${(hundredths % 100).toString().padLeft(2, '0')}$unit';
  }

  if (amount >= 1000000000) return scaled(1000000000, 'M');
  if (amount >= 1000000) return scaled(1000000, 'jt');
  if (amount >= 1000) return '${amount ~/ 1000}rb';
  return '$amount';
}
