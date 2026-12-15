import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../api/stashly_api.dart';
import '../../core/api_providers.dart';
import '../../core/failure.dart';
import '../../core/format/date.dart';
import '../../core/format/input_formatters.dart';
import '../../ui/bau_banner.dart';
import '../../ui/bau_button.dart';
import '../../ui/bau_date_field.dart';
import '../../ui/bau_form_shell.dart';
import '../../ui/bau_text_field.dart';
import '../../ui/bau_toast.dart';
import '../../ui/tokens.dart';
import 'vault_providers.dart';
import 'vault_validation.dart';

/// Form buat brankas (VLT-001). Pembuat otomatis owner; setelah berhasil membuka detail brankas.
class VaultFormScreen extends ConsumerStatefulWidget {
  const VaultFormScreen({super.key});

  @override
  ConsumerState<VaultFormScreen> createState() => _VaultFormScreenState();
}

class _VaultFormScreenState extends ConsumerState<VaultFormScreen> {
  final _name = TextEditingController();
  final _target = TextEditingController();
  DateTime? _date;
  bool _busy = false;
  VaultFormErrors _errors = const VaultFormErrors();
  String? _banner;

  @override
  void dispose() {
    _name.dispose();
    _target.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final today = dateOnly(DateTime.now());
    final first = today.add(const Duration(days: 1));
    final current = _date;
    final picked = await showBauDatePicker(
      context,
      initial: current != null && current.isAfter(today) ? current : first,
      first: first,
      last: DateTime(today.year + 20, today.month, today.day),
    );
    if (picked != null && mounted) {
      setState(() {
        _date = dateOnly(picked);
        _errors = VaultFormErrors(name: _errors.name, target: _errors.target);
      });
    }
  }

  Future<void> _submit() async {
    final target = parseRupiah(_target.text);
    final errors = validateVaultForm(
      name: _name.text,
      target: target,
      date: _date,
      today: dateOnly(DateTime.now()),
    );
    setState(() {
      _errors = errors;
      _banner = null;
    });
    if (!errors.isValid) return;
    setState(() => _busy = true);
    try {
      final v = await ref
          .read(apiProvider)
          .vaults
          .createVault(
            body: VaultInput(
              name: _name.text.trim(),
              targetAmount: target!,
              targetDate: toApiDate(_date!),
            ),
          );
      ref.invalidate(vaultsProvider);
      if (!mounted) return;
      showBauToast(context, 'Brankas dibuat.');
      context.pushReplacement('/co-save/${v.id}');
    } on Object catch (e) {
      final failure = ApiFailure.from(e);
      if (!mounted) return;
      setState(() {
        _busy = false;
        if (failure is ValidationFailure && failure.fields.isNotEmpty) {
          final f = failure.fields;
          _errors = VaultFormErrors(
            name: f['name'],
            target: f['target_amount'],
            date: f['target_date'],
          );
          final other = [
            for (final x in f.entries)
              if (!const {
                'name',
                'target_amount',
                'target_date',
              }.contains(x.key))
                x.value,
          ];
          _banner = other.isEmpty ? null : other.join(' ');
        } else {
          _banner = failure.message;
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return BauFormShell(
      title: 'Brankas baru',
      fallback: '/co-save',
      child: Padding(
        padding: const EdgeInsets.all(BauSpace.pageMargin),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: BauSpace.lg,
          children: [
            if (_banner != null) BauBanner(_banner!, tone: BauBannerTone.error),
            BauTextField(
              label: 'Nama brankas',
              controller: _name,
              maxLength: vaultNameMax,
              errorText: _errors.name,
              enabled: !_busy,
            ),
            BauTextField(
              label: 'Target bersama',
              controller: _target,
              kind: BauFieldKind.money,
              maxMoney: vaultTargetMax,
              errorText: _errors.target,
              helperText: 'Rp 10.000 sampai Rp 10.000.000.000.',
              enabled: !_busy,
            ),
            BauDateField(
              label: 'Tanggal target',
              value: _date,
              onTap: _pickDate,
              errorText: _errors.date,
              enabled: !_busy,
            ),
            BauButton(
              label: 'Buat brankas',
              onPressed: _busy ? null : _submit,
              loading: _busy,
            ),
          ],
        ),
      ),
    );
  }
}
