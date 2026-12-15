import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart' show Scaffold;

import '../../api/stashly_api.dart';
import '../../core/api_providers.dart';
import '../../core/auth/auth_providers.dart';
import '../../core/failure.dart';
import '../../ui/accent_shape.dart';
import '../../ui/bau_app_bar.dart';
import '../../ui/bau_avatar.dart';
import '../../ui/bau_banner.dart';
import '../../ui/bau_button.dart';
import '../../ui/bau_dialog.dart';
import '../../ui/tokens.dart';
import 'profile_providers.dart';

const _networkCopy =
    'Akun belum terhapus dan data Anda tidak berubah. Periksa koneksi internet, lalu coba lagi.';

/// Hapus akun (L24, AUTH-020/021): layar dampak, dialog ketik HAPUS, layar proses, lalu kembali ke login.
class DeleteAccountScreen extends ConsumerStatefulWidget {
  const DeleteAccountScreen({super.key});

  @override
  ConsumerState<DeleteAccountScreen> createState() =>
      _DeleteAccountScreenState();
}

class _DeleteAccountScreenState extends ConsumerState<DeleteAccountScreen> {
  bool _deleting = false;
  String? _error;

  Future<void> _start() async {
    final ok = await showBauDialog(
      context,
      title: 'Hapus akun?',
      message:
          'Tindakan ini tidak bisa dibatalkan. Ketik HAPUS untuk melanjutkan.',
      confirmLabel: 'Hapus akun',
      kind: BauDialogKind.destructive,
      typeToConfirm: 'HAPUS',
    );
    if (ok != true || !mounted) return;
    setState(() {
      _deleting = true;
      _error = null;
    });
    try {
      await ref
          .read(apiProvider)
          .me
          .deleteMe(body: const DeleteMe(confirm: Confirm.hapus));
    } on Object catch (e) {
      final failure = ApiFailure.from(e);
      if (!mounted) return;
      setState(() {
        _deleting = false;
        _error = failure is NetworkFailure || failure is TimeoutFailure
            ? _networkCopy
            : failure.message;
      });
      return;
    }
    // Data sudah terhapus di server. Bersihkan lokal, tampilkan pesan di login, lalu sign out.
    clearUserData(ref);
    ref.read(sessionNoticeProvider.notifier).accountDeleted();
    try {
      await ref.read(authRepositoryProvider).signOut();
    } on Object {
      // Sesi sudah tidak berlaku karena akunnya hilang; router tetap mengarahkan ke login.
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_deleting) {
      return PopScope(
        canPop: false,
        child: Scaffold(
          body: Column(
            children: [
              const BauAppBar(title: 'Hapus akun'),
              Expanded(
                child: Center(
                  child: Semantics(
                    liveRegion: true,
                    label: 'Menghapus akun',
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      spacing: BauSpace.md,
                      children: [
                        const ExcludeSemantics(
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            spacing: BauSpace.sm,
                            children: [
                              AccentShape(
                                accent: AvatarAccent.blue,
                                shape: AvatarShape.square,
                                size: 24,
                              ),
                              AccentShape(
                                accent: AvatarAccent.red,
                                shape: AvatarShape.circle,
                                size: 24,
                              ),
                              AccentShape(
                                accent: AvatarAccent.yellow,
                                shape: AvatarShape.triangle,
                                size: 24,
                              ),
                            ],
                          ),
                        ),
                        const Text(
                          'MENGHAPUS AKUN\u2026',
                          style: BauText.headlineMd,
                        ),
                        Text(
                          'Jangan tutup aplikasi. Biasanya hanya beberapa detik.',
                          style: BauText.bodySm.copyWith(
                            color: BauColors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }
    return Scaffold(
      body: Column(
        children: [
          BauAppBar(
            title: 'Hapus akun',
            onBack: () =>
                context.canPop() ? context.pop() : context.go('/settings'),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(BauSpace.pageMargin),
              children: [
                if (_error != null) ...[
                  BauBanner(_error!, tone: BauBannerTone.error),
                  const SizedBox(height: BauSpace.lg),
                ],
                Semantics(
                  header: true,
                  child: const Text(
                    'HAPUS AKUN DAN SEMUA DATA?',
                    style: BauText.headlineMd,
                  ),
                ),
                const SizedBox(height: BauSpace.lg),
                const Text('DIHAPUS PERMANEN', style: BauText.labelLg),
                const SizedBox(height: BauSpace.sm),
                for (final t in const [
                  'Target pribadi dan riwayat setorannya',
                  'Langganan di Radar dan pengingatnya',
                  'Family plan, slot anggota, dan status bayar',
                  'Profil dan perangkat yang terdaftar',
                ])
                  _Bullet(t),
                const SizedBox(height: BauSpace.lg),
                const Text('BRANKAS BARENG', style: BauText.labelLg),
                const SizedBox(height: BauSpace.sm),
                for (final t in const [
                  'Anda dikeluarkan dari semua brankas.',
                  'Setoran Anda tetap tercatat di riwayat brankas sebagai "Anggota terhapus", jadi total tabungan teman tidak berubah.',
                  'Bila Anda pemilik brankas, kepemilikan pindah ke anggota yang paling lama bergabung. Brankas tanpa anggota lain diarsipkan.',
                ])
                  _Bullet(t),
                const SizedBox(height: BauSpace.lg),
                const Text(
                  'Stashly hanya mencatat. Menghapus akun tidak memindahkan, menarik, atau mengembalikan uang apa pun.',
                  style: BauText.bodyMd,
                ),
                const SizedBox(height: BauSpace.sm),
                const Text(
                  'Tindakan ini tidak bisa dibatalkan. Bila nanti masuk lagi dengan akun yang sama, Anda mulai dari akun baru yang kosong.',
                  style: BauText.bodyMd,
                ),
                const SizedBox(height: BauSpace.xl),
                BauButton(
                  label: 'Hapus akun',
                  variant: BauButtonVariant.danger,
                  onPressed: _start,
                ),
                const SizedBox(height: BauSpace.md),
                BauButton(
                  label: 'Batal',
                  variant: BauButtonVariant.neutral,
                  onPressed: () => context.canPop()
                      ? context.pop()
                      : context.go('/settings'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Bullet extends StatelessWidget {
  const _Bullet(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: BauSpace.xs),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: BauSpace.sm,
        children: [
          const Text('\u2022', style: BauText.bodyMd),
          Expanded(child: Text(text, style: BauText.bodyMd)),
        ],
      ),
    );
  }
}
