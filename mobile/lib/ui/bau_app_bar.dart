import 'package:flutter/widgets.dart';

import 'bau_avatar.dart';
import 'tokens.dart';

/// Bilah atas. Tanpa [title]: wordmark STASHLY + avatar profil (layar tab).
/// Dengan [title] dan [onBack]: judul + tombol kembali (layar detail).
class BauAppBar extends StatelessWidget {
  const BauAppBar({
    super.key,
    this.title,
    this.onBack,
    this.onProfile,
    this.profileName,
  });

  final String? title;
  final VoidCallback? onBack;
  final VoidCallback? onProfile;
  final String? profileName;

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
          height: 56,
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
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      title?.toUpperCase() ?? 'STASHLY',
                      style: title == null
                          ? BauText.headlineMd.copyWith(letterSpacing: 2)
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
                        child: Center(
                          child: BauAvatar(
                            name: profileName ?? '?',
                            accent: AvatarAccent.yellow,
                            shape: AvatarShape.circle,
                            size: 32,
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
