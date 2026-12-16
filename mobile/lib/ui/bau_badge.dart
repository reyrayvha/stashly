import 'package:flutter/widgets.dart';

import 'tokens.dart';

enum BauBadgeTone { neutral, cobalt, red, yellow, ink, soft }

/// Lencana kecil: `2 AKTIF`, `H-3`, `HARI INI`, persen. Warna + teks (tidak hanya warna).
class BauBadge extends StatelessWidget {
  const BauBadge(
    this.label, {
    super.key,
    this.tone = BauBadgeTone.neutral,
    this.mono = false,
    this.borderColor,
    this.padding = const EdgeInsets.symmetric(
      horizontal: BauSpace.sm,
      vertical: BauSpace.xs,
    ),
  });

  final String label;
  final BauBadgeTone tone;
  final bool mono;

  /// Garis tepi selain ink, untuk lencana di atas latar hitam.
  final Color? borderColor;
  final EdgeInsets padding;

  (Color, Color) get _colors => switch (tone) {
    BauBadgeTone.neutral => (BauColors.paper, BauColors.ink),
    BauBadgeTone.cobalt => (BauColors.cobalt, BauColors.onCobalt),
    BauBadgeTone.red => (BauColors.signalRed, BauColors.onSignalRed),
    BauBadgeTone.yellow => (BauColors.cadmium, BauColors.onCadmium),
    BauBadgeTone.ink => (BauColors.ink, BauColors.onInk),
    BauBadgeTone.soft => (
      BauColors.primaryContainer,
      BauColors.onPrimaryContainer,
    ),
  };

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = _colors;
    final base = mono ? BauText.mono.copyWith(fontSize: 12) : BauText.labelSm;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: bg,
        border: Border.all(
          color: borderColor ?? BauColors.ink,
          width: BauShape.border,
        ),
      ),
      child: Padding(
        padding: padding,
        child: Text(label, style: base.copyWith(color: fg)),
      ),
    );
  }
}
