import 'package:flutter/widgets.dart';

import 'bau_button.dart';
import 'tokens.dart';

/// State kosong: ilustrasi geometris + judul + isi + aksi pertama (HOME-033).
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(BauSpace.xl),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ExcludeSemantics(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: BauSpace.sm,
              children: [
                Container(width: 32, height: 32, color: BauColors.cobalt),
                Container(
                  width: 32,
                  height: 32,
                  decoration: const BoxDecoration(
                    color: BauColors.signalRed,
                    shape: BoxShape.circle,
                  ),
                ),
                SizedBox(
                  width: 32,
                  height: 32,
                  child: CustomPaint(painter: _Tri()),
                ),
              ],
            ),
          ),
          const SizedBox(height: BauSpace.lg),
          Semantics(
            header: true,
            child: Text(
              title.toUpperCase(),
              style: BauText.headlineMd,
              textAlign: TextAlign.center,
            ),
          ),
          const SizedBox(height: BauSpace.sm),
          Text(message, style: BauText.bodyMd, textAlign: TextAlign.center),
          if (actionLabel != null) ...[
            const SizedBox(height: BauSpace.lg),
            BauButton(label: actionLabel!, onPressed: onAction),
          ],
        ],
      ),
    );
  }
}

class _Tri extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    canvas.drawPath(
      Path()
        ..moveTo(s.width / 2, 0)
        ..lineTo(s.width, s.height)
        ..lineTo(0, s.height)
        ..close(),
      Paint()..color = BauColors.cadmium,
    );
  }

  @override
  bool shouldRepaint(_Tri old) => false;
}
