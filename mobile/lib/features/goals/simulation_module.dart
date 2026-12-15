import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../api/stashly_api.dart';
import '../../core/format/rupiah.dart';
import '../../ui/accent_shape.dart';
import '../../ui/bau_card.dart';
import '../../ui/bau_segmented.dart';
import '../../ui/bau_sheet.dart';
import '../../ui/icons/bau_icons.dart';
import '../../ui/tokens.dart';
import 'goal_card.dart';
import 'goals_providers.dart';

/// Kalimat hasil simulasi (GOAL-020..023): `Sisihkan Rp 25.000 / hari`, `Target tercapai!`, dst.
String simulationOutput(Goal g, Cadence cadence) {
  final sim = g.simulation;
  return switch (sim.state) {
    SimulationState.reached => 'Target tercapai!',
    SimulationState.overdue => 'Lewat target. Ubah tanggal?',
    SimulationState.onTrack =>
      cadence == Cadence.daily
          ? 'Sisihkan ${formatRupiah(sim.daily)} / hari'
          : 'Sisihkan ${formatRupiah(sim.weekly)} / minggu',
  };
}

/// Modul AUTO-SIMULASI di atas daftar target (mockup goals.html). Toggle HARIAN/MINGGUAN mengganti
/// modul dan semua pill kartu sekaligus (GOAL-024). Pemilih target hanya bila ada > 1 target (GOAL-025).
class SimulationModule extends ConsumerWidget {
  const SimulationModule({super.key, required this.goals});

  final List<Goal> goals;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cadence = ref.watch(cadenceProvider);
    final goal = ref.watch(simulationGoalProvider);
    if (goal == null) return const SizedBox.shrink();
    return BauCard(
      variant: BauCardVariant.elevated,
      color: BauColors.primaryContainer,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: BauSpace.md,
        children: [
          const Text('AUTO-SIMULASI TARGET', style: BauText.labelLg),
          BauSegmented<Cadence>(
            options: const {
              Cadence.daily: 'Harian',
              Cadence.weekly: 'Mingguan',
            },
            value: cadence,
            onChanged: ref.read(cadenceProvider.notifier).set,
          ),
          if (goals.length > 1)
            _GoalPicker(goals: goals, selected: goal)
          else
            Text(
              'Untuk capai ${goal.name} tepat waktu:',
              style: BauText.bodySm,
            ),
          Semantics(
            liveRegion: true,
            child: Text(
              simulationOutput(goal, cadence),
              style: BauText.headlineMd,
            ),
          ),
        ],
      ),
    );
  }
}

class _GoalPicker extends ConsumerWidget {
  const _GoalPicker({required this.goals, required this.selected});

  final List<Goal> goals;
  final Goal selected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Row(
      spacing: BauSpace.sm,
      children: [
        const Text('Untuk capai', style: BauText.bodySm),
        Flexible(
          child: Semantics(
            button: true,
            label: 'Pilih target: ${selected.name}',
            onTap: () => _open(context, ref),
            child: ExcludeSemantics(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => _open(context, ref),
                child: Container(
                  constraints: const BoxConstraints(
                    minHeight: BauShape.minTouch,
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: BauSpace.md),
                  alignment: Alignment.centerLeft,
                  decoration: BoxDecoration(
                    color: BauColors.card,
                    border: Border.all(
                      color: BauColors.ink,
                      width: BauShape.border,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: BauSpace.sm,
                    children: [
                      Flexible(
                        child: Text(
                          selected.name,
                          style: BauText.titleMd,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const _Caret(),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        const Text('tepat waktu:', style: BauText.bodySm),
      ],
    );
  }

  void _open(BuildContext context, WidgetRef ref) {
    showBauSheet<void>(
      context,
      title: 'Pilih target',
      builder: (sheetContext) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final g in goals)
            Semantics(
              button: true,
              selected: g.id == selected.id,
              label: g.name,
              onTap: () => _choose(sheetContext, ref, g),
              child: ExcludeSemantics(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _choose(sheetContext, ref, g),
                  child: Container(
                    constraints: const BoxConstraints(
                      minHeight: BauShape.minTouch,
                    ),
                    padding: const EdgeInsets.symmetric(vertical: BauSpace.sm),
                    decoration: const BoxDecoration(
                      border: Border(
                        bottom: BorderSide(color: BauColors.outlineVariant),
                      ),
                    ),
                    child: Row(
                      spacing: BauSpace.md,
                      children: [
                        AccentShape(
                          accent: avatarAccent(g.accent),
                          shape: avatarShape(g.shape),
                        ),
                        Expanded(child: Text(g.name, style: BauText.titleMd)),
                        if (g.id == selected.id)
                          const BauIcon(BauIconKind.check, size: 20),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  void _choose(BuildContext sheetContext, WidgetRef ref, Goal g) {
    ref.read(simulationGoalChoiceProvider.notifier).choose(g.id);
    Navigator.of(sheetContext).pop();
  }
}

/// Panah kecil penanda pemilih (digambar; glyph panah tidak ada di font bundel).
class _Caret extends StatelessWidget {
  const _Caret();

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: CustomPaint(size: const Size(12, 8), painter: _CaretPainter()),
    );
  }
}

class _CaretPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    canvas.drawPath(
      Path()
        ..moveTo(0, 0)
        ..lineTo(s.width, 0)
        ..lineTo(s.width / 2, s.height)
        ..close(),
      Paint()..color = BauColors.ink,
    );
  }

  @override
  bool shouldRepaint(_CaretPainter old) => false;
}
