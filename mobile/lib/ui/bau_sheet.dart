import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart'
    show RoundedRectangleBorder, showModalBottomSheet;

import 'tokens.dart';

/// Bottom sheet Bauhaus: border atas 2 px, pegangan persegi, tanpa radius.
Future<T?> showBauSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  String? title,
  bool useRootNavigator = false,
}) {
  return showModalBottomSheet<T>(
    context: context,
    useRootNavigator: useRootNavigator,
    isScrollControlled: true,
    backgroundColor: BauColors.card,
    shape: const RoundedRectangleBorder(
      side: BorderSide(color: BauColors.ink, width: BauShape.border),
    ),
    showDragHandle: false,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          BauSpace.lg,
          BauSpace.md,
          BauSpace.lg,
          BauSpace.lg + MediaQuery.viewInsetsOf(ctx).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(width: 40, height: 6, color: BauColors.ink),
            ),
            if (title != null) ...[
              const SizedBox(height: BauSpace.md),
              Semantics(
                header: true,
                child: Text(title.toUpperCase(), style: BauText.headlineMd),
              ),
            ],
            const SizedBox(height: BauSpace.lg),
            builder(ctx),
          ],
        ),
      ),
    ),
  );
}
