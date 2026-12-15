import 'package:flutter/widgets.dart';

import 'tokens.dart';

/// Blok placeholder datar untuk state loading (tanpa shimmer: statis, ramah animasi-mati).
class SkeletonBlock extends StatelessWidget {
  const SkeletonBlock({super.key, this.width, this.height = 16});

  final double? width;
  final double height;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Memuat',
      child: ExcludeSemantics(
        child: Container(
          width: width,
          height: height,
          color: BauColors.surfaceContainer,
        ),
      ),
    );
  }
}
