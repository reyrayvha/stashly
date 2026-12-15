import 'package:flutter_test/flutter_test.dart';
import 'package:stashly/core/format/rupiah.dart';

void main() {
  test('format_rupiah_uses_dot_thousands_without_decimals', () {
    expect(formatRupiah(0), 'Rp 0');
    expect(formatRupiah(999), 'Rp 999');
    expect(formatRupiah(1000), 'Rp 1.000');
    expect(formatRupiah(1250000), 'Rp 1.250.000');
    expect(formatRupiah(14850000), 'Rp 14.850.000');
    expect(formatRupiah(1000000000), 'Rp 1.000.000.000');
  });

  test('format_rupiah_signed_for_ledger', () {
    expect(formatRupiahSigned(300000), '+Rp 300.000');
    expect(formatRupiahSigned(-50000), '-Rp 50.000');
    expect(formatRupiahSigned(0), 'Rp 0');
  });
}
