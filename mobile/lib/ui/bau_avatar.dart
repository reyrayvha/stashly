import 'package:flutter/widgets.dart';

import 'tokens.dart';

/// Kontrak `Accent` dan `Shape` (VLT-023).
enum AvatarAccent { blue, red, yellow, black }

enum AvatarShape { square, circle, triangle }

(Color, Color) accentColors(AvatarAccent a) => switch (a) {
  AvatarAccent.blue => (BauColors.cobalt, BauColors.onCobalt),
  AvatarAccent.red => (BauColors.signalRed, BauColors.onSignalRed),
  AvatarAccent.yellow => (BauColors.cadmium, BauColors.onCadmium),
  AvatarAccent.black => (BauColors.ink, BauColors.onInk),
};

/// Avatar geometris: bentuk x aksen + inisial. Ukuran 32 atau 40.
class BauAvatar extends StatelessWidget {
  const BauAvatar({
    super.key,
    required this.name,
    required this.accent,
    required this.shape,
    this.size = 40,
  });

  final String name;
  final AvatarAccent accent;
  final AvatarShape shape;
  final double size;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = accentColors(accent);
    final initial = name.trim().isEmpty
        ? '?'
        : name.trim().characters.first.toUpperCase();
    final label = Text(
      initial,
      style: BauText.labelLg.copyWith(
        color: fg,
        fontSize: size * 0.4,
        letterSpacing: 0,
      ),
    );
    Widget body = switch (shape) {
      AvatarShape.square => Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: bg,
          border: Border.all(color: BauColors.ink, width: BauShape.border),
        ),
        child: label,
      ),
      AvatarShape.circle => Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: bg,
          shape: BoxShape.circle,
          border: Border.all(color: BauColors.ink, width: BauShape.border),
        ),
        child: label,
      ),
      AvatarShape.triangle => SizedBox.square(
        dimension: size,
        child: CustomPaint(
          painter: _TrianglePainter(bg),
          child: Align(alignment: const Alignment(0, 0.45), child: label),
        ),
      ),
    };
    return Semantics(
      label: name,
      image: true,
      child: ExcludeSemantics(child: body),
    );
  }
}

class _TrianglePainter extends CustomPainter {
  _TrianglePainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size s) {
    final path = Path()
      ..moveTo(s.width / 2, 0)
      ..lineTo(s.width, s.height)
      ..lineTo(0, s.height)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
    canvas.drawPath(
      path,
      Paint()
        ..color = BauColors.ink
        ..style = PaintingStyle.stroke
        ..strokeWidth = BauShape.border
        ..strokeJoin = StrokeJoin.miter,
    );
  }

  @override
  bool shouldRepaint(_TrianglePainter old) => old.color != color;
}

class AvatarMember {
  const AvatarMember(this.name, this.accent, this.shape);
  final String name;
  final AvatarAccent accent;
  final AvatarShape shape;
}

/// Tumpukan avatar: maksimal 4 terlihat, sisanya `+n` (HOME-031).
class AvatarStack extends StatelessWidget {
  const AvatarStack({
    super.key,
    required this.members,
    this.max = 4,
    this.size = 32,
  });

  final List<AvatarMember> members;
  final int max;
  final double size;

  @override
  Widget build(BuildContext context) {
    final shown = members.take(max).toList();
    final extra = members.length - shown.length;
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: BauSpace.xs,
      children: [
        for (final m in shown)
          BauAvatar(name: m.name, accent: m.accent, shape: m.shape, size: size),
        if (extra > 0)
          Semantics(
            label: 'dan $extra lainnya',
            child: ExcludeSemantics(
              child: Container(
                width: size,
                height: size,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: BauColors.card,
                  border: Border.all(
                    color: BauColors.ink,
                    width: BauShape.border,
                  ),
                ),
                child: Text('+$extra', style: BauText.labelSm),
              ),
            ),
          ),
      ],
    );
  }
}
