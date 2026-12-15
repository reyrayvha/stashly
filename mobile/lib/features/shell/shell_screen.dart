import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart' show Scaffold;

import '../../core/auth/auth_providers.dart';
import '../../ui/bau_app_bar.dart';
import '../../ui/bau_bottom_nav.dart';
import '../../ui/icons/bau_icons.dart';
import '../home/home_providers.dart';
import '../../core/push/push_providers.dart';
import '../../ui/bau_toast.dart';
import '../notifications/notification_prompt.dart';
import 'quick_add_sheet.dart';

/// Rangka 4 tab dengan bottom nav Bauhaus. Tombol `+` membuka sheet tambah baru.
class ShellScreen extends ConsumerWidget {
  const ShellScreen({super.key, required this.shell});

  final StatefulNavigationShell shell;

  static const _items = [
    BauNavItem('Home', BauIconKind.home),
    BauNavItem('Goals', BauIconKind.goals),
    BauNavItem('Radar', BauIconKind.radar),
    BauNavItem('Co-Save', BauIconKind.coSave),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen(notificationPromptProvider, (_, _) {
      // Tunggu transisi layar (mis. ke detail brankas yang baru dibuka) selesai; sheet yang terbuka
      // lebih dulu akan ikut tergantikan oleh navigasi yang masih berjalan.
      Future<void>.delayed(const Duration(milliseconds: 700), () {
        if (context.mounted) maybeAskNotificationPermission(context, ref);
      });
    });
    ref.listen(foregroundPushProvider, (_, next) {
      final m = next.value;
      if (m == null) return;
      final text = [m.title, m.body].whereType<String>().join('. ');
      if (text.isNotEmpty) showBauToast(context, text);
    });
    return Scaffold(
      body: Column(
        children: [
          BauAppBar(
            onProfile: () => context.push('/settings'),
            profileName:
                ref.watch(authStateProvider).value?.displayName ??
                ref.watch(authStateProvider).value?.email,
          ),
          Expanded(child: shell),
        ],
      ),
      bottomNavigationBar: BauBottomNav(
        items: _items,
        currentIndex: shell.currentIndex,
        onTap: (i) {
          // Home memuat ulang saat dibuka, supaya total mengikuti perubahan di tab lain.
          if (i == 0) ref.invalidate(dashboardProvider);
          shell.goBranch(i, initialLocation: i == shell.currentIndex);
        },
        onQuickAdd: () => showQuickAddSheet(context),
      ),
    );
  }
}
