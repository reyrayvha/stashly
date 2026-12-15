import 'package:flutter/widgets.dart';

import 'icons/bau_icons.dart';
import 'tokens.dart';

/// Pilihan satu dari beberapa tile bergambar. Terpilih: bingkai tebal + tanda centang + teks nama
/// (tidak hanya warna).
class BauChoiceRow<T> extends StatelessWidget {
  const BauChoiceRow({
    super.key,
    required this.label,
    required this.value,
    required this.options,
    required this.preview,
    required this.onChanged,
    required this.enabled,
  });

  final String label;
  final T value;
  final Map<T, String> options;
  final Widget Function(T) preview;
  final ValueChanged<T> onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label.toUpperCase(), style: BauText.labelSm),
        const SizedBox(height: BauSpace.xs),
        Row(
          spacing: BauSpace.sm,
          children: [
            for (final e in options.entries)
              Expanded(
                child: Semantics(
                  button: true,
                  selected: e.key == value,
                  enabled: enabled,
                  label: '$label ${e.value}',
                  onTap: enabled ? () => onChanged(e.key) : null,
                  child: ExcludeSemantics(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: enabled ? () => onChanged(e.key) : null,
                      child: Container(
                        constraints: const BoxConstraints(
                          minHeight: BauShape.minTouch + 24,
                        ),
                        padding: const EdgeInsets.symmetric(
                          vertical: BauSpace.sm,
                        ),
                        decoration: BoxDecoration(
                          color: BauColors.card,
                          border: Border.all(
                            color: BauColors.ink,
                            width: e.key == value ? 4 : BauShape.border,
                          ),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          spacing: BauSpace.xs,
                          children: [
                            preview(e.key),
                            Text(
                              e.value,
                              style: BauText.labelSm,
                              textAlign: TextAlign.center,
                            ),
                            SizedBox(
                              height: 16,
                              child: e.key == value
                                  ? const BauIcon(BauIconKind.check, size: 16)
                                  : null,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}
