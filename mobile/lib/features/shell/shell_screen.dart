import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart' show Scaffold;

import '../../ui/bau_app_bar.dart';
import '../../ui/bau_bottom_nav.dart';
import '../../ui/bau_toast.dart';
import '../../ui/icons/bau_icons.dart';

/// Rangka 4 tab dengan bottom nav Bauhaus. Tombol `+` baru berfungsi per tab di fase fitur.
class ShellScreen extends StatelessWidget {
  const ShellScreen({super.key, required this.shell});

  final StatefulNavigationShell shell;

  static const _items = [
    BauNavItem('Home', BauIconKind.home),
    BauNavItem('Goals', BauIconKind.goals),
    BauNavItem('Radar', BauIconKind.radar),
    BauNavItem('Co-Save', BauIconKind.coSave),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: [
          const BauAppBar(),
          Expanded(child: shell),
        ],
      ),
      bottomNavigationBar: BauBottomNav(
        items: _items,
        currentIndex: shell.currentIndex,
        onTap: (i) =>
            shell.goBranch(i, initialLocation: i == shell.currentIndex),
        onQuickAdd: () => showBauToast(context, 'Belum tersedia.'),
      ),
    );
  }
}
