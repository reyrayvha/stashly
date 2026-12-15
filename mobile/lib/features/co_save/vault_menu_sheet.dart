import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../api/stashly_api.dart';
import '../../core/api_providers.dart';
import '../../core/device.dart';
import '../../core/failure.dart';
import '../../ui/bau_banner.dart';
import '../../ui/bau_button.dart';
import '../../ui/bau_dialog.dart';
import '../../ui/bau_sheet.dart';
import '../../ui/tokens.dart';
import 'vault_providers.dart';
import 'vault_validation.dart';

/// Hasil menu brankas: pesan untuk toast dan apakah pengguna keluar (layar perlu ditutup).
typedef VaultMenuResult = ({String message, bool left});

/// Menu brankas (VLT-004..007): undangan untuk semua anggota; kode baru dan arsip hanya owner; keluar hanya
/// anggota biasa. Aksi tulis disembunyikan bila brankas diarsipkan (VLT-007).
Future<VaultMenuResult?> showVaultMenuSheet(
  BuildContext context, {
  required VaultDetail vault,
}) => showBauSheet<VaultMenuResult>(
  context,
  title: 'Brankas',
  builder: (_) => _Menu(vaultId: vault.id),
);

class _Menu extends ConsumerStatefulWidget {
  const _Menu({required this.vaultId});

  final String vaultId;

  @override
  ConsumerState<_Menu> createState() => _MenuState();
}

class _MenuState extends ConsumerState<_Menu> {
  bool _busy = false;
  String? _banner;
  String? _note;

  Future<void> _copy(VaultDetail v) async {
    final code = v.inviteCode;
    if (code == null) return;
    await Clipboard.setData(ClipboardData(text: inviteShareText(v.name, code)));
    if (!mounted) return;
    setState(
      () =>
          _note = 'Teks undangan disalin. Tempel ke pesan untuk membagikannya.',
    );
  }

  /// Lembar bagikan sistem (VLT-004); bila tidak tersedia, teksnya disalin.
  Future<void> _share(VaultDetail v) async {
    final code = v.inviteCode;
    if (code == null) return;
    final shared = await ref
        .read(deviceProvider)
        .shareText(inviteShareText(v.name, code));
    if (!shared) await _copy(v);
  }

  void _fail(Object e) {
    final failure = ApiFailure.from(e);
    if (!mounted) return;
    if (failure is ConflictFailure || failure is NotFoundFailure) {
      ref.invalidate(vaultProvider(widget.vaultId));
      ref.invalidate(vaultsProvider);
    }
    setState(() {
      _busy = false;
      _banner = failure.message;
    });
  }

  Future<void> _regenerate(VaultDetail v) async {
    final ok = await showBauDialog(
      context,
      title: 'Buat kode baru?',
      message: 'Kode lama langsung tidak berlaku. Anggota yang sudah bergabung tidak terpengaruh.',
      confirmLabel: 'Buat kode baru',
      kind: BauDialogKind.destructive,
    );
    if (ok != true || !mounted) return;
    setState(() {
      _busy = true;
      _banner = null;
      _note = null;
    });
    try {
      await ref.read(apiProvider).vaults.regenerateInviteCode(vaultId: v.id);
      ref.invalidate(vaultProvider(v.id));
      if (!mounted) return;
      setState(() {
        _busy = false;
        _note = 'Kode baru dibuat.';
      });
    } on Object catch (e) {
      _fail(e);
    }
  }

  Future<void> _archive(VaultDetail v) async {
    final ok = await showBauDialog(
      context,
      title: 'Arsipkan brankas?',
      message:
          '"${v.name}" menjadi hanya-baca untuk semua anggota. Setoran tidak bisa ditambah lagi.',
      confirmLabel: 'Arsipkan',
      kind: BauDialogKind.destructive,
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await ref.read(apiProvider).vaults.archiveVault(vaultId: v.id);
      ref.invalidate(vaultProvider(v.id));
      ref.invalidate(vaultsProvider);
      if (!mounted) return;
      Navigator.of(context).pop((message: 'Brankas diarsipkan.', left: false));
    } on Object catch (e) {
      _fail(e);
    }
  }

  Future<void> _leave(VaultDetail v) async {
    final ok = await showBauDialog(
      context,
      title: 'Keluar dari brankas?',
      message: 'Setoranmu tetap tercatat di ledger dan total. Kamu perlu kode baru untuk bergabung lagi.',
      confirmLabel: 'Keluar',
      kind: BauDialogKind.destructive,
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await ref.read(apiProvider).vaults.leaveVault(vaultId: v.id);
      ref.invalidate(vaultsProvider);
      if (!mounted) return;
      Navigator.of(context)
          .pop((message: 'Kamu keluar dari brankas.', left: true));
    } on Object catch (e) {
      _fail(e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final detail = ref.watch(vaultProvider(widget.vaultId));
    final v = detail.value;
    if (v == null) return const SizedBox(height: 80);
    final owner = v.myRole == VaultDetailMyRole.owner;
    final code = v.inviteCode;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      spacing: BauSpace.md,
      children: [
        if (_banner != null) BauBanner(_banner!, tone: BauBannerTone.error),
        if (_note != null) BauBanner(_note!, tone: BauBannerTone.success),
        if (!v.archived && code != null) ...[
          const Text('KODE UNDANGAN', style: BauText.labelSm),
          Semantics(
            label: 'Kode undangan $code',
            child: ExcludeSemantics(
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: BauSpace.md),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: BauColors.card,
                  border: Border.all(
                    color: BauColors.ink,
                    width: BauShape.border,
                  ),
                ),
                child: Text(code, style: BauText.displayLg),
              ),
            ),
          ),
          Text(
            'https://stashly.id/j/$code',
            style: BauText.bodySm.copyWith(color: BauColors.onSurfaceVariant),
          ),
          BauButton(
            label: 'Bagikan undangan',
            onPressed: _busy ? null : () => _share(v),
          ),
          BauButton(
            label: 'Salin teks undangan',
            variant: BauButtonVariant.neutral,
            onPressed: _busy ? null : () => _copy(v),
          ),
          if (owner)
            BauButton(
              label: 'Buat kode baru',
              variant: BauButtonVariant.neutral,
              onPressed: _busy ? null : () => _regenerate(v),
            ),
        ],
        if (owner && !v.archived)
          BauButton(
            label: 'Arsipkan brankas',
            variant: BauButtonVariant.danger,
            onPressed: _busy ? null : () => _archive(v),
          ),
        if (!owner)
          BauButton(
            label: 'Keluar dari brankas',
            variant: BauButtonVariant.danger,
            onPressed: _busy ? null : () => _leave(v),
          ),
      ],
    );
  }
}
