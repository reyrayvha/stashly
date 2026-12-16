import 'package:flutter/widgets.dart';

import 'icons/bau_icons.dart';
import 'tokens.dart';

/// Bilah atas. Tanpa [title]: logo + wordmark STASHLY + tombol profil (layar tab).
/// Dengan [title] dan [onBack]: judul + tombol kembali (layar detail).
class BauAppBar extends StatelessWidget {
  const BauAppBar({
    super.key,
    this.title,
    this.onBack,
    this.onProfile,
    this.trailing,
  });

  final String? title;
  final VoidCallback? onBack;
  final VoidCallback? onProfile;

  /// Isi di kanan judul (mis. lencana periode di Family Plan).
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: BauColors.card,
        border: Border(
          bottom: BorderSide(color: BauColors.ink, width: BauShape.border),
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: SizedBox(
          height: 64,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: BauSpace.pageMargin,
            ),
            child: Row(
              children: [
                if (onBack != null)
                  Semantics(
                    button: true,
                    label: 'Kembali',
                    onTap: onBack,
                    child: ExcludeSemantics(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: onBack,
                        child: SizedBox.square(
                          dimension: BauShape.minTouch,
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: Container(
                              width: 36,
                              height: 36,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: BauColors.paper,
                                border: Border.all(
                                  color: BauColors.ink,
                                  width: BauShape.border,
                                ),
                              ),
                              child: const BauIcon(BauIconKind.back, size: 20),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                if (title == null) ...[
                  const BauLogo(),
                  const SizedBox(width: BauSpace.sm),
                ],
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      title?.toUpperCase() ?? 'STASHLY',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: BauText.headlineMd.copyWith(letterSpacing: -0.55),
                    ),
                  ),
                ),
                ?trailing,
                if (title == null && onProfile != null)
                  Semantics(
                    button: true,
                    label: 'Profil',
                    onTap: onProfile,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: onProfile,
                      child: SizedBox.square(
                        dimension: BauShape.minTouch,
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: Container(
                            width: 40,
                            height: 40,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: BauColors.cadmium,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: BauColors.ink,
                                width: BauShape.border,
                              ),
                              boxShadow: BauShadow.sm,
                            ),
                            child: const BauIcon(BauIconKind.profile, size: 20),
                          ),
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
