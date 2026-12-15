import 'package:flutter/widgets.dart';

import 'icons/bau_icons.dart';
import 'tokens.dart';

enum PayStatus { paid, unpaid }

/// Warna dan label status bayar yang baku (FAM-025): LUNAS = kobalt, BELUM = merah sinyal.
/// Selalu ada label teks dan ikon, tidak hanya warna.
(Color bg, Color fg, String label, BauIconKind icon) payStatusStyle(
  PayStatus s,
) => switch (s) {
  PayStatus.paid => (
    BauColors.cobalt,
    BauColors.onCobalt,
    'LUNAS',
    BauIconKind.check,
  ),
  PayStatus.unpaid => (
    BauColors.signalRed,
    BauColors.onSignalRed,
    'BELUM',
    BauIconKind.cross,
  ),
};

/// Tombol status anggota family plan. `isHost` = label HOST, tidak bisa ditekan (FAM-022).
/// `onPressed == null` atau [loading] = tidak bisa ditekan (mis. data basi).
class StatusToggle extends StatelessWidget {
  const StatusToggle({
    super.key,
    required this.status,
    this.onPressed,
    this.isHost = false,
    this.loading = false,
  });

  final PayStatus status;
  final VoidCallback? onPressed;
  final bool isHost;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final (bg, fg, label, icon) = payStatusStyle(
      isHost ? PayStatus.paid : status,
    );
    final enabled = !isHost && !loading && onPressed != null;
    final text = isHost ? 'HOST' : label;
    return Semantics(
      button: !isHost,
      enabled: enabled,
      label: isHost ? 'Host, selalu lunas' : label,
      onTap: enabled ? onPressed : null,
      child: ExcludeSemantics(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: enabled ? onPressed : null,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: BauShape.minTouch,
              minWidth: 88,
            ),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: BauSpace.md),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: isHost ? BauColors.ink : bg,
                border: Border.all(
                  color: BauColors.ink,
                  width: BauShape.border,
                ),
                boxShadow: enabled ? BauShadow.sm : null,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: BauSpace.xs,
                children: [
                  if (!isHost) BauIcon(icon, size: 16, color: fg),
                  Text(
                    text,
                    style: BauText.labelLg.copyWith(
                      color: isHost ? BauColors.onInk : fg,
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
