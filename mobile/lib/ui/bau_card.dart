import 'package:flutter/widgets.dart';

import 'tokens.dart';

enum BauCardVariant { flat, elevated }

/// Kartu Bauhaus: border 2 px ink, radius 0, bayangan keras pada varian elevated.
class BauCard extends StatelessWidget {
  const BauCard({
    super.key,
    required this.child,
    this.variant = BauCardVariant.flat,
    this.color = BauColors.card,
    this.padding = const EdgeInsets.all(BauSpace.lg),
  });

  final Widget child;
  final BauCardVariant variant;
  final Color color;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color,
        border: Border.all(color: BauColors.ink, width: BauShape.border),
        boxShadow: variant == BauCardVariant.elevated ? BauShadow.lg : null,
      ),
      child: Padding(padding: padding, child: child),
    );
  }
}
