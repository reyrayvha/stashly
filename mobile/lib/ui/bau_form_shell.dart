import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart' show Scaffold;

import 'bau_app_bar.dart';

/// Keluar dari form/detail: kembali bila ada halaman sebelumnya, selain itu ke [fallback].
void leaveForm(BuildContext context, {String fallback = '/goals'}) {
  if (context.canPop()) {
    context.pop();
  } else {
    context.go(fallback);
  }
}

/// Kerangka layar form/detail: bilah atas berjudul + tombol kembali, isi bisa digulir.
class BauFormShell extends StatelessWidget {
  const BauFormShell({
    super.key,
    required this.title,
    required this.child,
    this.fallback = '/goals',
    this.trailing,
  });

  final String title;
  final Widget child;
  final String fallback;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: [
          BauAppBar(
            title: title,
            trailing: trailing,
            onBack: () => leaveForm(context, fallback: fallback),
          ),
          Expanded(child: SingleChildScrollView(child: child)),
        ],
      ),
    );
  }
}
