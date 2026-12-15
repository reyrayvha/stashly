import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../api/stashly_api.dart';
import '../../core/failure.dart';
import '../../core/format/date.dart';
import '../../core/format/rupiah.dart';
import '../../ui/accent_shape.dart';
import '../../ui/bau_avatar.dart';
import '../../ui/bau_badge.dart';
import '../../ui/bau_banner.dart';
import '../../ui/bau_button.dart';
import '../../ui/empty_state.dart';
import '../../ui/icons/bau_icons.dart';
import '../../ui/rupiah_text.dart';
import '../../ui/skeleton_block.dart';
import '../../ui/tokens.dart';
import '../goals/goal_card.dart' show avatarAccent, avatarShape;
import 'home_providers.dart';

/// Badge pertumbuhan (HOME-003/004): `BARU` bila tidak ada pembanding, `+x% BLN INI`, atau `-x% BLN INI` (merah).
({String text, BauBadgeTone tone}) growthBadge(int? percent) {
  if (percent == null) return (text: 'BARU', tone: BauBadgeTone.yellow);
  if (percent < 0) return (text: '$percent% BLN INI', tone: BauBadgeTone.red);
  return (text: '+$percent% BLN INI', tone: BauBadgeTone.cobalt);
}

/// `{n} Target Pribadi + {m} Brankas Bareng` (HOME-002).
String homeSubtitle(int goals, int vaults) =>
    '$goals Target Pribadi + $vaults Brankas Bareng';

/// Ringkasan pintasan Family Plan (HOME-032): `Netflix 4/4 (1 Belum) • Spotify 5/6 (2 Belum)`.
String familySummary(List<DashboardFamilyPlansItem> plans) => plans
    .map(
      (p) =>
          '${p.name} ${p.filledSlots}/${p.totalSlots}'
          '${p.unpaidCount > 0 ? ' (${p.unpaidCount} Belum)' : ''}',
    )
    .join(' \u2022 ');

/// Tab Home (mockup home.html): ringkasan tabungan, strip beban, banner H-3, dan pintasan.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dash = ref.watch(dashboardProvider);
    return ListView(
      padding: const EdgeInsets.all(BauSpace.pageMargin),
      children: switch (dash) {
        AsyncData(:final value) => [_Body(d: value)],
        AsyncError(:final error) => [
          BauBanner(
            error is ApiFailure ? error.message : 'Terjadi kesalahan.',
            tone: BauBannerTone.error,
          ),
          const SizedBox(height: BauSpace.md),
          BauButton(
            label: 'Coba lagi',
            onPressed: () => ref.invalidate(dashboardProvider),
          ),
        ],
        _ => const [
          SkeletonBlock(height: 170),
          SizedBox(height: BauSpace.lg),
          SkeletonBlock(height: 110),
          SizedBox(height: BauSpace.lg),
          SkeletonBlock(height: 110),
        ],
      },
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({required this.d});

  final Dashboard d;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Hero(d: d),
        if (d.dueSoon.isNotEmpty) ...[
          const SizedBox(height: BauSpace.lg),
          _DueBanner(items: d.dueSoon),
        ],
        _Section(
          title: 'TARGET PRIBADI',
          link: d.goals.isEmpty ? null : 'LIHAT SEMUA',
          onLink: () => context.go('/goals'),
          child: d.goals.isEmpty
              ? EmptyState(
                  title: 'Belum ada target',
                  message: 'Mulai menabung untuk sesuatu yang kamu mau.',
                  actionLabel: 'Buat target',
                  onAction: () => context.push('/goals/new'),
                )
              : IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: BauSpace.md,
                    children: [
                      for (final g in d.goals)
                        Expanded(child: _GoalTile(goal: g)),
                      if (d.goals.length == 1)
                        const Expanded(child: SizedBox()),
                    ],
                  ),
                ),
        ),
        _Section(
          title: 'BRANKAS BARENG',
          link: d.vaults.isEmpty ? null : 'KELOLA',
          onLink: () => context.go('/co-save'),
          child: d.vaults.isEmpty
              ? EmptyState(
                  title: 'Belum ada brankas bareng',
                  message: 'Menabung bersama teman dengan catatan transparan.',
                  actionLabel: 'Buat brankas',
                  onAction: () => context.push('/co-save/new'),
                )
              : Column(
                  spacing: BauSpace.md,
                  children: [for (final v in d.vaults) _VaultTile(vault: v)],
                ),
        ),
        const SizedBox(height: BauSpace.md),
        _FamilyShortcut(plans: d.familyPlans),
      ],
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero({required this.d});

  final Dashboard d;

  @override
  Widget build(BuildContext context) {
    final badge = growthBadge(d.growthPercentThisMonth);
    return Container(
      decoration: BoxDecoration(
        color: BauColors.card,
        border: Border.all(color: BauColors.ink, width: BauShape.border),
        boxShadow: BauShadow.lg,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.all(BauSpace.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: BauSpace.xs,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'TOTAL TABUNGAN',
                        style: BauText.labelSm.copyWith(
                          color: BauColors.onSurfaceVariant,
                        ),
                      ),
                    ),
                    BauBadge(badge.text, tone: badge.tone),
                  ],
                ),
                RupiahText(d.totalSavings, style: BauText.displayLg),
                Text(
                  homeSubtitle(d.goalCount, d.vaultCount),
                  style: BauText.bodySm.copyWith(
                    color: BauColors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          Container(
            color: BauColors.ink,
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: _Burn(
                      label: 'BURN RATE BERSIH / BLN',
                      amount: d.monthlyNetBurn,
                    ),
                  ),
                  Expanded(
                    child: _Burn(label: 'TARGET HARIAN', amount: d.dailyTarget),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Burn extends StatelessWidget {
  const _Burn({required this.label, required this.amount});

  final String label;
  final int amount;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(BauSpace.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: BauSpace.xs,
        children: [
          Text(
            label,
            style: BauText.labelSm.copyWith(color: BauColors.cadmium),
          ),
          RupiahText(
            amount,
            style: BauText.titleMd.copyWith(color: BauColors.onInk),
          ),
        ],
      ),
    );
  }
}

/// Banner kuning H-3 (HOME-020..022): langganan terdekat, `+k lainnya` bila lebih dari satu.
class _DueBanner extends StatelessWidget {
  const _DueBanner({required this.items});

  final List<Subscription> items;

  @override
  Widget build(BuildContext context) {
    final s = items.first;
    final d = parseApiDate(s.nextDueDate);
    final when = d == null ? '' : ' ${formatDayMonth(d)}';
    final from = s.paymentLabel == null ? '' : ' dari ${s.paymentLabel}';
    final verb = s.autoRenew ? 'Terpotong' : 'Jatuh tempo';
    final days = s.daysUntilDue <= 0
        ? 'HARI INI'
        : '${s.daysUntilDue} HARI LAGI';
    final more = items.length - 1;
    void open() => context.go('/radar');
    return Semantics(
      button: true,
      onTap: open,
      label:
          '${s.name}, $days. $verb$when$from, ${formatRupiah(s.amount)}'
          '${more > 0 ? ', dan $more lainnya' : ''}',
      child: ExcludeSemantics(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: open,
          child: Container(
            padding: const EdgeInsets.all(BauSpace.lg),
            decoration: BoxDecoration(
              color: BauColors.cadmium,
              border: Border.all(color: BauColors.ink, width: BauShape.border),
              boxShadow: BauShadow.lg,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: BauSpace.sm,
              children: [
                Row(
                  children: [
                    Container(
                      width: 16,
                      height: 16,
                      decoration: BoxDecoration(
                        color: BauColors.signalRed,
                        border: Border.all(
                          color: BauColors.ink,
                          width: BauShape.border,
                        ),
                      ),
                    ),
                    const SizedBox(width: BauSpace.sm),
                    const Expanded(
                      child: Text('H-3 RENEWAL RADAR', style: BauText.labelLg),
                    ),
                    BauBadge(days, tone: BauBadgeTone.red),
                  ],
                ),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  spacing: BauSpace.md,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: BauSpace.xs,
                        children: [
                          Text(
                            s.autoRenew
                                ? '${s.name} \u2014 Auto-Debit'.toUpperCase()
                                : s.name.toUpperCase(),
                            style: BauText.titleMd,
                          ),
                          Text(
                            '$verb$when$from \u2022 ${formatRupiah(s.amount)}',
                            style: BauText.bodySm,
                          ),
                          if (more > 0)
                            Text('+$more lainnya', style: BauText.labelSm),
                        ],
                      ),
                    ),
                    const BauIcon(BauIconKind.arrow),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({
    required this.title,
    required this.child,
    this.link,
    this.onLink,
  });

  final String title;
  final Widget child;
  final String? link;
  final VoidCallback? onLink;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Tinggi 48 = jarak atas 16 + teks + jarak bawah 12 pada mockup, sekaligus area sentuh tautan.
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: BauShape.minTouch),
          child: Row(
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(title, style: BauText.labelLg),
                ),
              ),
              if (link != null)
                Semantics(
                  link: true,
                  onTap: onLink,
                  child: ExcludeSemantics(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: onLink,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(
                          minHeight: BauShape.minTouch,
                          minWidth: BauShape.minTouch,
                        ),
                        child: Center(
                          widthFactor: 1,
                          child: DecoratedBox(
                            decoration: const BoxDecoration(
                              border: Border(
                                bottom: BorderSide(color: BauColors.cobalt),
                              ),
                            ),
                            child: Text(
                              link!,
                              style: BauText.labelSm.copyWith(
                                color: BauColors.cobalt,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        child,
      ],
    );
  }
}

class _GoalTile extends StatelessWidget {
  const _GoalTile({required this.goal});

  final Goal goal;

  @override
  Widget build(BuildContext context) {
    final g = goal;
    final accent = avatarAccent(g.accent);
    final (color, _) = accentColors(accent);
    final percent = g.percent.clamp(0, 100);
    void open() => context.push('/goals/${g.id}');
    return Semantics(
      button: true,
      onTap: open,
      label: '${g.name}, $percent persen, terkumpul ${g.saved} rupiah',
      child: ExcludeSemantics(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: open,
          child: Container(
            padding: const EdgeInsets.all(BauSpace.md),
            decoration: BoxDecoration(
              color: BauColors.card,
              border: Border.all(color: BauColors.ink, width: BauShape.border),
              boxShadow: BauShadow.md,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              spacing: BauSpace.md,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    AccentShape(
                      accent: accent,
                      shape: avatarShape(g.shape),
                      size: 20,
                    ),
                    BauBadge(
                      '$percent%',
                      tone: _accentTone(accent),
                      padding: const EdgeInsets.all(BauSpace.xs),
                    ),
                  ],
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: BauSpace.xs,
                  children: [
                    Text(g.name.toUpperCase(), style: BauText.titleMd),
                    RupiahText(
                      g.saved,
                      style: BauText.bodySm.copyWith(
                        color: BauColors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
                _TileBar(percent: percent, color: color),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

BauBadgeTone _accentTone(AvatarAccent a) => switch (a) {
  AvatarAccent.blue => BauBadgeTone.cobalt,
  AvatarAccent.red => BauBadgeTone.red,
  AvatarAccent.yellow => BauBadgeTone.yellow,
  AvatarAccent.black => BauBadgeTone.ink,
};

/// Bar progres tipis 12 px pada kartu target: isi penuh warna aksen dengan garis ink di ujungnya.
class _TileBar extends StatelessWidget {
  const _TileBar({required this.percent, required this.color});

  final int percent;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 12,
      alignment: Alignment.centerLeft,
      decoration: BoxDecoration(
        color: BauColors.paper,
        border: Border.all(color: BauColors.ink, width: BauShape.border),
      ),
      child: percent == 0
          ? null
          : FractionallySizedBox(
              widthFactor: percent / 100,
              heightFactor: 1,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: color,
                  border: percent == 100
                      ? null
                      : const Border(
                          right: BorderSide(
                            color: BauColors.ink,
                            width: BauShape.border,
                          ),
                        ),
                ),
              ),
            ),
    );
  }
}

class _VaultTile extends StatelessWidget {
  const _VaultTile({required this.vault});

  final VaultSummary vault;

  @override
  Widget build(BuildContext context) {
    final v = vault;
    final percent = v.percent.clamp(0, 100);
    final avatars = v.avatars.take(4).toList();
    final extra = v.memberCount - avatars.length;
    void open() => context.push('/co-save/${v.id}');
    return Semantics(
      button: true,
      onTap: open,
      label:
          '${v.name}, ${v.memberCount} anggota, $percent persen, '
          '${v.total} dari ${v.targetAmount} rupiah',
      child: ExcludeSemantics(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: open,
          child: Container(
            padding: const EdgeInsets.all(BauSpace.lg),
            decoration: BoxDecoration(
              color: BauColors.card,
              border: Border.all(color: BauColors.ink, width: BauShape.border),
              boxShadow: BauShadow.md,
            ),
            child: Row(
              spacing: BauSpace.md,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: BauSpace.xs,
                    children: [
                      Row(
                        spacing: BauSpace.sm,
                        children: [
                          BauBadge(
                            '${v.memberCount} ANGGOTA',
                            tone: BauBadgeTone.soft,
                            padding: const EdgeInsets.symmetric(
                              horizontal: BauSpace.xs,
                            ),
                          ),
                          Text(
                            '$percent%',
                            style: BauText.labelSm.copyWith(
                              color: BauColors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                      Text(v.name.toUpperCase(), style: BauText.titleMd),
                      Text(
                        '${formatRupiah(v.total)} / ${formatRupiah(v.targetAmount)}',
                        style: BauText.bodySm.copyWith(
                          color: BauColors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                // Klaster avatar bertumpuk seperti mockup (-space-x-2).
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final (i, a) in avatars.indexed)
                      Align(
                        widthFactor: i == avatars.length - 1 ? 1 : 0.75,
                        child: BauAvatar(
                          name: a.initial ?? '?',
                          accent: avatarAccent(a.accent ?? Accent.blue),
                          shape: avatarShape(a.shape ?? Shape.circle),
                          size: 32,
                        ),
                      ),
                    if (extra > 0) ...[
                      const SizedBox(width: BauSpace.xs),
                      Text('+$extra', style: BauText.labelSm),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Pintasan Family Plan (HOME-032) atau empty state dengan aksi pertama (HOME-033).
class _FamilyShortcut extends StatelessWidget {
  const _FamilyShortcut({required this.plans});

  final List<DashboardFamilyPlansItem> plans;

  @override
  Widget build(BuildContext context) {
    if (plans.isEmpty) {
      return EmptyState(
        title: 'Belum ada family plan',
        message:
            'Catat patungan langganan keluarga dan siapa yang sudah bayar.',
        actionLabel: 'Buat plan',
        onAction: () => context.push('/family-plan/new'),
      );
    }
    final summary = familySummary(plans);
    void open() => context.push('/family-plan');
    return Semantics(
      button: true,
      onTap: open,
      label: 'Family Plan. $summary',
      child: ExcludeSemantics(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: open,
          child: Container(
            padding: const EdgeInsets.all(BauSpace.md),
            decoration: BoxDecoration(
              color: BauColors.cobalt,
              border: Border.all(color: BauColors.ink, width: BauShape.border),
              boxShadow: BauShadow.md,
            ),
            child: Row(
              spacing: BauSpace.md,
              children: [
                const BauIcon(
                  BauIconKind.familyPlan,
                  color: BauColors.onCobalt,
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'FAMILY PLAN PATUNGAN',
                        style: BauText.titleMd.copyWith(
                          color: BauColors.onCobalt,
                        ),
                      ),
                      Text(
                        summary,
                        style: BauText.bodySm.copyWith(
                          color: BauColors.onCobalt,
                        ),
                      ),
                    ],
                  ),
                ),
                const BauIcon(
                  BauIconKind.chevron,
                  size: 20,
                  color: BauColors.onCobalt,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
