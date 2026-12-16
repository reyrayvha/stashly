import 'dart:math' as math;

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
      color: BauColors.cadmium,
      padding: const EdgeInsets.fromLTRB(
        BauSpace.lg,
        6,
        BauSpace.lg,
        BauSpace.lg,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 2,
        children: [
          Row(
            spacing: BauSpace.sm,
            children: [
              const Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text('AUTO-SIMULASI TARGET', style: BauText.labelLg),
                ),
              ),
              BauSegmented<Cadence>(
                compact: true,
                options: const {
                  Cadence.daily: 'Harian',
                  Cadence.weekly: 'Mingguan',
                },
                value: cadence,
                onChanged: ref.read(cadenceProvider.notifier).set,
              ),
            ],
          ),
          Container(
            padding: goals.length > 1
                ? const EdgeInsets.fromLTRB(
                    BauSpace.md,
                    0,
                    BauSpace.md,
                    BauSpace.md,
                  )
                : const EdgeInsets.all(BauSpace.md),
            decoration: BoxDecoration(
              color: BauColors.card,
              border: Border.all(color: BauColors.ink, width: BauShape.border),
            ),
            child: Row(
              spacing: BauSpace.md,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (goals.length > 1)
                        _GoalPicker(goals: goals, selected: goal)
                      else ...[
                        Text(
                          'Untuk capai ${goal.name} tepat waktu:',
                          style: _hint,
                        ),
                        const SizedBox(height: BauSpace.xs),
                      ],
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          simulationOutput(goal, cadence),
                          style: BauText.headlineMd.copyWith(
                            color: BauColors.cobalt,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                ExcludeSemantics(
                  child: CustomPaint(
                    size: const Size.square(40),
                    painter: _PiePainter(),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

final _hint = BauText.bodySm.copyWith(color: BauColors.onSurfaceVariant);

/// Hiasan lingkaran dengan juring kobalt (mockup goals.html).
class _PiePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    final u = s.width / 40;
    final line = Paint()
      ..color = BauColors.ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2 * u;
    final center = Offset(20 * u, 20 * u);
    canvas.drawCircle(center, 18 * u, Paint()..color = BauColors.paper);
    canvas.drawCircle(center, 18 * u, line);
    // Dari pukul 12 searah jarum jam ke titik (5.5, 30.5) pada viewBox 40.
    final end = math.atan2(10.5, -14.5);
    final wedge = Path()
      ..moveTo(center.dx, center.dy)
      ..arcTo(
        Rect.fromCircle(center: center, radius: 18 * u),
        -math.pi / 2,
        end + math.pi / 2,
        false,
      )
      ..close();
    canvas.drawPath(wedge, Paint()..color = BauColors.cobalt);
    canvas.drawPath(wedge, line);
  }

  @override
  bool shouldRepaint(_PiePainter old) => false;
}

class _GoalPicker extends ConsumerWidget {
  const _GoalPicker({required this.goals, required this.selected});

  final List<Goal> goals;
  final Goal selected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Wrap(
      spacing: BauSpace.xs,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text('Untuk capai', style: _hint),
        Semantics(
          button: true,
          label: 'Pilih target: ${selected.name}',
          onTap: () => _open(context, ref),
          child: ExcludeSemantics(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _open(context, ref),
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  minHeight: BauShape.minTouch,
                  minWidth: BauShape.minTouch,
                ),
                child: Align(
                  widthFactor: 1,
                  heightFactor: 1,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: BauSpace.xs,
                    ),
                    decoration: BoxDecoration(
                      color: BauColors.paper,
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
                            style: BauText.titleMd.copyWith(
                              fontSize: 12,
                              height: 16 / 12,
                            ),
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
        ),
        Text('tepat waktu:', style: _hint),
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
      child: CustomPaint(size: const Size(8, 6), painter: _CaretPainter()),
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
