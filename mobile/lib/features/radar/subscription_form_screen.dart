import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../api/stashly_api.dart';
import '../../core/api_providers.dart';
import '../../core/failure.dart';
import '../../core/format/date.dart';
import '../../core/format/input_formatters.dart';
import '../../core/format/rupiah.dart';
import '../../ui/accent_shape.dart';
import '../../ui/bau_avatar.dart' show AvatarShape;
import '../../ui/bau_banner.dart';
import '../../ui/bau_button.dart';
import '../../ui/bau_choice_row.dart';
import '../../ui/bau_date_field.dart';
import '../../ui/bau_dialog.dart';
import '../../ui/bau_form_shell.dart';
import '../../ui/bau_segmented.dart';
import '../../ui/bau_switch.dart';
import '../../ui/bau_text_field.dart';
import '../../core/push/push_providers.dart';
import '../../ui/bau_toast.dart';
import '../../ui/empty_state.dart';
import '../../ui/skeleton_block.dart';
import '../../ui/tokens.dart';
import '../goals/goal_card.dart' show avatarAccent;
import 'radar_providers.dart';
import 'subscription_validation.dart';

/// Form langganan baru (`subscriptionId` null) atau ubah, plus arsip (SUB-001, 002, 004, 005).
/// Data ubah diambil dari `subscriptionsProvider` (tidak ada GET per id di kontrak).
class SubscriptionFormScreen extends ConsumerWidget {
  const SubscriptionFormScreen({super.key, this.subscriptionId});

  final String? subscriptionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = subscriptionId;
    if (id == null) return const _SubscriptionForm();
    final subs = ref.watch(subscriptionsProvider);
    return switch (subs) {
      AsyncData(:final value) =>
        value.items.any((s) => s.id == id)
            ? _SubscriptionForm(
                key: ValueKey(id),
                initial: value.items.firstWhere((s) => s.id == id),
              )
            : BauFormShell(
                title: 'Ubah langganan',
                fallback: '/radar',
                child: EmptyState(
                  title: 'Langganan tidak ditemukan',
                  message:
                      'Langganan ini sudah tidak ada atau sudah diarsipkan.',
                  actionLabel: 'Kembali',
                  onAction: () => leaveForm(context, fallback: '/radar'),
                ),
              ),
      AsyncError(:final error) => BauFormShell(
        title: 'Ubah langganan',
        fallback: '/radar',
        child: Padding(
          padding: const EdgeInsets.all(BauSpace.pageMargin),
          child: Column(
            spacing: BauSpace.md,
            children: [
              BauBanner(
                error is ApiFailure ? error.message : 'Terjadi kesalahan.',
                tone: BauBannerTone.error,
              ),
              BauButton(
                label: 'Coba lagi',
                variant: BauButtonVariant.neutral,
                onPressed: () => ref.invalidate(subscriptionsProvider),
              ),
            ],
          ),
        ),
      ),
      _ => const BauFormShell(
        title: 'Ubah langganan',
        fallback: '/radar',
        child: Padding(
          padding: EdgeInsets.all(BauSpace.pageMargin),
          child: SkeletonBlock(height: 240),
        ),
      ),
    };
  }
}

class _SubscriptionForm extends ConsumerStatefulWidget {
  const _SubscriptionForm({super.key, this.initial});

  final Subscription? initial;

  @override
  ConsumerState<_SubscriptionForm> createState() => _SubscriptionFormState();
}

class _SubscriptionFormState extends ConsumerState<_SubscriptionForm> {
  late final TextEditingController _name;
  late final TextEditingController _amount;
  late final TextEditingController _label;
  DateTime? _date;
  late SubscriptionInputCycle _cycle;
  late Accent _accent;
  late bool _autoRenew;
  bool _busy = false;
  SubscriptionFormErrors _errors = const SubscriptionFormErrors();
  String? _banner;

  bool get _editing => widget.initial != null;
  DateTime? get _initialDate =>
      widget.initial == null ? null : parseApiDate(widget.initial!.nextDueDate);

  @override
  void initState() {
    super.initState();
    final s = widget.initial;
    _name = TextEditingController(text: s?.name ?? '');
    _amount = TextEditingController(
      text: s == null ? '' : formatRupiah(s.amount).substring(3),
    );
    _label = TextEditingController(text: s?.paymentLabel ?? '');
    _date = _initialDate;
    _cycle = s?.cycle ?? SubscriptionInputCycle.monthly;
    _accent = s?.accent ?? Accent.blue;
    _autoRenew = s?.autoRenew ?? true;
  }

  @override
  void dispose() {
    _name.dispose();
    _amount.dispose();
    _label.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final today = dateOnly(DateTime.now());
    final current = _date;
    final picked = await showBauDatePicker(
      context,
      initial: current != null && !current.isBefore(today) ? current : today,
      first: today,
      last: DateTime(today.year + 10, today.month, today.day),
    );
    if (picked != null && mounted) {
      setState(() {
        _date = dateOnly(picked);
        _errors = SubscriptionFormErrors(
          name: _errors.name,
          amount: _errors.amount,
          label: _errors.label,
        );
      });
    }
  }

  Future<void> _submit() async {
    final today = dateOnly(DateTime.now());
    final amount = parseRupiah(_amount.text);
    // Tanggal lama yang sudah lewat tidak dipersoalkan selama tidak diubah.
    final dateChanged = !_editing || _date != _initialDate;
    final errors = validateSubscriptionForm(
      name: _name.text,
      amount: amount,
      date: _date,
      label: _label.text,
      today: today,
      checkDate: dateChanged,
    );
    setState(() {
      _errors = errors;
      _banner = null;
    });
    if (!errors.isValid) return;

    setState(() => _busy = true);
    try {
      final name = _name.text.trim();
      final label = _label.text.trim();
      final s = widget.initial;
      var saved = true;
      if (s == null) {
        await ref
            .read(apiProvider)
            .subscriptions
            .createSubscription(
              body: SubscriptionInput(
                name: name,
                amount: amount!,
                cycle: _cycle,
                nextDueDate: toApiDate(_date!),
                accent: _accent,
                paymentLabel: label.isEmpty ? null : label,
                autoRenew: _autoRenew,
              ),
            );
      } else {
        final clearLabel = label.isEmpty && (s.paymentLabel ?? '').isNotEmpty;
        final patch = SubscriptionPatch(
          name: name == s.name ? null : name,
          amount: amount == s.amount ? null : amount,
          cycle: _cycle == s.cycle
              ? null
              : (_cycle == SubscriptionInputCycle.monthly
                    ? SubscriptionPatchCycle.monthly
                    : SubscriptionPatchCycle.yearly),
          nextDueDate: _date == _initialDate ? null : toApiDate(_date!),
          paymentLabel: label.isEmpty || label == s.paymentLabel ? null : label,
          accent: _accent == s.accent ? null : _accent,
          autoRenew: _autoRenew == s.autoRenew ? null : _autoRenew,
        );
        final changed =
            patch.name != null ||
            patch.amount != null ||
            patch.cycle != null ||
            patch.nextDueDate != null ||
            patch.paymentLabel != null ||
            patch.accent != null ||
            patch.autoRenew != null;
        if (clearLabel) {
          // Model generate tidak bisa mengirim `null` eksplisit (PATCH menghapus label), jadi lewat Dio langsung.
          await ref
              .read(dioProvider)
              .patch<Object?>(
                '/subscriptions/${s.id}',
                data: {...patch.toJson(), 'payment_label': null},
              );
        } else if (changed) {
          await ref
              .read(apiProvider)
              .subscriptions
              .updateSubscription(subscriptionId: s.id, body: patch);
        } else {
          saved = false;
        }
      }
      if (saved) ref.invalidate(subscriptionsProvider);
      if (saved && !_editing) {
        ref.read(notificationPromptProvider.notifier).request();
      }
      if (!mounted) return;
      if (saved) {
        showBauToast(
          context,
          _editing ? 'Langganan disimpan.' : 'Langganan dibuat.',
        );
      }
      leaveForm(context, fallback: '/radar');
    } on Object catch (e) {
      final failure = ApiFailure.from(e);
      if (!mounted) return;
      if (failure is NotFoundFailure || failure is ConflictFailure) {
        ref.invalidate(subscriptionsProvider);
      }
      setState(() {
        _busy = false;
        if (failure is ValidationFailure && failure.fields.isNotEmpty) {
          final f = failure.fields;
          _errors = SubscriptionFormErrors(
            name: f['name'],
            amount: f['amount'],
            date: f['next_due_date'],
            label: f['payment_label'],
          );
          final other = [
            for (final x in f.entries)
              if (!const {
                'name',
                'amount',
                'next_due_date',
                'payment_label',
              }.contains(x.key))
                x.value,
          ];
          _banner = other.isNotEmpty
              ? other.join(' ')
              : (_errors.isValid ? failure.message : null);
        } else if (failure is ValidationFailure &&
            failure.code == 'PAYMENT_LABEL_LOOKS_SENSITIVE') {
          _errors = SubscriptionFormErrors(label: failure.message);
        } else {
          _banner = failure.message;
        }
      });
    }
  }

  Future<void> _archive() async {
    final s = widget.initial!;
    final ok = await showBauDialog(
      context,
      title: 'Arsipkan langganan?',
      message:
          '"${s.name}" hilang dari Radar dan total bulanan, dan pengingat yang belum terkirim dibatalkan.',
      confirmLabel: 'Arsipkan',
      kind: BauDialogKind.destructive,
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await ref
          .read(apiProvider)
          .subscriptions
          .archiveSubscription(subscriptionId: s.id);
      ref.invalidate(subscriptionsProvider);
      if (!mounted) return;
      showBauToast(context, 'Langganan diarsipkan.');
      context.go('/radar');
    } on Object catch (e) {
      final failure = ApiFailure.from(e);
      if (!mounted) return;
      if (failure is NotFoundFailure || failure is ConflictFailure) {
        ref.invalidate(subscriptionsProvider);
      }
      setState(() {
        _busy = false;
        _banner = failure.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return BauFormShell(
      title: _editing ? 'Ubah langganan' : 'Langganan baru',
      fallback: '/radar',
      child: Padding(
        padding: const EdgeInsets.all(BauSpace.pageMargin),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: BauSpace.lg,
          children: [
            if (_banner != null) BauBanner(_banner!, tone: BauBannerTone.error),
            BauTextField(
              label: 'Nama layanan',
              controller: _name,
              maxLength: subNameMax,
              errorText: _errors.name,
              enabled: !_busy,
            ),
            BauTextField(
              label: 'Nominal tagihan',
              controller: _amount,
              kind: BauFieldKind.money,
              maxMoney: subAmountMax,
              errorText: _errors.amount,
              helperText: 'Rp 1.000 sampai Rp 100.000.000.',
              enabled: !_busy,
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('SIKLUS', style: BauText.labelSm),
                const SizedBox(height: BauSpace.xs),
                BauSegmented<SubscriptionInputCycle>(
                  options: const {
                    SubscriptionInputCycle.monthly: 'Bulanan',
                    SubscriptionInputCycle.yearly: 'Tahunan',
                  },
                  value: _cycle,
                  onChanged: _busy ? (_) {} : (c) => setState(() => _cycle = c),
                ),
              ],
            ),
            BauDateField(
              label: 'Tanggal tagih berikutnya',
              value: _date,
              onTap: _pickDate,
              errorText: _errors.date,
              enabled: !_busy,
            ),
            BauTextField(
              label: 'Metode bayar (opsional)',
              controller: _label,
              maxLength: subLabelMax,
              errorText: _errors.label,
              helperText: 'Nama saja, mis. "Gopay Auto". Jangan isi nomor kartu atau rekening.',
              enabled: !_busy,
            ),
            BauChoiceRow<Accent>(
              label: 'Warna',
              value: _accent,
              enabled: !_busy,
              options: {for (final a in Accent.values) a: _accentName(a)},
              preview: (a) => AccentShape(
                accent: avatarAccent(a),
                shape: AvatarShape.square,
                size: 32,
              ),
              onChanged: (a) => setState(() => _accent = a),
            ),
            BauSwitch(
              label: 'Perpanjang otomatis',
              value: _autoRenew,
              onChanged: _busy ? null : (v) => setState(() => _autoRenew = v),
            ),
            Text(
              _autoRenew
                  ? 'Setelah jatuh tempo, tanggal tagih maju satu siklus.'
                  : 'Setelah jatuh tempo, langganan diarsipkan otomatis.',
              style: BauText.bodySm.copyWith(color: BauColors.onSurfaceVariant),
            ),
            BauButton(
              label: 'Simpan',
              onPressed: _busy ? null : _submit,
              loading: _busy,
            ),
            if (_editing)
              BauButton(
                label: 'Arsipkan',
                variant: BauButtonVariant.danger,
                onPressed: _busy ? null : _archive,
              ),
          ],
        ),
      ),
    );
  }
}

String _accentName(Accent a) => switch (a) {
  Accent.blue => 'Biru',
  Accent.red => 'Merah',
  Accent.yellow => 'Kuning',
  Accent.black => 'Hitam',
};
