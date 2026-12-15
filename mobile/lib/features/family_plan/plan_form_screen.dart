import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../api/stashly_api.dart';
import '../../core/api_providers.dart';
import '../../core/failure.dart';
import '../../core/format/input_formatters.dart';
import '../../core/format/rupiah.dart';
import '../../ui/bau_banner.dart';
import '../../ui/bau_button.dart';
import '../../ui/bau_dialog.dart';
import '../../ui/bau_form_shell.dart';
import '../../ui/bau_stepper.dart';
import '../../ui/bau_text_field.dart';
import '../../ui/bau_toast.dart';
import '../../ui/empty_state.dart';
import '../../ui/icons/bau_icons.dart';
import '../../ui/skeleton_block.dart';
import '../../ui/tokens.dart';
import '../radar/radar_providers.dart';
import 'family_plan_providers.dart';
import 'family_validation.dart';

/// Form buat (`planId` null) atau ubah family plan, plus hapus plan (FAM-001, 002, 005, 007).
class PlanFormScreen extends ConsumerWidget {
  const PlanFormScreen({super.key, this.planId});

  final String? planId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = planId;
    if (id == null) return const _PlanForm();
    final plans = ref.watch(familyPlansProvider);
    return switch (plans) {
      AsyncData(:final value) =>
        value.any((p) => p.id == id)
            ? _PlanForm(
                key: ValueKey(id),
                initial: value.firstWhere((p) => p.id == id),
              )
            : BauFormShell(
                title: 'Ubah plan',
                fallback: '/family-plan',
                child: EmptyState(
                  title: 'Plan tidak ditemukan',
                  message: 'Plan ini sudah tidak ada.',
                  actionLabel: 'Kembali',
                  onAction: () => leaveForm(context, fallback: '/family-plan'),
                ),
              ),
      AsyncError(:final error) => BauFormShell(
        title: 'Ubah plan',
        fallback: '/family-plan',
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
                onPressed: () => ref.invalidate(familyPlansProvider),
              ),
            ],
          ),
        ),
      ),
      _ => const BauFormShell(
        title: 'Ubah plan',
        fallback: '/family-plan',
        child: Padding(
          padding: EdgeInsets.all(BauSpace.pageMargin),
          child: SkeletonBlock(height: 240),
        ),
      ),
    };
  }
}

class _PlanForm extends ConsumerStatefulWidget {
  const _PlanForm({super.key, this.initial});

  final FamilyPlan? initial;

  @override
  ConsumerState<_PlanForm> createState() => _PlanFormState();
}

class _PlanFormState extends ConsumerState<_PlanForm> {
  late final TextEditingController _name;
  late final TextEditingController _price;
  late int _slots;
  String? _subscriptionId;
  bool _busy = false;
  PlanFormErrors _errors = const PlanFormErrors();
  String? _banner;

  bool get _editing => widget.initial != null;

  @override
  void initState() {
    super.initState();
    final p = widget.initial;
    _name = TextEditingController(text: p?.name ?? '');
    _price = TextEditingController(
      text: p == null ? '' : formatRupiah(p.price).substring(3),
    );
    _slots = p?.totalSlots ?? 4;
    _subscriptionId = p?.subscriptionId;
  }

  @override
  void dispose() {
    _name.dispose();
    _price.dispose();
    super.dispose();
  }

  Subscription? _linked(List<Subscription> subs) {
    for (final s in subs) {
      if (s.id == _subscriptionId) return s;
    }
    return null;
  }

  Future<void> _submit(List<Subscription> subs) async {
    final linked = _linked(subs);
    final price = parseRupiah(_price.text);
    final errors = validatePlanForm(
      name: _name.text,
      price: price,
      priceFromSubscription: linked != null,
    );
    setState(() {
      _errors = errors;
      _banner = null;
    });
    if (!errors.isValid) return;

    setState(() => _busy = true);
    try {
      final name = _name.text.trim();
      final p = widget.initial;
      final api = ref.read(apiProvider).familyPlans;
      var saved = true;
      if (p == null) {
        await api.createFamilyPlan(
          body: FamilyPlanInput(
            name: name,
            totalSlots: _slots,
            subscriptionId: linked?.id,
            price: linked == null ? price : null,
          ),
        );
      } else {
        final relink = _subscriptionId != p.subscriptionId;
        final unlink = relink && _subscriptionId == null;
        final patch = FamilyPlanPatch(
          name: name == p.name ? null : name,
          totalSlots: _slots == p.totalSlots ? null : _slots,
          subscriptionId: relink && !unlink ? _subscriptionId : null,
          price: linked != null || price == p.price ? null : price,
        );
        final changed =
            patch.name != null ||
            patch.totalSlots != null ||
            patch.subscriptionId != null ||
            patch.price != null;
        if (unlink) {
          // Model generate tidak bisa mengirim `null` eksplisit; melepas tautan lewat Dio langsung.
          await ref
              .read(dioProvider)
              .patch<Object?>(
                '/family-plans/${p.id}',
                data: {...patch.toJson(), 'subscription_id': null},
              );
        } else if (changed) {
          await api.updateFamilyPlan(planId: p.id, body: patch);
        } else {
          saved = false;
        }
      }
      if (saved) {
        ref.invalidate(familyPlansProvider);
        ref.invalidate(subscriptionsProvider);
      }
      if (!mounted) return;
      if (saved) {
        showBauToast(context, _editing ? 'Plan disimpan.' : 'Plan dibuat.');
      }
      leaveForm(context, fallback: '/family-plan');
    } on Object catch (e) {
      _fail(e);
    }
  }

  void _fail(Object e) {
    final failure = ApiFailure.from(e);
    if (!mounted) return;
    if (failure is NotFoundFailure || failure is ConflictFailure) {
      ref.invalidate(familyPlansProvider);
      ref.invalidate(subscriptionsProvider);
    }
    setState(() {
      _busy = false;
      if (failure is ValidationFailure && failure.fields.isNotEmpty) {
        final f = failure.fields;
        _errors = PlanFormErrors(
          name: f['name'],
          price: f['price'] ?? f['amount'],
        );
        final other = [
          for (final x in f.entries)
            if (!const {'name', 'price', 'amount'}.contains(x.key)) x.value,
        ];
        _banner = other.isEmpty ? null : other.join(' ');
      } else {
        _banner = failure.message;
      }
    });
  }

  Future<void> _delete() async {
    final p = widget.initial!;
    final ok = await showBauDialog(
      context,
      title: 'Hapus plan?',
      message:
          '"${p.name}" dan semua anggotanya dihapus beserta status bayarnya. Langganan yang tertaut tidak ikut terhapus.',
      confirmLabel: 'Hapus',
      kind: BauDialogKind.destructive,
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await ref.read(apiProvider).familyPlans.deleteFamilyPlan(planId: p.id);
      ref.invalidate(familyPlansProvider);
      ref.invalidate(subscriptionsProvider);
      if (!mounted) return;
      showBauToast(context, 'Plan dihapus.');
      leaveForm(context, fallback: '/family-plan');
    } on Object catch (e) {
      _fail(e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final subs =
        ref.watch(subscriptionsProvider).value?.items ?? const <Subscription>[];
    final own = widget.initial?.id;
    // Langganan yang sudah tertaut ke plan lain tidak bisa dipilih (FAM-002); server tetap penentu.
    final choices = [
      for (final s in subs)
        if (s.familyPlanId == null || s.familyPlanId == own) s,
    ];
    final linked = _linked(subs);
    return BauFormShell(
      title: _editing ? 'Ubah plan' : 'Plan baru',
      fallback: '/family-plan',
      child: Padding(
        padding: const EdgeInsets.all(BauSpace.pageMargin),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: BauSpace.lg,
          children: [
            if (_banner != null) BauBanner(_banner!, tone: BauBannerTone.error),
            BauTextField(
              label: 'Nama plan',
              controller: _name,
              maxLength: planNameMax,
              errorText: _errors.name,
              enabled: !_busy,
            ),
            if (choices.isNotEmpty || _subscriptionId != null)
              _LinkPicker(
                choices: choices,
                selected: _subscriptionId,
                enabled: !_busy,
                onChanged: (id) => setState(() => _subscriptionId = id),
              ),
            if (linked != null)
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('HARGA PER BULAN', style: BauText.labelSm),
                  const SizedBox(height: BauSpace.xs),
                  Text(
                    formatRupiah(linked.monthlyEquivalent),
                    style: BauText.titleMd,
                  ),
                  Text(
                    'Mengikuti langganan yang ditautkan.',
                    style: BauText.bodySm.copyWith(
                      color: BauColors.onSurfaceVariant,
                    ),
                  ),
                ],
              )
            else
              BauTextField(
                label: 'Harga per bulan',
                controller: _price,
                kind: BauFieldKind.money,
                maxMoney: planPriceMax,
                errorText: _errors.price,
                helperText: 'Rp 1.000 sampai Rp 10.000.000.',
                enabled: !_busy,
              ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('JUMLAH SLOT', style: BauText.labelSm),
                const SizedBox(height: BauSpace.xs),
                BauStepper(
                  value: _slots,
                  min: planSlotsMin,
                  max: planSlotsMax,
                  onChanged: _busy ? (_) {} : (v) => setState(() => _slots = v),
                ),
              ],
            ),
            BauButton(
              label: 'Simpan',
              onPressed: _busy ? null : () => _submit(subs),
              loading: _busy,
            ),
            if (_editing)
              BauButton(
                label: 'Hapus plan',
                variant: BauButtonVariant.danger,
                onPressed: _busy ? null : _delete,
              ),
          ],
        ),
      ),
    );
  }
}

class _LinkPicker extends StatelessWidget {
  const _LinkPicker({
    required this.choices,
    required this.selected,
    required this.enabled,
    required this.onChanged,
  });

  final List<Subscription> choices;
  final String? selected;
  final bool enabled;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: BauSpace.sm,
      children: [
        const Text('TAUTKAN KE LANGGANAN (OPSIONAL)', style: BauText.labelSm),
        _Option(
          label: 'Tanpa langganan',
          selected: selected == null,
          enabled: enabled,
          onTap: () => onChanged(null),
        ),
        for (final s in choices)
          _Option(
            label: s.name,
            detail: formatRupiah(s.monthlyEquivalent),
            selected: selected == s.id,
            enabled: enabled,
            onTap: () => onChanged(s.id),
          ),
      ],
    );
  }
}

class _Option extends StatelessWidget {
  const _Option({
    required this.label,
    required this.selected,
    required this.enabled,
    required this.onTap,
    this.detail,
  });

  final String label;
  final String? detail;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      enabled: enabled,
      label: 'Langganan $label',
      onTap: enabled ? onTap : null,
      child: ExcludeSemantics(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: enabled ? onTap : null,
          child: Container(
            constraints: const BoxConstraints(minHeight: BauShape.minTouch),
            padding: const EdgeInsets.symmetric(horizontal: BauSpace.md),
            decoration: BoxDecoration(
              color: BauColors.card,
              border: Border.all(
                color: BauColors.ink,
                width: selected ? 4 : BauShape.border,
              ),
            ),
            child: Row(
              spacing: BauSpace.sm,
              children: [
                SizedBox(
                  width: 20,
                  child: selected
                      ? const BauIcon(
                          BauIconKind.check,
                          size: 20,
                          color: BauColors.ink,
                        )
                      : null,
                ),
                Expanded(child: Text(label, style: BauText.titleMd)),
                if (detail != null)
                  Text(
                    detail!,
                    style: BauText.bodySm.copyWith(
                      color: BauColors.onSurfaceVariant,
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
