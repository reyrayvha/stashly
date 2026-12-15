import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/failure.dart';
import '../../ui/bau_badge.dart';
import '../../ui/bau_banner.dart';
import '../../ui/bau_button.dart';
import '../../ui/bau_toast.dart';
import '../../ui/empty_state.dart';
import '../../ui/skeleton_block.dart';
import '../../ui/tokens.dart';
import 'goal_card.dart';
import 'goal_entry_sheet.dart';
import 'goals_providers.dart';
import 'simulation_module.dart';

/// Tab Goals: judul + badge `N AKTIF` (GOAL-006) dan kartu target (GOAL-030/031).
/// Modul simulasi (T001-11), form (T001-12), dan setor/tarik (T001-13) menyusul.
class GoalsScreen extends ConsumerWidget {
  const GoalsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final goals = ref.watch(goalsProvider);
    final cadence = ref.watch(cadenceProvider);
    return ListView(
      padding: const EdgeInsets.all(BauSpace.pageMargin),
      children: [
        Container(
          padding: const EdgeInsets.only(bottom: BauSpace.md),
          decoration: const BoxDecoration(
            border: Border(
              bottom: BorderSide(color: BauColors.ink, width: BauShape.border),
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            spacing: BauSpace.md,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'TABUNGAN PRIBADI',
                      style: BauText.labelSm.copyWith(
                        color: BauColors.onSurfaceVariant,
                      ),
                    ),
                    Semantics(
                      header: true,
                      child: const Text(
                        'TARGET & SIMULASI',
                        style: BauText.headlineLg,
                      ),
                    ),
                  ],
                ),
              ),
              if (goals.hasValue)
                BauBadge(
                  '${goals.requireValue.length} AKTIF',
                  tone: BauBadgeTone.ink,
                ),
            ],
          ),
        ),
        const SizedBox(height: BauSpace.lg),
        ...switch (goals) {
          AsyncData(:final value) when value.isEmpty => [
            EmptyState(
              title: 'Belum ada target',
              message: 'Target tabungan yang kamu buat akan muncul di sini.',
              actionLabel: 'Buat target',
              onAction: () => context.push('/goals/new'),
            ),
          ],
          AsyncData(:final value) => [
            SimulationModule(goals: value),
            const SizedBox(height: BauSpace.lg),
            for (final g in value) ...[
              GoalCard(
                goal: g,
                cadence: cadence,
                onTap: () => context.push('/goals/${g.id}'),
                onDeposit: () async {
                  final message = await showGoalEntrySheet(context, goal: g);
                  if (message != null && context.mounted) {
                    showBauToast(context, message);
                  }
                },
              ),
              const SizedBox(height: BauSpace.lg),
            ],
            BauButton(
              label: '+ Target baru',
              variant: BauButtonVariant.neutral,
              onPressed: () => context.push('/goals/new'),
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
            const SizedBox(height: BauSpace.md),
            BauButton(
              label: 'Coba lagi',
              variant: BauButtonVariant.neutral,
              onPressed: () => ref.invalidate(goalsProvider),
            ),
          ],
          _ => [
            for (var i = 0; i < 2; i++) ...const [
              SkeletonBlock(height: 180),
              SizedBox(height: BauSpace.lg),
            ],
          ],
        },
      ],
    );
  }
}
