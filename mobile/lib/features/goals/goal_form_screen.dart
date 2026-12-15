import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart' show Scaffold;

import '../../api/stashly_api.dart';
import '../../core/api_providers.dart';
import '../../core/failure.dart';
import '../../core/format/date.dart';
import '../../core/format/input_formatters.dart';
import '../../core/format/rupiah.dart';
import '../../ui/accent_shape.dart';
import '../../ui/bau_app_bar.dart';
import '../../ui/bau_avatar.dart' show AvatarShape;
import '../../ui/bau_banner.dart';
import '../../ui/bau_button.dart';
import '../../ui/bau_date_field.dart';
import '../../ui/bau_text_field.dart';
import '../../ui/bau_toast.dart';
import '../../ui/empty_state.dart';
import '../../ui/icons/bau_icons.dart';
import '../../ui/skeleton_block.dart';
import '../../ui/tokens.dart';
import 'goal_card.dart';
import 'goal_validation.dart';
import 'goals_providers.dart';

/// Form target baru (`goalId` null) atau ubah target (GOAL-001, 002, 004). Validasi klien sama dengan
/// kontrak; `422 fields` dari server ditempel ke field terkait. Tanpa optimistic update.
class GoalFormScreen extends ConsumerWidget {
  const GoalFormScreen({super.key, this.goalId});

  final String? goalId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = goalId;
    if (id == null) return const _GoalForm();
    final goals = ref.watch(goalsProvider);
    return switch (goals) {
      AsyncData(:final value) =>
        value.any((g) => g.id == id)
            ? _GoalForm(
                key: ValueKey(id),
                initial: value.firstWhere((g) => g.id == id),
              )
            : _Shell(
                title: 'Ubah target',
                child: EmptyState(
                  title: 'Target tidak ditemukan',
                  message: 'Target ini sudah tidak ada atau sudah diarsipkan.',
                  actionLabel: 'Kembali',
                  onAction: () => _leave(context),
                ),
              ),
      AsyncError(:final error) => _Shell(
        title: 'Ubah target',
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
                onPressed: () => ref.invalidate(goalsProvider),
              ),
            ],
          ),
        ),
      ),
      _ => const _Shell(
        title: 'Ubah target',
        child: Padding(
          padding: EdgeInsets.all(BauSpace.pageMargin),
          child: SkeletonBlock(height: 240),
        ),
      ),
    };
  }
}

void _leave(BuildContext context) {
  if (context.canPop()) {
    context.pop();
  } else {
    context.go('/goals');
  }
}

class _Shell extends StatelessWidget {
  const _Shell({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: [
          BauAppBar(title: title, onBack: () => _leave(context)),
          Expanded(child: SingleChildScrollView(child: child)),
        ],
      ),
    );
  }
}

class _GoalForm extends ConsumerStatefulWidget {
  const _GoalForm({super.key, this.initial});

  final Goal? initial;

  @override
  ConsumerState<_GoalForm> createState() => _GoalFormState();
}

class _GoalFormState extends ConsumerState<_GoalForm> {
  late final TextEditingController _name;
  late final TextEditingController _amount;
  DateTime? _date;
  late Accent _accent;
  late Shape _shape;
  bool _busy = false;
  GoalFormErrors _errors = const GoalFormErrors();
  String? _banner;

  bool get _editing => widget.initial != null;
  DateTime? get _initialDate =>
      widget.initial == null ? null : parseApiDate(widget.initial!.targetDate);

  @override
  void initState() {
    super.initState();
    final g = widget.initial;
    _name = TextEditingController(text: g?.name ?? '');
    _amount = TextEditingController(
      text: g == null ? '' : formatRupiah(g.targetAmount).substring(3),
    );
    _date = _initialDate;
    _accent = g?.accent ?? Accent.blue;
    _shape = g?.shape ?? Shape.square;
  }

  @override
  void dispose() {
    _name.dispose();
    _amount.dispose();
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
        _errors = GoalFormErrors(name: _errors.name, amount: _errors.amount);
      });
    }
  }

  Future<void> _submit() async {
    final today = dateOnly(DateTime.now());
    final amount = parseRupiah(_amount.text);
    var errors = validateGoalForm(
      name: _name.text,
      amount: amount,
      date: _date,
      today: today,
    );
    // Tanggal lama yang sudah lewat tidak dipersoalkan selama tidak diubah (GOAL-004 hanya menuntut tanggal BARU).
    if (_editing && _date != null && _date == _initialDate) {
      errors = GoalFormErrors(name: errors.name, amount: errors.amount);
    }
    setState(() {
      _errors = errors;
      _banner = null;
    });
    if (!errors.isValid) return;

    setState(() => _busy = true);
    try {
      final api = ref.read(apiProvider);
      final name = _name.text.trim();
      final g = widget.initial;
      var saved = true;
      if (g == null) {
        await api.goals.createGoal(
          body: GoalInput(
            name: name,
            targetAmount: amount!,
            targetDate: toApiDate(_date!),
            accent: _accent,
            shape: _shape,
          ),
        );
      } else {
        final patch = GoalPatch(
          name: name == g.name ? null : name,
          targetAmount: amount == g.targetAmount ? null : amount,
          targetDate: _date == _initialDate ? null : toApiDate(_date!),
          accent: _accent == g.accent ? null : _accent,
          shape: _shape == g.shape ? null : _shape,
        );
        final changed =
            patch.name != null ||
            patch.targetAmount != null ||
            patch.targetDate != null ||
            patch.accent != null ||
            patch.shape != null;
        if (changed) {
          await api.goals.updateGoal(goalId: g.id, body: patch);
        } else {
          saved = false;
        }
      }
      if (saved) ref.invalidate(goalsProvider);
      if (!mounted) return;
      if (saved) {
        showBauToast(context, _editing ? 'Target disimpan.' : 'Target dibuat.');
      }
      _leave(context);
    } on Object catch (e) {
      final failure = ApiFailure.from(e);
      if (!mounted) return;
      if (failure is NotFoundFailure || failure is ConflictFailure) {
        ref.invalidate(goalsProvider);
      }
      setState(() {
        _busy = false;
        if (failure is ValidationFailure && failure.fields.isNotEmpty) {
          final f = failure.fields;
          _errors = GoalFormErrors(
            name: f['name'],
            amount: f['target_amount'],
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
          _banner = other.isNotEmpty
              ? other.join(' ')
              : (_errors.isValid ? failure.message : null);
        } else {
          _banner = failure.message;
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return _Shell(
      title: _editing ? 'Ubah target' : 'Target baru',
      child: Padding(
        padding: const EdgeInsets.all(BauSpace.pageMargin),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: BauSpace.lg,
          children: [
            if (_banner != null) BauBanner(_banner!, tone: BauBannerTone.error),
            BauTextField(
              label: 'Nama target',
              controller: _name,
              maxLength: goalNameMax,
              errorText: _errors.name,
              enabled: !_busy,
            ),
            BauTextField(
              label: 'Nominal target',
              controller: _amount,
              kind: BauFieldKind.money,
              maxMoney: goalAmountMax,
              errorText: _errors.amount,
              helperText: 'Rp 1.000 sampai Rp 10.000.000.000.',
              enabled: !_busy,
            ),
            BauDateField(
              label: 'Tanggal target',
              value: _date,
              onTap: _pickDate,
              errorText: _errors.date,
              enabled: !_busy,
            ),
            _ChoiceRow<Accent>(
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
            _ChoiceRow<Shape>(
              label: 'Bentuk',
              value: _shape,
              enabled: !_busy,
              options: {for (final s in Shape.values) s: _shapeName(s)},
              preview: (s) => AccentShape(
                accent: avatarAccent(_accent),
                shape: avatarShape(s),
                size: 32,
              ),
              onChanged: (s) => setState(() => _shape = s),
            ),
            BauButton(
              label: 'Simpan',
              onPressed: _busy ? null : _submit,
              loading: _busy,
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

String _shapeName(Shape s) => switch (s) {
  Shape.square => 'Persegi',
  Shape.circle => 'Lingkaran',
  Shape.triangle => 'Segitiga',
};

/// Pilihan satu dari beberapa tile bergambar. Terpilih: bingkai tebal + tanda centang + teks nama
/// (tidak hanya warna).
class _ChoiceRow<T> extends StatelessWidget {
  const _ChoiceRow({
    required this.label,
    required this.value,
    required this.options,
    required this.preview,
    required this.onChanged,
    required this.enabled,
  });

  final String label;
  final T value;
  final Map<T, String> options;
  final Widget Function(T) preview;
  final ValueChanged<T> onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label.toUpperCase(), style: BauText.labelSm),
        const SizedBox(height: BauSpace.xs),
        Row(
          spacing: BauSpace.sm,
          children: [
            for (final e in options.entries)
              Expanded(
                child: Semantics(
                  button: true,
                  selected: e.key == value,
                  enabled: enabled,
                  label: '$label ${e.value}',
                  onTap: enabled ? () => onChanged(e.key) : null,
                  child: ExcludeSemantics(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: enabled ? () => onChanged(e.key) : null,
                      child: Container(
                        constraints: const BoxConstraints(
                          minHeight: BauShape.minTouch + 24,
                        ),
                        padding: const EdgeInsets.symmetric(
                          vertical: BauSpace.sm,
                        ),
                        decoration: BoxDecoration(
                          color: BauColors.card,
                          border: Border.all(
                            color: BauColors.ink,
                            width: e.key == value ? 4 : BauShape.border,
                          ),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          spacing: BauSpace.xs,
                          children: [
                            preview(e.key),
                            Text(
                              e.value,
                              style: BauText.labelSm,
                              textAlign: TextAlign.center,
                            ),
                            SizedBox(
                              height: 16,
                              child: e.key == value
                                  ? const BauIcon(BauIconKind.check, size: 16)
                                  : null,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}
