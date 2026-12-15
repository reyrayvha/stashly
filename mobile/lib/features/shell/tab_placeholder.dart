import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart' show Scaffold;

import '../../ui/bau_app_bar.dart';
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

/// Layar penuh sementara untuk tujuan yang belum dikerjakan (mis. Family Plan sampai T004-10).
class ComingSoonScreen extends StatelessWidget {
  const ComingSoonScreen(this.title, {super.key});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: [
          BauAppBar(
            title: title,
            onBack: () =>
                context.canPop() ? context.pop() : context.go('/home'),
          ),
          Expanded(
            child: Center(
              child: EmptyState(
                title: title,
                message: 'Layar ini belum tersedia.',
              ),
            ),
          ),
        ],
      ),
    );
  }
}
