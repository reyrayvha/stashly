import 'package:flutter/widgets.dart';

import 'icons/bau_icons.dart';
import 'tokens.dart';

enum BauBannerTone { info, error, offline, success }

/// Banner satu pesan: info (kuning, mis. H-3), error (merah), offline (ink), success (kobalt).
/// Selalu ada ikon + teks. Error diumumkan sebagai live region.
class BauBanner extends StatelessWidget {
  const BauBanner(
    this.message, {
    super.key,
    this.tone = BauBannerTone.info,
    this.onDismiss,
  });

  final String message;
  final BauBannerTone tone;
  final VoidCallback? onDismiss;

  (Color, Color, BauIconKind) get _style => switch (tone) {
    BauBannerTone.info => (
      BauColors.cadmium,
      BauColors.onCadmium,
      BauIconKind.warning,
    ),
    BauBannerTone.error => (
      BauColors.signalRed,
      BauColors.onSignalRed,
      BauIconKind.warning,
    ),
    BauBannerTone.offline => (
      BauColors.ink,
      BauColors.onInk,
      BauIconKind.cross,
    ),
    BauBannerTone.success => (
      BauColors.cobalt,
      BauColors.onCobalt,
      BauIconKind.check,
    ),
  };

  @override
  Widget build(BuildContext context) {
    final (bg, fg, icon) = _style;
    return Semantics(
      liveRegion: tone == BauBannerTone.error || tone == BauBannerTone.offline,
      container: true,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: BauSpace.md,
          vertical: BauSpace.sm,
        ),
        decoration: BoxDecoration(
          color: bg,
          border: Border.all(color: BauColors.ink, width: BauShape.border),
        ),
        child: Row(
          children: [
            BauIcon(icon, size: 20, color: fg),
            const SizedBox(width: BauSpace.sm),
            Expanded(
              child: Text(message, style: BauText.bodyMd.copyWith(color: fg)),
            ),
            if (onDismiss != null)
              Semantics(
                container: true,
                button: true,
                label: 'Tutup',
                onTap: onDismiss,
                child: ExcludeSemantics(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: onDismiss,
                    child: SizedBox.square(
                      dimension: BauShape.minTouch,
                      child: Center(
                        child: BauIcon(BauIconKind.cross, size: 16, color: fg),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
