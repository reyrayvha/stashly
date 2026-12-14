import 'package:flutter/widgets.dart';

import 'icons/bau_icons.dart';
import 'tokens.dart';

/// Penambah angka (jumlah slot, FAM-001: 2-10). Tombol di batas min/max nonaktif.
class BauStepper extends StatelessWidget {
  const BauStepper({
    super.key,
    required this.value,
    required this.onChanged,
    this.min = 2,
    this.max = 10,
  });

  final int value;
  final int min;
  final int max;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _StepButton(
          label: 'Kurangi',
          kind: BauIconKind.cross,
          enabled: value > min,
          onTap: () => onChanged(value - 1),
          minus: true,
        ),
        Container(
          constraints: const BoxConstraints(
            minWidth: 64,
            minHeight: BauShape.minTouch,
          ),
          alignment: Alignment.center,
          decoration: const BoxDecoration(
            color: BauColors.card,
            border: Border.symmetric(
              horizontal: BorderSide(
                color: BauColors.ink,
                width: BauShape.border,
              ),
            ),
          ),
          child: Semantics(
            label: 'Jumlah $value',
            child: ExcludeSemantics(
              child: Text('$value', style: BauText.headlineMd),
            ),
          ),
        ),
        _StepButton(
          label: 'Tambah',
          kind: BauIconKind.plus,
          enabled: value < max,
          onTap: () => onChanged(value + 1),
        ),
      ],
    );
  }
}

class _StepButton extends StatelessWidget {
  const _StepButton({
    required this.label,
    required this.kind,
    required this.enabled,
    required this.onTap,
    this.minus = false,
  });

  final String label;
  final BauIconKind kind;
  final bool enabled;
  final VoidCallback onTap;
  final bool minus;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      onTap: enabled ? onTap : null,
      child: ExcludeSemantics(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: enabled ? onTap : null,
          child: Container(
            width: BauShape.minTouch,
            height: BauShape.minTouch,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: enabled
                  ? BauColors.cadmium
                  : BauColors.surfaceContainerHigh,
              border: Border.all(color: BauColors.ink, width: BauShape.border),
            ),
            child: minus
                ? Container(
                    width: 14,
                    height: 3,
                    color: enabled ? BauColors.ink : BauColors.onSurfaceVariant,
                  )
                : BauIcon(
                    kind,
                    size: 20,
                    color: enabled ? BauColors.ink : BauColors.onSurfaceVariant,
                  ),
          ),
        ),
      ),
    );
  }
}
