import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import '../../ui/bau_button.dart';
import '../../ui/bau_sheet.dart';

/// Sheet tombol `+` (HOME-033): jalan pintas membuat target, langganan, brankas, atau family plan.
Future<void> showQuickAddSheet(BuildContext context) {
  final router = GoRouter.of(context);
  return showBauSheet<void>(
    context,
    title: 'Tambah baru',
    builder: (sheet) {
      Widget item(String label, String path) => BauButton(
        label: label,
        variant: BauButtonVariant.neutral,
        onPressed: () {
          Navigator.of(sheet).pop();
          router.push(path);
        },
      );
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        spacing: 12,
        children: [
          item('Target baru', '/goals/new'),
          item('Langganan baru', '/radar/new'),
          item('Brankas baru', '/co-save/new'),
          item('Family plan baru', '/family-plan/new'),
        ],
      );
    },
  );
}
