import 'package:flutter/widgets.dart';

import '../../api/stashly_api.dart';
import '../../core/format/rupiah.dart';
import '../../ui/accent_shape.dart';
import '../../ui/bau_avatar.dart';
import '../../ui/bau_badge.dart';
import '../../ui/bau_button.dart';
import '../../ui/bau_card.dart';
import '../../ui/rupiah_text.dart';
import '../../ui/segment_bar.dart';
import '../../ui/tokens.dart';
import 'goals_providers.dart';

AvatarAccent avatarAccent(Accent a) => switch (a) {
  Accent.blue => AvatarAccent.blue,
  Accent.red => AvatarAccent.red,
  Accent.yellow => AvatarAccent.yellow,
  Accent.black => AvatarAccent.black,
};

AvatarShape avatarShape(Shape s) => switch (s) {
  Shape.square => AvatarShape.square,
  Shape.circle => AvatarShape.circle,
  Shape.triangle => AvatarShape.triangle,
};

/// Teks di bawah nama target: `Target: Rp 12.000.000 · 170 hari lagi` (GOAL-031).
String goalSubtitle(Goal g) {
  final target = 'Target: ${formatRupiah(g.targetAmount)}';
  return switch (g.simulation.state) {
    SimulationState.reached => '$target · tercapai',
    SimulationState.overdue => '$target · lewat tanggal',
    SimulationState.onTrack => '$target · ${g.daysLeft} hari lagi',
  };
}

/// Pill simulasi di kaki kartu (GOAL-022, GOAL-023, GOAL-024).
({String text, BauBadgeTone tone}) simulationPill(Goal g, Cadence cadence) {
  final sim = g.simulation;
  return switch (sim.state) {
    SimulationState.reached => (
      text: 'TARGET TERCAPAI!',
      tone: BauBadgeTone.cobalt,
    ),
    SimulationState.overdue => (
      text: 'LEWAT TARGET. UBAH TANGGAL?',
      tone: BauBadgeTone.red,
    ),
    SimulationState.onTrack => (
      text: cadence == Cadence.daily
          ? '${formatRupiah(sim.daily)} / HARI'
          : '${formatRupiah(sim.weekly)} / MINGGU',
      tone: BauBadgeTone.neutral,
    ),
  };
}

/// Kartu target di layar Goals (mockup goals.html): nama, persen, terkumpul, kurang, bar 10 segmen, pill.
class GoalCard extends StatelessWidget {
  const GoalCard({
    super.key,
    required this.goal,
    required this.cadence,
    this.onTap,
    this.onDeposit,
  });

  final Goal goal;
  final Cadence cadence;

  /// Ketuk kartu (sementara membuka form ubah; detail target menyusul di T001-13).
  final VoidCallback? onTap;

  /// Tombol + Setor di kartu (GOAL-010). Tanpa tombol bila null (mis. di layar detail).
  final VoidCallback? onDeposit;

  @override
  Widget build(BuildContext context) {
    final g = goal;
    final accent = avatarAccent(g.accent);
    final (accentColor, _) = accentColors(accent);
    final pill = simulationPill(g, cadence);
    final percent = g.percent.clamp(0, 100);
    return Semantics(
      container: true,
      button: onTap != null,
      onTap: onTap,
      label:
          '${g.name}, $percent persen, terkumpul ${g.saved} rupiah, kurang ${g.remaining} rupiah',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: BauCard(
          variant: BauCardVariant.elevated,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: BauSpace.md,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: BauSpace.md,
                children: [
                  AccentShape(
                    accent: accent,
                    shape: avatarShape(g.shape),
                    size: 24,
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(g.name, style: BauText.titleMd),
                        Text(
                          goalSubtitle(g),
                          style: BauText.bodySm.copyWith(
                            color: BauColors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  BauBadge('$percent%'),
                ],
              ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  RupiahText(g.saved, style: BauText.headlineMd),
                  if (g.remaining > 0)
                    Text(
                      'Kurang ${formatRupiah(g.remaining)}',
                      style: BauText.bodySm,
                    ),
                ],
              ),
              SegmentBar(percent: percent, accent: accentColor),
              Row(
                spacing: BauSpace.md,
                children: [
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: BauBadge(pill.text, tone: pill.tone),
                    ),
                  ),
                  if (onDeposit != null)
                    SizedBox(
                      width: 112,
                      child: BauButton(label: '+ Setor', onPressed: onDeposit),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
