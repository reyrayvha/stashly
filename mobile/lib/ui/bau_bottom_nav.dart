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
          height: 72,
          child: Row(
            children: [
              for (var i = 0; i < half; i++) tab(i),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: BauSpace.sm),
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
              for (var i = half; i < items.length; i++) tab(i),
            ],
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
          child: Container(
            margin: const EdgeInsets.all(BauSpace.xs),
            color: selected ? BauColors.cadmium : null,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                BauIcon(item.icon, size: 24),
                const SizedBox(height: 2),
                Text(
                  item.label.toUpperCase(),
                  style: BauText.labelSm.copyWith(fontSize: 10),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
