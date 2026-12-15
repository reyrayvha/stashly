import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show showDatePicker;

import '../core/format/date.dart';
import 'icons/bau_icons.dart';
import 'tokens.dart';

/// Pilih tanggal lewat date picker Material yang dibungkus tema Bauhaus (`bauTheme`: radius 0,
/// border 2 px, kobalt). Mengembalikan null bila dibatalkan.
Future<DateTime?> showBauDatePicker(
  BuildContext context, {
  required DateTime initial,
  required DateTime first,
  required DateTime last,
}) => showDatePicker(
  context: context,
  initialDate: initial,
  firstDate: first,
  lastDate: last,
  helpText: 'PILIH TANGGAL',
  cancelText: 'BATAL',
  confirmText: 'PILIH',
);

/// Field tanggal: label di atas, nilai `16 Des 2026` atau "Pilih tanggal". Ketuk membuka picker.
/// Error = border dan teks merah + ikon (tidak hanya warna).
class BauDateField extends StatelessWidget {
  const BauDateField({
    super.key,
    required this.label,
    required this.value,
    required this.onTap,
    this.errorText,
    this.enabled = true,
  });

  final String label;
  final DateTime? value;
  final VoidCallback onTap;
  final String? errorText;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final hasError = errorText != null;
    final shown = value == null ? 'Pilih tanggal' : formatDate(value!);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label.toUpperCase(), style: BauText.labelSm),
        const SizedBox(height: BauSpace.xs),
        Semantics(
          button: true,
          enabled: enabled,
          label: '$label: $shown',
          onTap: enabled ? onTap : null,
          child: ExcludeSemantics(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: enabled ? onTap : null,
              child: Container(
                constraints: const BoxConstraints(minHeight: BauShape.minTouch),
                padding: const EdgeInsets.symmetric(horizontal: BauSpace.md),
                alignment: Alignment.centerLeft,
                decoration: BoxDecoration(
                  color: enabled
                      ? BauColors.card
                      : BauColors.surfaceContainerHigh,
                  border: Border.all(
                    color: hasError ? BauColors.error : BauColors.ink,
                    width: BauShape.border,
                  ),
                ),
                child: Text(
                  shown,
                  style: BauText.titleMd.copyWith(
                    color: value == null
                        ? BauColors.onSurfaceVariant
                        : BauColors.ink,
                  ),
                ),
              ),
            ),
          ),
        ),
        if (hasError) ...[
          const SizedBox(height: BauSpace.xs),
          Semantics(
            liveRegion: true,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const BauIcon(
                  BauIconKind.warning,
                  size: 16,
                  color: BauColors.error,
                ),
                const SizedBox(width: BauSpace.xs),
                Expanded(
                  child: Text(
                    errorText!,
                    style: BauText.bodySm.copyWith(color: BauColors.error),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
