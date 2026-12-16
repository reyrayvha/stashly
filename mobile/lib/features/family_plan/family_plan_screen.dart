import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../api/stashly_api.dart';
import '../../core/failure.dart';
import '../../core/format/date.dart';
import '../../core/format/rupiah.dart';
import '../../ui/bau_avatar.dart';
import '../../ui/bau_badge.dart';
import '../../ui/bau_banner.dart';
import '../../ui/bau_button.dart';
import '../../ui/bau_form_shell.dart';
import '../../ui/bau_toast.dart';
import '../../ui/empty_state.dart';
import '../../ui/skeleton_block.dart';
import '../../ui/slot_grid.dart';
import '../../ui/status_toggle.dart';
import '../../ui/tokens.dart';
import 'family_plan_providers.dart';
import 'member_sheet.dart';

PayStatus _pay(PaymentStatus s) =>
    s == PaymentStatus.paid ? PayStatus.paid : PayStatus.unpaid;

/// Isi grid: satu sel per nomor slot 1..total; slot tanpa anggota kosong (FAM-025).
List<SlotCell> slotCells(FamilyPlan plan) {
  final bySlot = {for (final m in plan.members) m.slotNo: m};
  return [
    for (var i = 1; i <= plan.totalSlots; i++)
      bySlot[i] == null
          ? const SlotCell.empty()
          : SlotCell.filled(bySlot[i]!.displayName, _pay(bySlot[i]!.status)),
  ];
}

/// `Rp 186.000 / bln -> Rp 46.500 / org` (FAM-012).
String priceLine(FamilyPlan p) =>
    '${formatRupiah(p.price)} / bln \u2192 ${formatRupiah(p.sharePerSlot)} / org';

/// `4/4 SLOTS` (FAM-012).
String slotsLabel(FamilyPlan p) => '${p.filledSlots}/${p.totalSlots} SLOTS';

/// Layar Family Plan: kartu per plan dengan grid slot dan status bayar tiap anggota (FAM-012, 020..022, 025).
class FamilyPlanScreen extends ConsumerWidget {
  const FamilyPlanScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final plans = ref.watch(familyPlansProvider);
    return BauFormShell(
      title: 'Family Plan',
      fallback: '/radar',
      trailing: switch (plans.value) {
        final v? when v.isNotEmpty => BauBadge(
          formatPeriod(v.first.period),
          tone: BauBadgeTone.yellow,
        ),
        _ => null,
      },
      child: Padding(
        padding: const EdgeInsets.all(BauSpace.pageMargin),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: BauSpace.lg,
          children: switch (plans) {
            AsyncData(:final value) when value.isEmpty => [
              EmptyState(
                title: 'Belum ada family plan',
                message: 'Patungan akun seperti Netflix atau Spotify yang kamu catat muncul di sini.',
                actionLabel: '+ Buat plan',
                onAction: () => context.push('/family-plan/new'),
              ),
            ],
            AsyncData(:final value) => [
              for (var i = 0; i < value.length; i++)
                _PlanCard(plan: value[i], index: i),
              BauButton(
                label: '+ Buat plan',
                variant: BauButtonVariant.neutral,
                onPressed: () => context.push('/family-plan/new'),
              ),
            ],
            AsyncError(:final error) => [
              BauBanner(
                error is ApiFailure
                    ? error.message
                    : 'Terjadi kesalahan. Coba lagi.',
                tone: error is UnavailableFailure
                    ? BauBannerTone.info
                    : BauBannerTone.error,
              ),
              BauButton(
                label: 'Coba lagi',
                variant: BauButtonVariant.neutral,
                onPressed: () => ref.invalidate(familyPlansProvider),
              ),
            ],
            _ => const [SkeletonBlock(height: 260), SkeletonBlock(height: 260)],
          },
        ),
      ),
    );
  }
}

class _PlanCard extends ConsumerStatefulWidget {
  const _PlanCard({required this.plan, required this.index});

  final FamilyPlan plan;
  final int index;

  @override
  ConsumerState<_PlanCard> createState() => _PlanCardState();
}

class _PlanCardState extends ConsumerState<_PlanCard> {
  final _busy = <String>{};

  Future<void> _toggle(FamilyPlanMember m) async {
    if (_busy.contains(m.id)) return;
    setState(() => _busy.add(m.id));
    final failure = await ref
        .read(familyPlansProvider.notifier)
        .togglePayment(widget.plan, m);
    if (!mounted) return;
    setState(() => _busy.remove(m.id));
    if (failure != null) showBauToast(context, failure.message);
  }

  Future<void> _openSheet({FamilyPlanMember? member}) async {
    final message = await showMemberSheet(
      context,
      plan: widget.plan,
      member: member,
    );
    if (message != null && mounted) showBauToast(context, message);
  }

  @override
  Widget build(BuildContext context) {
    final plan = widget.plan;
    final members = [...plan.members]
      ..sort((a, b) => a.slotNo.compareTo(b.slotNo));
    final dark = widget.index.isEven;
    final headerBg = dark ? BauColors.ink : BauColors.cobalt;
    final headerFg = dark ? BauColors.onInk : BauColors.onCobalt;
    final full = plan.filledSlots >= plan.totalSlots;
    return Semantics(
      container: true,
      label: '${plan.name}, ${plan.filledSlots} dari ${plan.totalSlots} slot',
      child: Container(
        decoration: BoxDecoration(
          color: BauColors.card,
          border: Border.all(color: BauColors.ink, width: BauShape.border),
          boxShadow: BauShadow.lg,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Seluruh kepala kartu membuka form ubah; `UBAH` hanya penandanya.
            Semantics(
              button: true,
              label: 'Ubah plan ${plan.name}',
              onTap: () => context.push('/family-plan/${plan.id}/edit'),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => context.push('/family-plan/${plan.id}/edit'),
                child: Container(
                  decoration: BoxDecoration(
                    color: headerBg,
                    border: const Border(
                      bottom: BorderSide(
                        color: BauColors.ink,
                        width: BauShape.border,
                      ),
                    ),
                  ),
                  padding: const EdgeInsets.all(BauSpace.lg),
                  child: Row(
                    spacing: BauSpace.sm,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              plan.name.toUpperCase(),
                              style: BauText.titleMd.copyWith(color: headerFg),
                            ),
                            Text(
                              priceLine(plan),
                              style: BauText.bodySm.copyWith(
                                color: dark ? BauColors.cadmium : headerFg,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        spacing: BauSpace.xs,
                        children: [
                          BauBadge(
                            slotsLabel(plan),
                            tone: full
                                ? BauBadgeTone.cobalt
                                : BauBadgeTone.yellow,
                            borderColor: full ? BauColors.onCobalt : null,
                          ),
                          ExcludeSemantics(
                            child: Text(
                              'UBAH',
                              style: BauText.labelSm.copyWith(
                                color: headerFg,
                                decoration: TextDecoration.underline,
                                decorationColor: headerFg,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
            SlotGrid(slots: slotCells(plan)),
            const SizedBox(
              height: BauShape.border,
              child: ColoredBox(color: BauColors.ink),
            ),
            for (final (i, m) in members.indexed) ...[
              _MemberRow(
                member: m,
                share: plan.sharePerSlot,
                busy: _busy.contains(m.id),
                onToggle: () => _toggle(m),
                onEdit: m.isHost ? null : () => _openSheet(member: m),
              ),
              if (i < members.length - 1 || !full)
                const SizedBox(
                  height: BauShape.border,
                  child: ColoredBox(color: BauColors.ink),
                ),
            ],
            if (!full)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: BauSpace.lg),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${plan.totalSlots - plan.filledSlots} slot kosong tersedia',
                        style: BauText.bodyMd.copyWith(
                          color: BauColors.onSurfaceVariant,
                        ),
                      ),
                    ),
                    BauButton(
                      label: '+ Isi slot',
                      variant: BauButtonVariant.neutral,
                      size: BauButtonSize.small,
                      onPressed: _openSheet,
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

const _accents = [
  AvatarAccent.blue,
  AvatarAccent.red,
  AvatarAccent.yellow,
  AvatarAccent.black,
];

class _MemberRow extends StatelessWidget {
  const _MemberRow({
    required this.member,
    required this.share,
    required this.busy,
    required this.onToggle,
    required this.onEdit,
  });

  final FamilyPlanMember member;
  final int share;
  final bool busy;
  final VoidCallback onToggle;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    final highlight = !member.isHost && member.status == PaymentStatus.unpaid;
    return Container(
      color: highlight ? BauColors.tertiaryContainer : null,
      padding: const EdgeInsets.symmetric(
        horizontal: BauSpace.lg,
        vertical: BauSpace.sm,
      ),
      child: Row(
        spacing: BauSpace.sm,
        children: [
          Expanded(
            child: Semantics(
              button: onEdit != null,
              label: onEdit == null ? null : 'Ubah ${member.displayName}',
              onTap: onEdit,
              excludeSemantics: onEdit != null,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onEdit,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    minHeight: BauShape.minTouch,
                  ),
                  child: Row(
                    spacing: BauSpace.sm,
                    children: [
                      BauAvatar(
                        name: member.displayName,
                        accent: member.isHost
                            ? AvatarAccent.blue
                            : _accents[(member.slotNo - 1) % 4],
                        shape: (member.slotNo - 1) % 4 == 1
                            ? AvatarShape.square
                            : AvatarShape.circle,
                        size: 24,
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              member.isHost
                                  ? '${member.displayName} (Host)'
                                  : member.displayName,
                              style: BauText.titleMd,
                            ),
                            Text(
                              onEdit == null
                                  ? formatRupiah(share)
                                  : '${formatRupiah(share)} \u00b7 UBAH',
                              style: BauText.bodySm.copyWith(
                                color: BauColors.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          StatusToggle(
            status: _pay(member.status),
            isHost: member.isHost,
            loading: busy,
            onPressed: onToggle,
          ),
        ],
      ),
    );
  }
}
