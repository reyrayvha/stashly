import 'package:flutter/widgets.dart';

import 'tokens.dart';

/// Saklar persegi. Status juga ditulis (AKTIF/MATI) agar tidak hanya mengandalkan warna.
class BauSwitch extends StatelessWidget {
  const BauSwitch({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final enabled = onChanged != null;
    final on = value;
    void toggle() => onChanged?.call(!value);
    return Semantics(
      toggled: on,
      enabled: enabled,
      label: label,
      onTap: enabled ? toggle : null,
      child: ExcludeSemantics(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: enabled ? toggle : null,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: BauShape.minTouch),
            child: Row(
              children: [
                Expanded(child: Text(label, style: BauText.bodyMd)),
                Container(
                  width: 64,
                  height: 32,
                  padding: const EdgeInsets.all(2),
                  alignment: on ? Alignment.centerRight : Alignment.centerLeft,
                  decoration: BoxDecoration(
                    color: !enabled
                        ? BauColors.surfaceContainerHigh
                        : (on ? BauColors.cobalt : BauColors.card),
                    border: Border.all(
                      color: BauColors.ink,
                      width: BauShape.border,
                    ),
                  ),
                  child: Container(
                    width: 24,
                    color: BauColors.ink,
                    alignment: Alignment.center,
                    child: Text(
                      on ? 'ON' : 'OFF',
                      style: BauText.labelSm.copyWith(
                        fontSize: 8,
                        color: BauColors.onInk,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
