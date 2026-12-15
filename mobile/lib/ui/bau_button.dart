import 'package:flutter/widgets.dart';

import 'tokens.dart';

enum BauButtonVariant { primary, danger, neutral, ink }

/// Tombol Bauhaus. Ditekan = bergeser sejauh bayangan, bayangan hilang (100 ms).
/// Tinggi minimum 48 (target sentuh). `onPressed == null` = disabled; `loading` memblokir input.
class BauButton extends StatefulWidget {
  const BauButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.variant = BauButtonVariant.primary,
    this.loading = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final BauButtonVariant variant;
  final bool loading;

  @override
  State<BauButton> createState() => _BauButtonState();
}

class _BauButtonState extends State<BauButton> {
  bool _down = false;

  bool get _enabled => widget.onPressed != null && !widget.loading;

  (Color bg, Color fg) get _colors => switch (widget.variant) {
    BauButtonVariant.primary => (BauColors.cobalt, BauColors.onCobalt),
    BauButtonVariant.danger => (BauColors.signalRed, BauColors.onSignalRed),
    BauButtonVariant.neutral => (BauColors.card, BauColors.ink),
    BauButtonVariant.ink => (BauColors.ink, BauColors.onInk),
  };

  void _set(bool v) {
    if (_enabled && _down != v) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = _enabled
        ? _colors
        : (BauColors.surfaceContainerHigh, BauColors.onSurfaceVariant);
    final pressed = _down && _enabled;
    final duration = MediaQuery.maybeDisableAnimationsOf(context) == true
        ? Duration.zero
        : BauMotion.stateChange;
    final label = widget.label.toUpperCase();
    return Semantics(
      button: true,
      enabled: _enabled,
      label: widget.label,
      onTap: _enabled ? widget.onPressed : null,
      child: ExcludeSemantics(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => _set(true),
          onTapUp: (_) => _set(false),
          onTapCancel: () => _set(false),
          onTap: _enabled ? widget.onPressed : null,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: BauShape.minTouch,
              minWidth: BauShape.minTouch,
            ),
            child: AnimatedContainer(
              duration: duration,
              curve: Curves.easeOut,
              transform: Matrix4.translationValues(
                pressed ? 2 : 0,
                pressed ? 2 : 0,
                0,
              ),
              padding: const EdgeInsets.symmetric(
                horizontal: BauSpace.lg,
                vertical: BauSpace.md,
              ),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: bg,
                border: Border.all(
                  color: BauColors.ink,
                  width: BauShape.border,
                ),
                boxShadow: (pressed || !_enabled) ? null : BauShadow.sm,
              ),
              child: widget.loading
                  ? Row(
                      mainAxisSize: MainAxisSize.min,
                      spacing: BauSpace.xs,
                      children: [
                        for (var i = 0; i < 3; i++)
                          ColoredBox(
                            color: fg,
                            child: const SizedBox.square(dimension: 8),
                          ),
                      ],
                    )
                  : Text(
                      label,
                      style: BauText.labelLg.copyWith(color: fg),
                      textAlign: TextAlign.center,
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
