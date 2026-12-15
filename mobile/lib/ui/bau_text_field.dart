import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show InputDecoration, TextField;

import '../core/format/input_formatters.dart';
import 'icons/bau_icons.dart';
import 'tokens.dart';

enum BauFieldKind { text, money, code6 }

/// Field Bauhaus dengan label di atas. Error = border dan teks bantu merah `error` + ikon segitiga
/// (tidak hanya warna). `money` menampilkan awalan "Rp" dan titik ribuan; baca nilai lewat
/// [parseRupiah]. `code6` untuk kode undangan (Space Mono, huruf besar, A-Z 2-9 tanpa O/0/I/1).
class BauTextField extends StatefulWidget {
  const BauTextField({
    super.key,
    required this.label,
    this.controller,
    this.kind = BauFieldKind.text,
    this.errorText,
    this.helperText,
    this.enabled = true,
    this.obscure = false,
    this.onChanged,
    this.maxMoney = 1000000000,
    this.maxLength,
    this.capitalization,
  });

  final String label;
  final TextEditingController? controller;
  final BauFieldKind kind;
  final String? errorText;
  final String? helperText;
  final bool enabled;

  /// Untuk password: teks disamarkan, tanpa saran dan koreksi otomatis.
  final bool obscure;
  final ValueChanged<String>? onChanged;
  final int maxMoney;

  /// Batas jumlah karakter untuk `text` (mis. nama target, 40).
  final int? maxLength;

  /// Menimpa kapitalisasi keyboard (mis. huruf besar untuk kolom konfirmasi HAPUS).
  final TextCapitalization? capitalization;

  @override
  State<BauTextField> createState() => _BauTextFieldState();
}

class _BauTextFieldState extends State<BauTextField> {
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hasError = widget.errorText != null;
    final focused = _focus.hasFocus;
    final borderColor = hasError
        ? BauColors.error
        : (focused ? BauColors.cobalt : BauColors.ink);
    final style = widget.kind == BauFieldKind.code6
        ? BauText.mono.copyWith(fontSize: 22, letterSpacing: 6)
        : BauText.titleMd;
    final money = widget.kind == BauFieldKind.money;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(widget.label.toUpperCase(), style: BauText.labelSm),
        const SizedBox(height: BauSpace.xs),
        Container(
          constraints: const BoxConstraints(minHeight: BauShape.minTouch),
          padding: const EdgeInsets.symmetric(horizontal: BauSpace.md),
          decoration: BoxDecoration(
            color: widget.enabled
                ? BauColors.card
                : BauColors.surfaceContainerHigh,
            border: Border.all(color: borderColor, width: BauShape.border),
            boxShadow: focused && !hasError ? BauShadow.sm : null,
          ),
          child: Row(
            children: [
              if (money)
                Padding(
                  padding: const EdgeInsets.only(right: BauSpace.sm),
                  child: Text('Rp', style: style),
                ),
              Expanded(
                child: TextField(
                  controller: widget.controller,
                  focusNode: _focus,
                  enabled: widget.enabled,
                  obscureText: widget.obscure,
                  enableSuggestions: !widget.obscure,
                  autocorrect: !widget.obscure,
                  style: style,
                  cursorColor: BauColors.ink,
                  cursorWidth: 2,
                  decoration: const InputDecoration.collapsed(hintText: null),
                  keyboardType: money
                      ? TextInputType.number
                      : TextInputType.text,
                  textCapitalization:
                      widget.capitalization ??
                      (widget.kind == BauFieldKind.code6
                          ? TextCapitalization.characters
                          : TextCapitalization.sentences),
                  inputFormatters: switch (widget.kind) {
                    BauFieldKind.money => [
                      RupiahInputFormatter(max: widget.maxMoney),
                    ],
                    BauFieldKind.code6 => [InviteCodeFormatter()],
                    BauFieldKind.text => [
                      if (widget.maxLength != null)
                        LengthLimitingTextInputFormatter(widget.maxLength),
                    ],
                  },
                  onChanged: widget.onChanged,
                ),
              ),
            ],
          ),
        ),
        if (hasError || widget.helperText != null) ...[
          const SizedBox(height: BauSpace.xs),
          Semantics(
            liveRegion: hasError,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (hasError) ...[
                  const BauIcon(
                    BauIconKind.warning,
                    size: 16,
                    color: BauColors.error,
                  ),
                  const SizedBox(width: BauSpace.xs),
                ],
                Expanded(
                  child: Text(
                    widget.errorText ?? widget.helperText!,
                    style: BauText.bodySm.copyWith(
                      color: hasError
                          ? BauColors.error
                          : BauColors.onSurfaceVariant,
                    ),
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
