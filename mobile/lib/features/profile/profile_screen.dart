import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../api/stashly_api.dart';
import '../../core/api_providers.dart';
import '../../core/auth/auth_providers.dart';
import '../../core/failure.dart';
import '../../ui/bau_avatar.dart';
import '../../ui/bau_banner.dart';
import '../../ui/bau_button.dart';
import '../../ui/bau_form_shell.dart';
import '../../ui/bau_switch.dart';
import '../../ui/bau_text_field.dart';
import '../../ui/bau_toast.dart';
import '../../ui/skeleton_block.dart';
import '../../ui/tokens.dart';
import '../../core/push/push_providers.dart';
import 'profile_providers.dart';

const displayNameMax = 24;

/// Galat nama tampilan (AUTH-006): 1-24 karakter setelah di-trim.
String? validateDisplayName(String raw) {
  final n = raw.trim();
  return n.isEmpty || n.runes.length > displayNameMax
      ? 'Nama wajib diisi, 1\u2013$displayNameMax karakter.'
      : null;
}

/// Profil & Pengaturan (L23, mockup profile.html): nama, saklar notifikasi, keluar, hapus akun.
/// Kebijakan privasi, izin notifikasi OS, dan sinkron zona waktu menyusul (butuh paket/URL yang belum diputuskan).
class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(meProvider);
    return BauFormShell(
      title: 'Profil',
      fallback: '/home',
      child: Padding(
        padding: const EdgeInsets.all(BauSpace.pageMargin),
        child: switch (me) {
          AsyncData(:final value) => _Body(me: value),
          AsyncError(:final error) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: BauSpace.md,
            children: [
              BauBanner(
                error is ApiFailure ? error.message : 'Terjadi kesalahan.',
                tone: BauBannerTone.error,
              ),
              BauButton(
                label: 'Coba lagi',
                onPressed: () => ref.invalidate(meProvider),
              ),
            ],
          ),
          _ => const Column(
            spacing: BauSpace.md,
            children: [SkeletonBlock(height: 80), SkeletonBlock(height: 120)],
          ),
        },
      ),
    );
  }
}

class _Body extends ConsumerStatefulWidget {
  const _Body({required this.me});

  final Me me;

  @override
  ConsumerState<_Body> createState() => _BodyState();
}

class _BodyState extends ConsumerState<_Body> {
  late final _name = TextEditingController(text: widget.me.displayName);
  late bool _notify = widget.me.notifyEnabled;
  String? _nameError;
  String? _banner;
  bool _savingName = false;
  bool _savingNotify = false;
  bool _signingOut = false;

  bool get _busy => _savingName || _savingNotify || _signingOut;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _saveName() async {
    final error = validateDisplayName(_name.text);
    setState(() {
      _nameError = error;
      _banner = null;
    });
    if (error != null) return;
    setState(() => _savingName = true);
    try {
      await ref
          .read(apiProvider)
          .me
          .updateMe(body: MeUpdate(displayName: _name.text.trim()));
      refreshAfterProfileChange(ref);
      if (!mounted) return;
      setState(() => _savingName = false);
      showBauToast(context, 'Nama tersimpan.');
    } on Object catch (e) {
      final failure = ApiFailure.from(e);
      if (!mounted) return;
      setState(() {
        _savingName = false;
        if (failure is ValidationFailure &&
            failure.fields['display_name'] != null) {
          _nameError = failure.fields['display_name'];
        } else {
          _banner = failure.message;
        }
      });
    }
  }

  Future<void> _toggleNotify(bool value) async {
    setState(() {
      _notify = value;
      _savingNotify = true;
      _banner = null;
    });
    try {
      await ref
          .read(apiProvider)
          .me
          .updateMe(body: MeUpdate(notifyEnabled: value));
      ref.invalidate(meProvider);
      if (mounted) setState(() => _savingNotify = false);
    } on Object catch (e) {
      final failure = ApiFailure.from(e);
      if (!mounted) return;
      setState(() {
        _notify = !value;
        _savingNotify = false;
      });
      showBauToast(
        context,
        failure is NetworkFailure || failure is TimeoutFailure
            ? 'Tidak ada koneksi. Perubahan belum tersimpan. Coba lagi setelah tersambung.'
            : failure.message,
        error: true,
      );
    }
  }

  /// Keluar (AUTH-011): bersihkan data lokal lalu sign out; router mengarahkan ke login.
  /// Pencabutan token perangkat dari server menyusul bersama FCM (T000-44).
  Future<void> _signOut() async {
    setState(() => _signingOut = true);
    try {
      await unregisterPushToken(
        client: ref.read(pushClientProvider),
        api: ref.read(apiProvider),
      );
      await ref.read(authRepositoryProvider).signOut();
      clearUserData(ref);
    } on Object {
      if (mounted) {
        setState(() {
          _signingOut = false;
          _banner = 'Gagal keluar. Coba lagi.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = widget.me;
    final email = me.email;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: BauSpace.lg,
      children: [
        if (_banner != null) BauBanner(_banner!, tone: BauBannerTone.error),
        Row(
          spacing: BauSpace.md,
          children: [
            BauAvatar(
              name: me.displayName,
              accent: AvatarAccent.yellow,
              shape: AvatarShape.circle,
              size: 56,
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(me.displayName, style: BauText.headlineMd),
                  if (email != null)
                    Text(
                      email,
                      style: BauText.bodySm.copyWith(
                        color: BauColors.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
        BauTextField(
          label: 'Nama tampilan',
          controller: _name,
          maxLength: displayNameMax,
          errorText: _nameError,
          helperText:
              'Tampil di brankas bareng dan sebagai host family plan. 1\u2013$displayNameMax karakter.',
          enabled: !_busy,
        ),
        BauButton(
          label: 'Simpan nama',
          loading: _savingName,
          onPressed: _busy ? null : _saveName,
        ),
        const Text('NOTIFIKASI', style: BauText.labelLg),
        BauSwitch(
          label: 'Pengingat & notifikasi',
          value: _notify,
          onChanged: _busy ? null : _toggleNotify,
        ),
        Text(
          _notify
              ? 'Pengingat 3 hari sebelum langganan terpotong, dan kabar saat teman setor ke brankas bareng.'
              : 'Anda tidak akan menerima pengingat langganan maupun kabar setoran brankas.',
          style: BauText.bodySm.copyWith(color: BauColors.onSurfaceVariant),
        ),
        BauButton(
          label: 'Keluar',
          variant: BauButtonVariant.neutral,
          loading: _signingOut,
          onPressed: _busy ? null : _signOut,
        ),
        Semantics(
          link: true,
          label: 'Hapus akun',
          onTap: _busy ? null : () => context.push('/settings/delete-account'),
          child: ExcludeSemantics(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _busy
                  ? null
                  : () => context.push('/settings/delete-account'),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: BauShape.minTouch),
                child: Center(
                  child: Text(
                    'Hapus akun',
                    style: BauText.labelLg.copyWith(
                      color: BauColors.error,
                      decoration: TextDecoration.underline,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
