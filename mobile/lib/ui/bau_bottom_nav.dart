import 'package:flutter/widgets.dart';

import 'icons/bau_icons.dart';
import 'tokens.dart';

class BauNavItem {
  const BauNavItem(this.label, this.icon);
  final String label;
  final BauIconKind icon;
}

/// Navigasi bawah: tab + tombol `+` merah di tengah. Tab aktif berlatar kuning.
/// Tombol `+` dipasang di tengah daftar [items] (jumlah genap, mis. 4 tab).
class BauBottomNav extends StatelessWidget {
  const BauBottomNav({
    super.key,
    required this.items,
    required this.currentIndex,
    required this.onTap,
    required this.onQuickAdd,
  });

  final List<BauNavItem> items;
  final int currentIndex;
  final ValueChanged<int> onTap;
  final VoidCallback onQuickAdd;

  @override
  Widget build(BuildContext context) {
    final half = items.length ~/ 2;
    Widget tab(int i) => Expanded(
      child: _NavTab(
        item: items[i],
        selected: i == currentIndex,
        onTap: () => onTap(i),
      ),
    );
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: BauColors.card,
        border: Border(
          top: BorderSide(color: BauColors.ink, width: BauShape.border),
        ),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 70,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: BauSpace.sm),
            child: Row(
              children: [
                for (var i = 0; i < half; i++) tab(i),
                // Naik 10 px dari tengah, seperti mockup (-mt-5).
                Expanded(
                  child: Align(
                    alignment: const Alignment(0, -10 / 11),
                    child: Semantics(
                      button: true,
                      label: 'Tambah',
                      onTap: onQuickAdd,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: onQuickAdd,
                        child: Container(
                          width: BauShape.minTouch,
                          height: BauShape.minTouch,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: BauColors.signalRed,
                            border: Border.all(
                              color: BauColors.ink,
                              width: BauShape.border,
                            ),
                            boxShadow: BauShadow.quickAdd,
                          ),
                          child: const BauIcon(
                            BauIconKind.plus,
                            color: BauColors.ink,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                for (var i = half; i < items.length; i++) tab(i),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _NavTab extends StatelessWidget {
  const _NavTab({
    required this.item,
    required this.selected,
    required this.onTap,
  });

  final BauNavItem item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: item.label,
      onTap: onTap,
      child: ExcludeSemantics(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Center(
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: BauSpace.xs),
              decoration: BoxDecoration(
                color: selected ? BauColors.cadmium : null,
                border: Border.all(
                  color: selected ? BauColors.ink : BauColors.card,
                  width: BauShape.border,
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                spacing: BauSpace.xs,
                children: [
                  BauIcon(item.icon, size: 20, filled: selected),
                  SizedBox(
                    height: 16,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        item.label.toUpperCase(),
                        style: BauText.labelSm,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
