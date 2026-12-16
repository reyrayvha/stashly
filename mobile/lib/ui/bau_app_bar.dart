import 'package:flutter/widgets.dart';

import 'icons/bau_icons.dart';
import 'tokens.dart';

/// Bilah atas. Tanpa [title]: logo + wordmark STASHLY + tombol profil (layar tab).
/// Dengan [title] dan [onBack]: judul + tombol kembali (layar detail).
class BauAppBar extends StatelessWidget {
  const BauAppBar({super.key, this.title, this.onBack, this.onProfile});

  final String? title;
  final VoidCallback? onBack;
  final VoidCallback? onProfile;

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
          height: title == null ? 64 : 56,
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
                        child: const SizedBox.square(
                          dimension: BauShape.minTouch,
                          child: Center(
                            child: Text('<', style: BauText.headlineMd),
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
                      style: title == null
                          ? BauText.headlineMd.copyWith(letterSpacing: -0.55)
                          : BauText.titleMd,
                    ),
                  ),
                ),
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
