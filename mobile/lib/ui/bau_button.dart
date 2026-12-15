import 'package:flutter/widgets.dart';

import 'tokens.dart';

enum BauButtonVariant { primary, danger, neutral, ink, accent }

/// Tinggi yang terlihat: regular 48, medium 44, small 36. Area sentuh selalu minimal 48.
enum BauButtonSize { regular, medium, small }

/// Tombol Bauhaus. Ditekan = bergeser sejauh bayangan, bayangan hilang (100 ms).
/// Tinggi minimum 48 (target sentuh). `onPressed == null` = disabled; `loading` memblokir input.
class BauButton extends StatefulWidget {
  const BauButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.variant = BauButtonVariant.primary,
    this.loading = false,
    this.size = BauButtonSize.regular,
    this.expand = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final BauButtonVariant variant;
  final bool loading;
  final BauButtonSize size;

  /// Ukuran medium/small mengisi lebar induknya (mis. di dalam Expanded). Regular selalu mengisi.
  final bool expand;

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
    BauButtonVariant.accent => (BauColors.cadmium, BauColors.onCadmium),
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
    final regular = widget.size == BauButtonSize.regular;
    final small = widget.size == BauButtonSize.small;
    final shift = widget.size == BauButtonSize.medium ? 3.0 : 2.0;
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
            child: _fit(
              regular,
              AnimatedContainer(
                duration: duration,
                curve: Curves.easeOut,
                transform: Matrix4.translationValues(
                  pressed ? shift : 0,
                  pressed ? shift : 0,
                  0,
                ),
                padding: EdgeInsets.symmetric(
                  horizontal: regular ? BauSpace.lg : BauSpace.md,
                  vertical: switch (widget.size) {
                    BauButtonSize.regular => BauSpace.md,
                    BauButtonSize.medium => BauSpace.md,
                    BauButtonSize.small => BauSpace.sm,
                  },
                ),
                alignment: regular ? Alignment.center : null,
                decoration: BoxDecoration(
                  color: bg,
                  border: Border.all(
                    color: BauColors.ink,
                    width: BauShape.border,
                  ),
                  boxShadow: (pressed || !_enabled)
                      ? null
                      : (widget.size == BauButtonSize.medium
                            ? BauShadow.md
                            : BauShadow.sm),
                ),
                child: _center(
                  regular,
                  widget.loading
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
                          style: (small ? BauText.labelSm : BauText.labelLg)
                              .copyWith(color: fg),
                          textAlign: TextAlign.center,
                        ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Ukuran kecil: kotak yang terlihat berada di tengah area sentuh 48.
  Widget _fit(bool regular, Widget child) =>
      regular ? child : Align(widthFactor: 1, heightFactor: 1, child: child);

  Widget _center(bool regular, Widget child) => regular
      ? child
      : Center(
          widthFactor: widget.expand ? null : 1,
          heightFactor: 1,
          child: child,
        );
}
