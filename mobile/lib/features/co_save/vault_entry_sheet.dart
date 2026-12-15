import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../api/stashly_api.dart';
import '../../core/api_providers.dart';
import '../../core/failure.dart';
import '../../core/format/input_formatters.dart';
import '../../ui/bau_banner.dart';
import '../../ui/bau_button.dart';
import '../../ui/bau_sheet.dart';
import '../../ui/bau_text_field.dart';
import 'vault_providers.dart';
import 'vault_validation.dart';

/// Sheet setor ke brankas (VLT-010). Mengembalikan pesan sukses bila tersimpan, null bila ditutup.
Future<String?> showVaultEntrySheet(
  BuildContext context, {
  required VaultDetail vault,
}) => showBauSheet<String>(
  context,
  title: vault.name,
  builder: (_) => _EntrySheet(vault: vault),
);

class _EntrySheet extends ConsumerStatefulWidget {
  const _EntrySheet({required this.vault});

  final VaultDetail vault;

  @override
  ConsumerState<_EntrySheet> createState() => _EntrySheetState();
}

class _EntrySheetState extends ConsumerState<_EntrySheet> {
  final _amount = TextEditingController();
  final _note = TextEditingController();
  bool _busy = false;
  String? _amountError;
  String? _noteError;
  String? _banner;

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final amount = parseRupiah(_amount.text);
    final note = _note.text.trim();
    final v = validateVaultEntry(amount, note);
    setState(() {
      _amountError = v.amount;
      _noteError = v.note;
      _banner = null;
    });
    if (v.amount != null || v.note != null) return;
    setState(() => _busy = true);
    final id = widget.vault.id;
    try {
      await ref
          .read(apiProvider)
          .vaults
          .createVaultEntry(
            vaultId: id,
            body: CreateVaultEntryRequest(
              amount: amount!,
              note: note.isEmpty ? null : note,
            ),
          );
      ref.invalidate(vaultProvider(id));
      ref.invalidate(vaultsProvider);
      ref.invalidate(vaultEntriesProvider(id));
      if (!mounted) return;
      Navigator.of(context).pop('Setoran tercatat.');
    } on Object catch (e) {
      final failure = ApiFailure.from(e);
      if (!mounted) return;
      if (failure is ConflictFailure || failure is NotFoundFailure) {
        ref.invalidate(vaultProvider(id));
        ref.invalidate(vaultsProvider);
      }
      setState(() {
        _busy = false;
        if (failure is ValidationFailure && failure.fields.isNotEmpty) {
          _amountError = failure.fields['amount'];
          _noteError = failure.fields['note'];
          if (_amountError == null && _noteError == null) {
            _banner = failure.message;
          }
        } else {
          _banner = failure.message;
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      spacing: 16,
      children: [
        if (_banner != null) BauBanner(_banner!, tone: BauBannerTone.error),
        BauTextField(
          label: 'Nominal setoran',
          controller: _amount,
          kind: BauFieldKind.money,
          maxMoney: vaultEntryMax,
          errorText: _amountError,
          enabled: !_busy,
        ),
        BauTextField(
          label: 'Catatan (opsional)',
          controller: _note,
          maxLength: vaultNoteMax,
          errorText: _noteError,
          enabled: !_busy,
        ),
        BauButton(
          label: 'Simpan setoran',
          onPressed: _busy ? null : _submit,
          loading: _busy,
        ),
      ],
    );
  }
}
