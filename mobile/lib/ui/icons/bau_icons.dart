// Ikon geometris digambar dengan CustomPainter (tanpa paket SVG; mobile-plan §2.10).
import 'package:flutter/widgets.dart';

import '../tokens.dart';

enum BauIconKind { home, goals, radar, coSave, plus }

class BauIcon extends StatelessWidget {
  const BauIcon(
    this.kind, {
    super.key,
    this.size = 24,
    this.color = BauColors.ink,
  });

  final BauIconKind kind;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: CustomPaint(
        size: Size.square(size),
        painter: _IconPainter(kind, color),
      ),
    );
  }
}

class _IconPainter extends CustomPainter {
  _IconPainter(this.kind, this.color);

  final BauIconKind kind;
  final Color color;

  @override
  void paint(Canvas canvas, Size s) {
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = s.width / 12
      ..strokeJoin = StrokeJoin.miter;
    final fill = Paint()..color = color;
    final u = s.width / 24;
    switch (kind) {
      case BauIconKind.home:
        canvas.drawPath(
          Path()
            ..moveTo(3 * u, 11 * u)
            ..lineTo(12 * u, 3 * u)
            ..lineTo(21 * u, 11 * u)
            ..lineTo(21 * u, 21 * u)
            ..lineTo(3 * u, 21 * u)
            ..close(),
          stroke,
        );
      case BauIconKind.goals:
        canvas.drawCircle(Offset(12 * u, 12 * u), 9 * u, stroke);
        canvas.drawCircle(Offset(12 * u, 12 * u), 4 * u, fill);
      case BauIconKind.radar:
        canvas.drawCircle(Offset(12 * u, 12 * u), 9 * u, stroke);
        canvas.drawLine(Offset(12 * u, 12 * u), Offset(19 * u, 7 * u), stroke);
        canvas.drawCircle(Offset(12 * u, 12 * u), 1.5 * u, fill);
      case BauIconKind.coSave:
        canvas.drawRect(Rect.fromLTWH(3 * u, 12 * u, 8 * u, 8 * u), stroke);
        canvas.drawCircle(Offset(16 * u, 8 * u), 4 * u, stroke);
        canvas.drawPath(
          Path()
            ..moveTo(13 * u, 21 * u)
            ..lineTo(21 * u, 21 * u)
            ..lineTo(17 * u, 14 * u)
            ..close(),
          fill,
        );
      case BauIconKind.plus:
        final p = Paint()
          ..color = color
          ..strokeWidth = s.width / 8;
        canvas.drawLine(Offset(12 * u, 4 * u), Offset(12 * u, 20 * u), p);
        canvas.drawLine(Offset(4 * u, 12 * u), Offset(20 * u, 12 * u), p);
    }
  }

  @override
  bool shouldRepaint(_IconPainter old) =>
      old.kind != kind || old.color != color;
}
