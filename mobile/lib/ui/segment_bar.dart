import 'package:flutter/widgets.dart';

import 'tokens.dart';

/// Hitung isi segmen sesuai GOAL-030: segmen penuh = floor(percent / 10) berwarna aksen,
/// ditambah satu segmen kuning bila percent % 10 > 0. [percent] dibatasi 0..100.
({int full, bool partial}) segmentFill(int percent, {int segments = 10}) {
  final p = percent.clamp(0, 100);
  final step = 100 ~/ segments;
  return (full: p ~/ step, partial: p % step > 0);
}

/// Progress bar bersegmen (tetap 10 segmen untuk target; GOAL-030).
class SegmentBar extends StatelessWidget {
  const SegmentBar({
    super.key,
    required this.percent,
    this.accent = BauColors.cobalt,
    this.segments = 10,
  });

  final int percent;
  final Color accent;
  final int segments;

  @override
  Widget build(BuildContext context) {
    final fill = segmentFill(percent, segments: segments);
    final p = percent.clamp(0, 100);
    return Semantics(
      label: 'Progres $p persen',
      child: ExcludeSemantics(
        child: Container(
          height: 20,
          decoration: BoxDecoration(
            color: BauColors.paper,
            border: Border.all(color: BauColors.ink, width: BauShape.border),
          ),
          child: Row(
            children: [
              for (var i = 0; i < segments; i++)
                Expanded(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: i < fill.full
                          ? accent
                          : (i == fill.full && fill.partial
                                ? BauColors.cadmium
                                : BauColors.paper),
                      border: i == 0
                          ? null
                          : const Border(
                              left: BorderSide(
                                color: BauColors.ink,
                                width: BauShape.border,
                              ),
                            ),
                    ),
                    child: const SizedBox.expand(),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
