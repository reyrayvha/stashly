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
    this.compact = false,
  }) : assert(options.length >= 2 && options.length <= 3);

  final Map<T, String> options;
  final T value;
  final ValueChanged<T> onChanged;
  final bool enabled;

  /// Versi kecil selebar isi, terpilih = hitam (modul simulasi). Area sentuh tetap 48.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final entries = options.entries.toList();
    if (compact) return _compact(entries);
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

  Widget _compact(List<MapEntry<T, String>> entries) {
    const side = BorderSide(color: BauColors.ink, width: BauShape.border);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (i, e) in entries.indexed)
          Semantics(
            button: true,
            selected: e.key == value,
            enabled: enabled,
            label: e.value,
            onTap: enabled ? () => onChanged(e.key) : null,
            child: ExcludeSemantics(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: enabled ? () => onChanged(e.key) : null,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    minHeight: BauShape.minTouch,
                    minWidth: BauShape.minTouch,
                  ),
                  child: Align(
                    widthFactor: 1,
                    heightFactor: 1,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: BauSpace.sm,
                        vertical: BauSpace.xs,
                      ),
                      decoration: BoxDecoration(
                        color: e.key == value ? BauColors.ink : BauColors.card,
                        border: Border(
                          top: side,
                          bottom: side,
                          left: i == 0 ? side : BorderSide.none,
                          right: i == entries.length - 1
                              ? side
                              : BorderSide.none,
                        ),
                      ),
                      child: Text(
                        e.value.toUpperCase(),
                        style: BauText.labelSm.copyWith(
                          color: e.key == value
                              ? BauColors.onInk
                              : BauColors.ink,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
