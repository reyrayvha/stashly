import 'package:flutter/widgets.dart';

import 'tokens.dart';

/// Pilihan 2-3 opsi (HARIAN/MINGGUAN, Setor/Tarik). Opsi terpilih berlatar kobalt + teks putih.
class BauSegmented<T> extends StatelessWidget {
  const BauSegmented({
    super.key,
    required this.options,
    required this.value,
    required this.onChanged,
    this.enabled = true,
  }) : assert(options.length >= 2 && options.length <= 3);

  final Map<T, String> options;
  final T value;
  final ValueChanged<T> onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final entries = options.entries.toList();
    return DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        border: Border.all(color: BauColors.ink, width: BauShape.border),
      ),
      child: Row(
        children: [
          for (var i = 0; i < entries.length; i++)
            Expanded(
              child: Semantics(
                button: true,
                selected: entries[i].key == value,
                enabled: enabled,
                label: entries[i].value,
                onTap: enabled ? () => onChanged(entries[i].key) : null,
                child: ExcludeSemantics(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: enabled ? () => onChanged(entries[i].key) : null,
                    child: Container(
                      constraints: const BoxConstraints(
                        minHeight: BauShape.minTouch,
                      ),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: !enabled
                            ? BauColors.surfaceContainerHigh
                            : (entries[i].key == value
                                  ? BauColors.cobalt
                                  : BauColors.card),
                        border: i == 0
                            ? null
                            : const Border(
                                left: BorderSide(
                                  color: BauColors.ink,
                                  width: BauShape.border,
                                ),
                              ),
                      ),
                      child: Text(
                        entries[i].value.toUpperCase(),
                        style: BauText.labelLg.copyWith(
                          color: !enabled
                              ? BauColors.onSurfaceVariant
                              : (entries[i].key == value
                                    ? BauColors.onCobalt
                                    : BauColors.ink),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
