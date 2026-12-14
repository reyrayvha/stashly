// Kontras WCAG 2.1 AA untuk pasangan warna yang dipakai app (docs/mobile-plan.md §3.5).
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:stashly/ui/tokens.dart';

double _lin(double c) =>
    c <= 0.03928 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4).toDouble();

double _lum(Color c) =>
    0.2126 * _lin(c.r) + 0.7152 * _lin(c.g) + 0.0722 * _lin(c.b);

double contrast(Color a, Color b) {
  final la = _lum(a), lb = _lum(b);
  final hi = math.max(la, lb), lo = math.min(la, lb);
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  test('a11y_text_pairs_meet_aa_4_5', () {
    final pairs = <String, (Color, Color)>{
      'ink/paper': (BauColors.ink, BauColors.paper),
      'ink/card': (BauColors.ink, BauColors.card),
      'onCobalt/cobalt': (BauColors.onCobalt, BauColors.cobalt),
      'onSignalRed/signalRed': (BauColors.onSignalRed, BauColors.signalRed),
      'onCadmium/cadmium': (BauColors.onCadmium, BauColors.cadmium),
      'onInk/ink': (BauColors.onInk, BauColors.ink),
      'error/paper': (BauColors.error, BauColors.paper),
      'onError/error': (BauColors.onError, BauColors.error),
      'onSurfaceVariant/paper': (BauColors.onSurfaceVariant, BauColors.paper),
      'ink/tertiaryContainer': (BauColors.ink, BauColors.tertiaryContainer),
    };
    for (final e in pairs.entries) {
      expect(
        contrast(e.value.$1, e.value.$2),
        greaterThanOrEqualTo(4.5),
        reason: e.key,
      );
    }
  });

  test('a11y_signal_red_as_text_on_paper_fails_so_error_token_exists', () {
    expect(contrast(BauColors.signalRed, BauColors.paper), lessThan(4.5));
    expect(
      contrast(BauColors.error, BauColors.paper),
      greaterThanOrEqualTo(4.5),
    );
  });
}
