import 'package:flutter/widgets.dart';

import 'bau_avatar.dart';
import 'tokens.dart';

/// Penanda bentuk x aksen untuk target/langganan (kontrak `Accent` dan `Shape`). Tanpa inisial.
class AccentShape extends StatelessWidget {
  const AccentShape({
    super.key,
    required this.accent,
    required this.shape,
    this.size = 20,
  });

  final AvatarAccent accent;
  final AvatarShape shape;
  final double size;

  @override
  Widget build(BuildContext context) {
    final (bg, _) = accentColors(accent);
    return ExcludeSemantics(
      child: switch (shape) {
        AvatarShape.square => Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: bg,
            border: Border.all(color: BauColors.ink, width: BauShape.border),
          ),
        ),
        AvatarShape.circle => Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: bg,
            shape: BoxShape.circle,
            border: Border.all(color: BauColors.ink, width: BauShape.border),
          ),
        ),
        AvatarShape.triangle => SizedBox.square(
          dimension: size,
          child: CustomPaint(painter: _Tri(bg)),
        ),
      },
    );
  }
}

class _Tri extends CustomPainter {
  _Tri(this.color);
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
        ..strokeWidth = BauShape.border,
    );
  }

  @override
  bool shouldRepaint(_Tri old) => old.color != color;
}
