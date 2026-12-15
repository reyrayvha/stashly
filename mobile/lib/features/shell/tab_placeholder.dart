import 'package:flutter/widgets.dart';

import '../../ui/empty_state.dart';
import '../../ui/tokens.dart';

/// Layar sementara untuk tab yang belum dikerjakan (Fase 2-7).
class TabPlaceholder extends StatelessWidget {
  const TabPlaceholder(this.name, {super.key});

  final String name;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: EmptyState(title: name, message: 'Layar ini belum tersedia.'),
    );
  }
}

class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const ColoredBox(
      color: BauColors.paper,
      child: Center(child: Text('STASHLY', style: BauText.headlineLg)),
    );
  }
}
