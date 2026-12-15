import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../api/stashly_api.dart';
import '../../core/api_providers.dart';
import '../../core/failure.dart';
import '../../core/format/input_formatters.dart';
import '../../ui/bau_banner.dart';
import '../../ui/bau_button.dart';
import '../../ui/bau_segmented.dart';
import '../../ui/bau_sheet.dart';
import '../../ui/bau_text_field.dart';
import 'goals_providers.dart';

const entryAmountMin = 1;
const entryAmountMax = 1000000000;
const entryNoteMax = 80;

enum EntryKind { deposit, withdrawal }

/// Sheet Setor/Tarik (GOAL-010, 011). Mengembalikan pesan sukses ("Setoran tercatat.") bila tersimpan,
/// null bila ditutup. Pemanggil yang menampilkan toast (konteks sheet sudah tertutup).
Future<String?> showGoalEntrySheet(
  BuildContext context, {
  required Goal goal,
  EntryKind initial = EntryKind.deposit,
}) => showBauSheet<String>(
  context,
  title: goal.name,
  builder: (_) => _EntrySheet(goal: goal, initial: initial),
);

class _EntrySheet extends ConsumerStatefulWidget {
  const _EntrySheet({required this.goal, required this.initial});

  final Goal goal;
  final EntryKind initial;

  @override
  ConsumerState<_EntrySheet> createState() => _EntrySheetState();
}

class _EntrySheetState extends ConsumerState<_EntrySheet> {
  final _amount = TextEditingController();
  final _note = TextEditingController();
  late EntryKind _kind = widget.initial;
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
    setState(() {
      _banner = null;
      _noteError = null;
      _amountError =
          amount == null || amount < entryAmountMin || amount > entryAmountMax
          ? 'Nominal antara Rp 1 dan Rp 1.000.000.000.'
          : null;
      if (note.runes.length > entryNoteMax) {
        _noteError = 'Catatan maksimal $entryNoteMax karakter.';
      }
    });
    if (_amountError != null || _noteError != null) return;

    setState(() => _busy = true);
    try {
      await ref
          .read(apiProvider)
          .goals
          .createGoalEntry(
            goalId: widget.goal.id,
            body: CreateGoalEntryRequest(
              kind: _kind == EntryKind.deposit
                  ? CreateGoalEntryRequestKind.deposit
                  : CreateGoalEntryRequestKind.withdrawal,
              amount: amount!,
              note: note.isEmpty ? null : note,
            ),
          );
      ref.invalidate(goalsProvider);
      ref.invalidate(goalEntriesProvider(widget.goal.id));
      if (!mounted) return;
      Navigator.of(context).pop(
        _kind == EntryKind.deposit
            ? 'Setoran tercatat.'
            : 'Penarikan tercatat.',
      );
    } on Object catch (e) {
      final failure = ApiFailure.from(e);
      if (!mounted) return;
      if (failure is ConflictFailure || failure is NotFoundFailure) {
        ref.invalidate(goalsProvider);
      }
      setState(() {
        _busy = false;
        if (failure is ValidationFailure) {
          _amountError =
              failure.fields['amount'] ??
              (failure.code == 'INSUFFICIENT_SAVED' ? failure.message : null);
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
    final deposit = _kind == EntryKind.deposit;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      spacing: 16,
      children: [
        BauSegmented<EntryKind>(
          options: const {
            EntryKind.deposit: 'Setor',
            EntryKind.withdrawal: 'Tarik',
          },
          value: _kind,
          onChanged: _busy
              ? (_) {}
              : (k) => setState(() {
                  _kind = k;
                  _amountError = null;
                  _banner = null;
                }),
        ),
        if (_banner != null) BauBanner(_banner!, tone: BauBannerTone.error),
        BauTextField(
          label: 'Nominal',
          controller: _amount,
          kind: BauFieldKind.money,
          maxMoney: entryAmountMax,
          errorText: _amountError,
          enabled: !_busy,
        ),
        BauTextField(
          label: 'Catatan (opsional)',
          controller: _note,
          maxLength: entryNoteMax,
          errorText: _noteError,
          enabled: !_busy,
        ),
        BauButton(
          label: deposit ? 'Simpan setoran' : 'Simpan penarikan',
          onPressed: _busy ? null : _submit,
          loading: _busy,
        ),
      ],
    );
  }
}
