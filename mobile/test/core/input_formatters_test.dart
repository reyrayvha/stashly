import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stashly/core/format/input_formatters.dart';

TextEditingValue _type(TextInputFormatter f, String from, String to) => f
    .formatEditUpdate(TextEditingValue(text: from), TextEditingValue(text: to));

void main() {
  final money = RupiahInputFormatter();

  test('money_formats_thousands_live_and_keeps_caret_at_end', () {
    expect(_type(money, '', '1').text, '1');
    expect(_type(money, '1', '1000').text, '1.000');
    final v = _type(money, '125.000', '1250000');
    expect(v.text, '1.250.000');
    expect(v.selection.baseOffset, 9);
  });

  test('money_ignores_non_digits_and_empties_cleanly', () {
    expect(_type(money, '', 'Rp 5a0').text, '50');
    expect(_type(money, '5', '').text, '');
    expect(_type(money, '', '0012').text, '12', reason: 'nol di depan dibuang');
  });

  test('money_rejects_values_over_max', () {
    const old = TextEditingValue(text: '1.000.000.000');
    expect(
      money.formatEditUpdate(old, const TextEditingValue(text: '10000000000')),
      old,
    );
  });

  test('parse_rupiah_returns_whole_rupiah_or_null', () {
    expect(parseRupiah('1.250.000'), 1250000);
    expect(parseRupiah(''), isNull);
    expect(parseRupiah('abc'), isNull);
  });

  test('VLT-002 invite_code_uppercases_and_drops_ambiguous_chars_max_6', () {
    final f = InviteCodeFormatter();
    expect(_type(f, '', 'ab2k9x').text, 'AB2K9X');
    expect(
      _type(f, '', 'oO0iI1l').text,
      'L',
      reason: 'O/0/I/1 tidak ada di alfabet; huruf L valid',
    );
    expect(_type(f, '', 'ABCDEFGH').text.length, 6);
  });
}
