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
import '../../ui/bau_dialog.dart';
import '../../ui/bau_toast.dart';
import '../../ui/bau_button.dart';
import '../../ui/empty_state.dart';
import '../../ui/ledger_row.dart';
import '../../ui/rupiah_text.dart';
import '../../ui/skeleton_block.dart';
import '../../ui/tokens.dart';
import '../../core/api_providers.dart';
import '../goals/goal_card.dart' show avatarAccent, avatarShape;
import 'vault_entry_sheet.dart';
import 'vault_menu_sheet.dart';
import 'vault_providers.dart';

/// Segmen bar bersama (VLT-022): satu per anggota berwarna aksennya, lebar sebanding `kontribusi / target`;
/// kontribusi mantan anggota/akun terhapus (`others_contribution`) abu-abu; sisa bar kosong.
/// Mengembalikan pasangan (warna, bobot). Kontribusi <= 0 dilewati; bobot sisa hanya bila total < target.
List<(Color, int)> contributionSegments(VaultDetail v) {
  final segs = <(Color, int)>[
    for (final m in v.members)
      if (m.contribution > 0)
        (accentColors(avatarAccent(m.accent)).$1, m.contribution),
    if (v.othersContribution > 0)
      (BauColors.outlineVariant, v.othersContribution),
  ];
  final sum = segs.fold<int>(0, (a, s) => a + s.$2);
  if (v.targetAmount > sum) segs.add((BauColors.card, v.targetAmount - sum));
  return segs;
}

String targetLine(VaultDetail v) {
  final d = parseApiDate(v.targetDate);
  return 'Target Kolektif: ${formatRupiah(v.targetAmount)}${d == null ? '' : ' \u2022 Berangkat ${formatDayMonth(d)}'}';
}

/// Isi detail brankas (L14): kartu progres, anggota, dan ledger transparan. Dipakai layar penuh
/// `/co-save/:vaultId` dan tab Co-Save saat hanya ada satu brankas.
class VaultDetailView extends ConsumerWidget {
  const VaultDetailView({super.key, required this.vaultId});

  final String vaultId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detail = ref.watch(vaultProvider(vaultId));
    return switch (detail) {
      AsyncData(:final value) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: BauSpace.lg,
        children: [
          if (value.archived)
            const BauBanner(
              'Brankas ini sudah diarsipkan.',
              tone: BauBannerTone.info,
            ),
          _ProgressCard(
            vault: value,
            actions: _Actions(vault: value),
          ),
          _Members(vault: value),
          _Ledger(vaultId: vaultId, archived: value.archived),
        ],
      ),
      AsyncError(:final error) when error is NotFoundFailure =>
        const EmptyState(
          title: 'Brankas tidak ditemukan',
          message: 'Brankas ini sudah tidak ada atau kamu bukan anggotanya.',
        ),
      AsyncError(:final error) => Column(
        spacing: BauSpace.md,
        children: [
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
            onPressed: () => ref.invalidate(vaultProvider(vaultId)),
          ),
        ],
      ),
      _ => const Column(
        spacing: BauSpace.md,
        children: [
          SkeletonBlock(height: 200),
          SkeletonBlock(height: 100),
          SkeletonBlock(height: 160),
        ],
      ),
    };
  }
}

class _ProgressCard extends StatelessWidget {
  const _ProgressCard({required this.vault, required this.actions});

  final VaultDetail vault;
  final Widget actions;

  @override
  Widget build(BuildContext context) {
    final p = vault.percent.clamp(0, 100);
    return Container(
      padding: const EdgeInsets.all(BauSpace.lg),
      decoration: BoxDecoration(
        color: BauColors.card,
        border: Border.all(color: BauColors.ink, width: BauShape.border),
        boxShadow: BauShadow.lg,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: BauSpace.md,
        children: [
          Row(
            children: [
              const BauBadge('TABUNGAN BARENG', tone: BauBadgeTone.yellow),
              const Spacer(),
              BauBadge('$p%', tone: BauBadgeTone.cobalt),
            ],
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                child: Text(
                  vault.name.toUpperCase(),
                  style: BauText.headlineLg,
                ),
              ),
              RupiahText(vault.total, style: BauText.displayLg),
              Text(
                targetLine(vault),
                style: BauText.bodySm.copyWith(
                  color: BauColors.onSurfaceVariant,
                ),
              ),
            ],
          ),
          _ContributionBar(vault: vault, percent: p),
          actions,
        ],
      ),
    );
  }
}

class _ContributionBar extends StatelessWidget {
  const _ContributionBar({required this.vault, required this.percent});

  final VaultDetail vault;
  final int percent;

  @override
  Widget build(BuildContext context) {
    final segs = contributionSegments(vault);
    return Semantics(
      container: true,
      label: 'Progres kolektif $percent persen',
      child: ExcludeSemantics(
        child: Container(
          height: 28,
          decoration: BoxDecoration(
            color: BauColors.card,
            border: Border.all(color: BauColors.ink, width: BauShape.border),
          ),
          child: Row(
            children: [
              for (var i = 0; i < segs.length; i++)
                Expanded(
                  flex: segs[i].$2,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: segs[i].$1,
                      border: i == segs.length - 1
                          ? null
                          : const Border(
                              right: BorderSide(
                                color: BauColors.ink,
                                width: BauShape.border,
                              ),
                            ),
                    ),
                    child: const SizedBox.expand(),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Members extends StatelessWidget {
  const _Members({required this.vault});

  final VaultDetail vault;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: BauSpace.md,
      children: [
        Semantics(
          header: true,
          child: Text('ANGGOTA (${vault.memberCount})', style: BauText.labelLg),
        ),
        LayoutBuilder(
          builder: (context, c) {
            const gap = BauSpace.sm;
            final w = (c.maxWidth - gap * 3) / 4;
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                for (final m in vault.members)
                  SizedBox(
                    width: w,
                    child: _MemberTile(member: m),
                  ),
              ],
            );
          },
        ),
        if (vault.othersContribution > 0)
          Text(
            'Mantan anggota dan akun terhapus: ${formatRupiah(vault.othersContribution)}',
            style: BauText.bodySm.copyWith(color: BauColors.onSurfaceVariant),
          ),
      ],
    );
  }
}

class _MemberTile extends StatelessWidget {
  const _MemberTile({required this.member});

  final VaultMember member;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      label:
          '${member.displayName}${member.role == VaultMemberRole.owner ? ', pemilik' : ''}, ${member.contribution} rupiah',
      child: ExcludeSemantics(
        child: Container(
          padding: const EdgeInsets.all(BauSpace.sm),
          decoration: BoxDecoration(
            color: BauColors.card,
            border: Border.all(color: BauColors.ink, width: BauShape.border),
          ),
          child: Column(
            spacing: BauSpace.xs,
            children: [
              BauAvatar(
                name: member.displayName,
                accent: avatarAccent(member.accent),
                shape: avatarShape(member.shape),
                size: 40,
              ),
              Text(
                member.displayName.toUpperCase(),
                style: BauText.labelSm,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              Text(
                formatCompactRupiah(member.contribution),
                style: BauText.bodySm.copyWith(
                  color: BauColors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Ledger extends ConsumerWidget {
  const _Ledger({required this.vaultId, required this.archived});

  final String vaultId;
  final bool archived;

  Future<void> _reverse(
    BuildContext context,
    WidgetRef ref,
    LedgerEntry e,
  ) async {
    final ok = await showBauDialog(
      context,
      title: 'Batalkan setoran?',
      message: 'Total dikoreksi. Catatan aslinya tetap ada di ledger dan ditandai DIBATALKAN.',
      confirmLabel: 'Batalkan',
      kind: BauDialogKind.destructive,
    );
    if (ok != true || !context.mounted) return;
    try {
      await ref
          .read(apiProvider)
          .vaults
          .reverseVaultEntry(vaultId: vaultId, entryId: e.id);
      ref.invalidate(vaultProvider(vaultId));
      ref.invalidate(vaultsProvider);
      ref.invalidate(vaultEntriesProvider(vaultId));
      if (context.mounted) showBauToast(context, 'Setoran dibatalkan.');
    } on Object catch (err) {
      final failure = ApiFailure.from(err);
      if (failure is ConflictFailure ||
          failure is NotFoundFailure ||
          failure is ForbiddenFailure) {
        ref.invalidate(vaultProvider(vaultId));
        ref.invalidate(vaultEntriesProvider(vaultId));
      }
      if (context.mounted) showBauToast(context, failure.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final entries = ref.watch(vaultEntriesProvider(vaultId));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: BauSpace.md,
      children: [
        Semantics(
          header: true,
          child: const Text(
            'CATATAN SETORAN TRANSPARAN',
            style: BauText.labelLg,
          ),
        ),
        ...switch (entries) {
          AsyncData(:final value) when value.items.isEmpty => [
            Text(
              'Belum ada setoran.',
              style: BauText.bodyMd.copyWith(color: BauColors.onSurfaceVariant),
            ),
          ],
          AsyncData(:final value) => [
            Container(
              decoration: BoxDecoration(
                color: BauColors.card,
                border: Border.all(
                  color: BauColors.ink,
                  width: BauShape.border,
                ),
                boxShadow: BauShadow.lg,
              ),
              child: Column(
                children: [
                  for (final e in value.items)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: BauSpace.md,
                      ),
                      child: LedgerRow(
                        key: ValueKey(e.id),
                        kind: switch (e.kind) {
                          LedgerEntryKind.deposit => LedgerKind.deposit,
                          LedgerEntryKind.withdrawal => LedgerKind.withdrawal,
                          LedgerEntryKind.reversal => LedgerKind.reversal,
                        },
                        amount: e.amount,
                        who: e.authorName ?? 'Anggota terhapus',
                        dateLabel: formatDateTime(e.occurredAt.toLocal()),
                        note: e.note,
                        reversed: e.reversed,
                        onReverse:
                            e.isMine &&
                                !e.reversed &&
                                e.kind == LedgerEntryKind.deposit &&
                                !archived
                            ? () => _reverse(context, ref, e)
                            : null,
                      ),
                    ),
                ],
              ),
            ),
            if (value.moreError != null)
              BauBanner(value.moreError!, tone: BauBannerTone.error),
            if (value.nextCursor != null)
              BauButton(
                label: 'Muat lagi',
                variant: BauButtonVariant.neutral,
                loading: value.loadingMore,
                onPressed: () =>
                    ref.read(vaultEntriesProvider(vaultId).notifier).loadMore(),
              ),
          ],
          AsyncError(:final error) => [
            BauBanner(
              error is ApiFailure
                  ? error.message
                  : 'Terjadi kesalahan. Coba lagi.',
              tone: BauBannerTone.error,
            ),
            BauButton(
              label: 'Coba lagi',
              variant: BauButtonVariant.neutral,
              onPressed: () => ref.invalidate(vaultEntriesProvider(vaultId)),
            ),
          ],
          _ => const [SkeletonBlock(height: 56), SkeletonBlock(height: 56)],
        },
        BauButton(
          label: 'Patungan',
          variant: BauButtonVariant.neutral,
          onPressed: () => context.push('/family-plan'),
        ),
      ],
    );
  }
}

/// Aksi brankas di kartu progres: `Setor ke Brankas` (disembunyikan bila diarsipkan, VLT-007) dan menu.
class _Actions extends StatelessWidget {
  const _Actions({required this.vault});

  final VaultDetail vault;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.only(top: BauSpace.md),
      decoration: const BoxDecoration(
        border: Border(
          top: BorderSide(color: BauColors.ink, width: BauShape.border),
        ),
      ),
      child: Row(
        spacing: BauSpace.sm,
        children: [
          if (!vault.archived)
            Expanded(
              child: BauButton(
                label: 'Setor ke Brankas',
                onPressed: () async {
                  final message = await showVaultEntrySheet(
                    context,
                    vault: vault,
                  );
                  if (message != null && context.mounted) {
                    showBauToast(context, message);
                  }
                },
              ),
            ),
          if (vault.archived)
            Expanded(child: _menu(context))
          else
            SizedBox(width: 110, child: _menu(context)),
        ],
      ),
    );
  }

  Widget _menu(BuildContext context) => BauButton(
    label: 'Menu',
    variant: BauButtonVariant.neutral,
    onPressed: () async {
      final r = await showVaultMenuSheet(context, vault: vault);
      if (r == null || !context.mounted) return;
      showBauToast(context, r.message);
      if (r.left) {
        context.go('/co-save');
      }
    },
  );
}
