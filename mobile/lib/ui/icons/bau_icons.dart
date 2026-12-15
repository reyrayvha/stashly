// Ikon geometris digambar dengan CustomPainter (tanpa paket SVG; mobile-plan §2.10).
import 'package:flutter/widgets.dart';

import '../tokens.dart';

enum BauIconKind {
  home,
  goals,
  radar,
  coSave,
  plus,
  check,
  cross,
  warning,
  profile,
  arrow,
  back,
  chevron,
  familyPlan,
}

class BauIcon extends StatelessWidget {
  const BauIcon(
    this.kind, {
    super.key,
    this.size = 24,
    this.color = BauColors.ink,
    this.filled = false,
  });

  final BauIconKind kind;
  final double size;
  final Color color;

  /// Versi terisi untuk tab aktif (home, goals, co-save).
  final bool filled;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: CustomPaint(
        size: Size.square(size),
        painter: _IconPainter(kind, color, filled),
      ),
    );
  }
}

class _IconPainter extends CustomPainter {
  _IconPainter(this.kind, this.color, this.filled);

  final BauIconKind kind;
  final Color color;
  final bool filled;

  @override
  void paint(Canvas canvas, Size s) {
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = s.width / 12
      ..strokeJoin = StrokeJoin.miter;
    final fill = Paint()..color = color;
    final u = s.width / 24;
    final thin = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2 * u;
    switch (kind) {
      case BauIconKind.home:
        final roof = Path()
          ..moveTo(12 * u, 3 * u)
          ..lineTo(3 * u, 11 * u)
          ..lineTo(21 * u, 11 * u)
          ..close();
        if (filled) canvas.drawPath(roof, fill);
        canvas.drawPath(roof, thin);
        canvas.drawRect(Rect.fromLTWH(5 * u, 11 * u, 14 * u, 10 * u), thin);
      case BauIconKind.goals:
        for (final (x, y) in [(4, 13), (10, 9), (16, 4)]) {
          final bar = Rect.fromLTWH(x * u, y * u, 4 * u, (20 - y) * u);
          if (filled) canvas.drawRect(bar, fill);
          canvas.drawRect(bar, thin);
        }
      case BauIconKind.radar:
        canvas.drawCircle(Offset(12 * u, 12 * u), 8 * u, thin);
        canvas.drawCircle(Offset(12 * u, 12 * u), 3 * u, fill);
        canvas.drawCircle(Offset(12 * u, 12 * u), 3 * u, thin);
        canvas.drawLine(Offset(12 * u, 12 * u), Offset(18 * u, 6 * u), thin);
      case BauIconKind.coSave:
        if (filled) canvas.drawCircle(Offset(9 * u, 12 * u), 5 * u, fill);
        canvas.drawCircle(Offset(9 * u, 12 * u), 5 * u, thin);
        canvas.drawRect(Rect.fromLTWH(13 * u, 7 * u, 8 * u, 10 * u), thin);
      case BauIconKind.profile:
        canvas.drawCircle(Offset(12 * u, 8 * u), 4 * u, fill);
        canvas.drawCircle(Offset(12 * u, 8 * u), 4 * u, thin);
        canvas.drawPath(
          Path()
            ..moveTo(4 * u, 20 * u)
            ..cubicTo(4 * u, 16 * u, 7.5 * u, 14 * u, 12 * u, 14 * u)
            ..cubicTo(16.5 * u, 14 * u, 20 * u, 16 * u, 20 * u, 20 * u),
          thin..strokeCap = StrokeCap.square,
        );
      case BauIconKind.arrow:
        canvas.drawPath(
          Path()
            ..moveTo(5 * u, 12 * u)
            ..lineTo(19 * u, 12 * u)
            ..moveTo(13 * u, 6 * u)
            ..lineTo(19 * u, 12 * u)
            ..lineTo(13 * u, 18 * u),
          stroke..strokeWidth = 2.5 * u,
        );
      case BauIconKind.back:
        canvas.drawPath(
          Path()
            ..moveTo(19 * u, 12 * u)
            ..lineTo(5 * u, 12 * u)
            ..moveTo(11 * u, 6 * u)
            ..lineTo(5 * u, 12 * u)
            ..lineTo(11 * u, 18 * u),
          stroke..strokeWidth = 2.5 * u,
        );
      case BauIconKind.chevron:
        canvas.drawPath(
          Path()
            ..moveTo(9 * u, 6 * u)
            ..lineTo(15 * u, 12 * u)
            ..lineTo(9 * u, 18 * u),
          stroke..strokeWidth = 2.5 * u,
        );
      case BauIconKind.familyPlan:
        // Empat slot: kuning dan merah terisi, dua lainnya kosong.
        for (final (x, y, c) in [
          (3, 3, BauColors.cadmium),
          (13, 3, null),
          (3, 13, null),
          (13, 13, BauColors.signalRed),
        ]) {
          final r = Rect.fromLTWH(x * u, y * u, 8 * u, 8 * u);
          if (c != null) canvas.drawRect(r, Paint()..color = c);
          canvas.drawRect(r, thin);
        }
      case BauIconKind.plus:
        final p = Paint()
          ..color = color
          ..strokeWidth = 2.8 * u;
        canvas.drawLine(Offset(12 * u, 5 * u), Offset(12 * u, 19 * u), p);
        canvas.drawLine(Offset(5 * u, 12 * u), Offset(19 * u, 12 * u), p);
      case BauIconKind.check:
        canvas.drawPath(
          Path()
            ..moveTo(4 * u, 13 * u)
            ..lineTo(10 * u, 19 * u)
            ..lineTo(20 * u, 6 * u),
          stroke..strokeWidth = s.width / 7,
        );
      case BauIconKind.cross:
        final c = stroke..strokeWidth = s.width / 7;
        canvas.drawLine(Offset(5 * u, 5 * u), Offset(19 * u, 19 * u), c);
        canvas.drawLine(Offset(19 * u, 5 * u), Offset(5 * u, 19 * u), c);
      case BauIconKind.warning:
        canvas.drawPath(
          Path()
            ..moveTo(12 * u, 3 * u)
            ..lineTo(22 * u, 21 * u)
            ..lineTo(2 * u, 21 * u)
            ..close(),
          stroke,
        );
        canvas.drawLine(Offset(12 * u, 9 * u), Offset(12 * u, 15 * u), stroke);
        canvas.drawCircle(Offset(12 * u, 18 * u), 1 * u, fill);
    }
  }

  @override
  bool shouldRepaint(_IconPainter old) =>
      old.kind != kind || old.color != color || old.filled != filled;
}

/// Logo Stashly (mockup home.html): persegi kobalt, lingkaran merah, segitiga kuning.
class BauLogo extends StatelessWidget {
  const BauLogo({super.key, this.size = 32});

  final double size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CustomPaint(size: Size.square(size), painter: const _LogoPainter()),
  );
}

class _LogoPainter extends CustomPainter {
  const _LogoPainter();

  @override
  void paint(Canvas canvas, Size s) {
    final u = s.width / 32;
    final line = Paint()
      ..color = BauColors.ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2 * u;
    final square = Rect.fromLTWH(u, u, 14 * u, 14 * u);
    canvas.drawRect(square, Paint()..color = BauColors.cobalt);
    canvas.drawRect(square, line);
    final center = Offset(24 * u, 8 * u);
    canvas.drawCircle(center, 7 * u, Paint()..color = BauColors.signalRed);
    canvas.drawCircle(center, 7 * u, line);
    final triangle = Path()
      ..moveTo(u, 31 * u)
      ..lineTo(16 * u, 17 * u)
      ..lineTo(31 * u, 31 * u)
      ..close();
    canvas.drawPath(triangle, Paint()..color = BauColors.cadmium);
    canvas.drawPath(triangle, line);
  }

  @override
  bool shouldRepaint(_LogoPainter old) => false;
}
