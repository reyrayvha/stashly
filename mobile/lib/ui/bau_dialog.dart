import 'package:flutter/services.dart' show TextCapitalization;
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart'
    show Dialog, RoundedRectangleBorder, showDialog;

import 'bau_button.dart';
import 'bau_text_field.dart';
import 'tokens.dart';

enum BauDialogKind { confirm, destructive }

/// Dialog konfirmasi. Mengembalikan true bila dikonfirmasi, false/null bila dibatalkan.
/// [typeToConfirm] (mis. `HAPUS`): tombol aksi baru aktif setelah teks itu diketik persis (AUTH-020).
Future<bool?> showBauDialog(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  String cancelLabel = 'Batal',
  BauDialogKind kind = BauDialogKind.confirm,
  String? typeToConfirm,
}) {
  return showDialog<bool>(
    context: context,
    builder: (ctx) => _BauDialog(
      title: title,
      message: message,
      confirmLabel: confirmLabel,
      cancelLabel: cancelLabel,
      kind: kind,
      typeToConfirm: typeToConfirm,
    ),
  );
}

class _BauDialog extends StatefulWidget {
  const _BauDialog({
    required this.title,
    required this.message,
    required this.confirmLabel,
    required this.cancelLabel,
    required this.kind,
    required this.typeToConfirm,
  });

  final String title, message, confirmLabel, cancelLabel;
  final BauDialogKind kind;
  final String? typeToConfirm;

  @override
  State<_BauDialog> createState() => _BauDialogState();
}

class _BauDialogState extends State<_BauDialog> {
  final _c = TextEditingController();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  bool get _ready =>
      widget.typeToConfirm == null || _c.text == widget.typeToConfirm;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: BauColors.card,
      shape: const RoundedRectangleBorder(
        side: BorderSide(color: BauColors.ink, width: BauShape.border),
      ),
      insetPadding: const EdgeInsets.all(BauSpace.lg),
      child: Padding(
        padding: const EdgeInsets.all(BauSpace.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              header: true,
              child: Text(
                widget.title.toUpperCase(),
                style: BauText.headlineMd,
              ),
            ),
            const SizedBox(height: BauSpace.sm),
            Text(widget.message, style: BauText.bodyMd),
            if (widget.typeToConfirm != null) ...[
              const SizedBox(height: BauSpace.md),
              BauTextField(
                label: 'Ketik ${widget.typeToConfirm}',
                controller: _c,
                capitalization: TextCapitalization.characters,
                onChanged: (_) => setState(() {}),
              ),
            ],
            const SizedBox(height: BauSpace.lg),
            Row(
              spacing: BauSpace.md,
              children: [
                Expanded(
                  child: BauButton(
                    label: widget.cancelLabel,
                    variant: BauButtonVariant.neutral,
                    onPressed: () => Navigator.of(context).pop(false),
                  ),
                ),
                Expanded(
                  child: BauButton(
                    label: widget.confirmLabel,
                    variant: widget.kind == BauDialogKind.destructive
                        ? BauButtonVariant.danger
                        : BauButtonVariant.primary,
                    onPressed: _ready
                        ? () => Navigator.of(context).pop(true)
                        : null,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
