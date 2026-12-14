import 'package:flutter/services.dart';

import 'rupiah.dart';

/// Nominal ditampilkan dengan titik ribuan saat mengetik; hanya digit diterima.
/// Mengembalikan teks tanpa awalan "Rp" (awalan dipasang oleh field).
class RupiahInputFormatter extends TextInputFormatter {
  RupiahInputFormatter({this.max = 1000000000});

  /// Batas atas (kontrak: setoran maks Rp 1.000.000.000). Digit tambahan ditolak.
  final int max;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final digits = newValue.text.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) return const TextEditingValue();
    final value = int.tryParse(digits);
    if (value == null || value > max) return oldValue;
    final text = formatRupiah(value).substring(3); // buang "Rp "
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}

/// Teks field nominal -> Rupiah utuh, atau null bila kosong.
int? parseRupiah(String text) {
  final digits = text.replaceAll(RegExp(r'[^0-9]'), '');
  return digits.isEmpty ? null : int.tryParse(digits);
}

/// Kode undangan: 6 karakter A-Z dan 2-9 tanpa O/0/I/1 (data-model.md), huruf besar otomatis.
class InviteCodeFormatter extends TextInputFormatter {
  static const alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final cleaned = newValue.text
        .toUpperCase()
        .split('')
        .where(alphabet.contains)
        .take(6)
        .join();
    return TextEditingValue(
      text: cleaned,
      selection: TextSelection.collapsed(offset: cleaned.length),
    );
  }
}
