import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart' show Scaffold;

import '../../api/stashly_api.dart';
import '../../core/api_providers.dart';
import '../../core/failure.dart';
import '../../core/format/date.dart';
import '../../ui/bau_app_bar.dart';
import '../../ui/bau_banner.dart';
import '../../ui/bau_button.dart';
import '../../ui/bau_dialog.dart';
import '../../ui/bau_toast.dart';
import '../../ui/empty_state.dart';
import '../../ui/ledger_row.dart';
import '../../ui/skeleton_block.dart';
import '../../ui/tokens.dart';
import 'goal_card.dart';
import 'goal_entry_sheet.dart';
import 'goals_providers.dart';

/// Detail target: ringkasan, Setor/Tarik, riwayat dengan batalkan (GOAL-012, 013), ubah, dan arsip (GOAL-005).
/// Data target diambil dari `goalsProvider`; target yang diarsipkan atau milik orang lain tidak ada di sana
/// sehingga tampil "tidak ditemukan" (AUTH-031).
class GoalDetailScreen extends ConsumerWidget {
  const GoalDetailScreen({super.key, required this.goalId});

  final String goalId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final goals = ref.watch(goalsProvider);
    final goal = goals.value?.where((g) => g.id == goalId).firstOrNull;
    return Scaffold(
      body: Column(
        children: [
          BauAppBar(
            title: goal?.name ?? 'Target',
            onBack: () => _back(context),
          ),
          Expanded(
            child: switch (goals) {
              _ when goal != null => _Body(goal: goal),
              AsyncError(:final error) => Padding(
                padding: const EdgeInsets.all(BauSpace.pageMargin),
                child: Column(
                  spacing: BauSpace.md,
                  children: [
                    BauBanner(
                      error is ApiFailure
                          ? error.message
                          : 'Terjadi kesalahan.',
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
              AsyncData() => EmptyState(
                title: 'Target tidak ditemukan',
                message: 'Target ini sudah tidak ada atau sudah diarsipkan.',
                actionLabel: 'Kembali',
                onAction: () => _back(context),
              ),
              _ => const Padding(
                padding: EdgeInsets.all(BauSpace.pageMargin),
                child: SkeletonBlock(height: 200),
              ),
            },
          ),
        ],
      ),
    );
  }
}

void _back(BuildContext context) {
  if (context.canPop()) {
    context.pop();
  } else {
    context.go('/goals');
  }
}

class _Body extends ConsumerWidget {
  const _Body({required this.goal});

  final Goal goal;

  Future<void> _entry(BuildContext context) async {
    final message = await showGoalEntrySheet(context, goal: goal);
    if (message != null && context.mounted) {
      showBauToast(context, message);
    }
  }

  Future<void> _archive(BuildContext context, WidgetRef ref) async {
    final ok = await showBauDialog(
      context,
      title: 'Arsipkan target?',
      message:
          '"${goal.name}" hilang dari daftar dan total Home. Riwayat setorannya tetap tersimpan.',
      confirmLabel: 'Arsipkan',
      kind: BauDialogKind.destructive,
    );
    if (ok != true || !context.mounted) return;
    try {
      await ref.read(apiProvider).goals.archiveGoal(goalId: goal.id);
    } on Object catch (e) {
      final failure = ApiFailure.from(e);
      if (failure is NotFoundFailure || failure is ConflictFailure) {
        ref.invalidate(goalsProvider);
      }
      if (context.mounted) {
        showBauToast(context, failure.message, error: true);
      }
      return;
    }
    ref.invalidate(goalsProvider);
    if (!context.mounted) return;
    showBauToast(context, 'Target diarsipkan.');
    context.go('/goals');
  }

  Future<void> _reverse(
    BuildContext context,
    WidgetRef ref,
    LedgerEntry e,
  ) async {
    final what = e.kind == LedgerEntryKind.deposit ? 'setoran' : 'penarikan';
    final ok = await showBauDialog(
      context,
      title: 'Batalkan $what?',
      message: 'Saldo dikoreksi. Catatan aslinya tetap ada di riwayat dan ditandai DIBATALKAN.',
      confirmLabel: 'Batalkan',
      kind: BauDialogKind.destructive,
    );
    if (ok != true || !context.mounted) return;
    try {
      await ref
          .read(apiProvider)
          .goals
          .reverseGoalEntry(goalId: goal.id, entryId: e.id);
      ref.invalidate(goalsProvider);
      ref.invalidate(goalEntriesProvider(goal.id));
      if (context.mounted) showBauToast(context, 'Dibatalkan.');
    } on Object catch (err) {
      final failure = ApiFailure.from(err);
      ref.invalidate(goalEntriesProvider(goal.id));
      ref.invalidate(goalsProvider);
      if (context.mounted) {
        showBauToast(context, failure.message, error: true);
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final entries = ref.watch(goalEntriesProvider(goal.id));
    return ListView(
      padding: const EdgeInsets.all(BauSpace.pageMargin),
      children: [
        GoalCard(goal: goal, cadence: ref.watch(cadenceProvider)),
        const SizedBox(height: BauSpace.lg),
        BauButton(label: '+ Setor / Tarik', onPressed: () => _entry(context)),
        const SizedBox(height: BauSpace.md),
        Row(
          spacing: BauSpace.md,
          children: [
            Expanded(
              child: BauButton(
                label: 'Ubah',
                variant: BauButtonVariant.neutral,
                onPressed: () => context.push('/goals/${goal.id}/edit'),
              ),
            ),
            Expanded(
              child: BauButton(
                label: 'Arsipkan',
                variant: BauButtonVariant.danger,
                onPressed: () => _archive(context, ref),
              ),
            ),
          ],
        ),
        const SizedBox(height: BauSpace.xl),
        Semantics(
          header: true,
          child: const Text('RIWAYAT', style: BauText.headlineMd),
        ),
        const SizedBox(height: BauSpace.sm),
        ...switch (entries) {
          AsyncData(:final value) when value.items.isEmpty => [
            const EmptyState(
              title: 'Belum ada setoran',
              message:
                  'Setoran dan penarikan target ini akan tercatat di sini.',
            ),
          ],
          AsyncData(:final value) => [
            for (final e in value.items)
              LedgerRow(
                key: ValueKey(e.id),
                kind: switch (e.kind) {
                  LedgerEntryKind.deposit => LedgerKind.deposit,
                  LedgerEntryKind.withdrawal => LedgerKind.withdrawal,
                  LedgerEntryKind.reversal => LedgerKind.reversal,
                },
                amount: e.amount,
                who: e.authorName ?? 'Kamu',
                dateLabel: formatDate(e.occurredAt.toLocal()),
                note: e.note,
                reversed: e.reversed,
                onReverse:
                    e.isMine &&
                        !e.reversed &&
                        e.kind != LedgerEntryKind.reversal
                    ? () => _reverse(context, ref, e)
                    : null,
              ),
            if (value.moreError != null) ...[
              const SizedBox(height: BauSpace.md),
              BauBanner(value.moreError!, tone: BauBannerTone.error),
            ],
            if (value.nextCursor != null) ...[
              const SizedBox(height: BauSpace.md),
              BauButton(
                label: 'Muat lagi',
                variant: BauButtonVariant.neutral,
                loading: value.loadingMore,
                onPressed: () =>
                    ref.read(goalEntriesProvider(goal.id).notifier).loadMore(),
              ),
            ],
          ],
          AsyncError(:final error) => [
            BauBanner(
              error is ApiFailure ? error.message : 'Terjadi kesalahan.',
              tone: BauBannerTone.error,
            ),
            const SizedBox(height: BauSpace.md),
            BauButton(
              label: 'Coba lagi',
              variant: BauButtonVariant.neutral,
              onPressed: () => ref.invalidate(goalEntriesProvider(goal.id)),
            ),
          ],
          _ => [
            const SkeletonBlock(height: 64),
            const SizedBox(height: BauSpace.sm),
            const SkeletonBlock(height: 64),
          ],
        },
      ],
    );
  }
}
