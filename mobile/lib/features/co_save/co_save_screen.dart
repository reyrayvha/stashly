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
import '../../ui/empty_state.dart';
import '../../ui/rupiah_text.dart';
import '../../ui/skeleton_block.dart';
import '../../ui/tokens.dart';
import '../goals/goal_card.dart' show avatarAccent, avatarShape;
import 'vault_detail_view.dart';
import 'vault_providers.dart';

/// Tab Co-Save (L13): kosong (0 brankas), langsung detail (1), atau daftar (> 1).
class CoSaveScreen extends ConsumerWidget {
  const CoSaveScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final vaults = ref.watch(vaultsProvider);
    return ListView(
      padding: const EdgeInsets.all(BauSpace.pageMargin),
      children: switch (vaults) {
        AsyncData(:final value) when value.isEmpty => [
          EmptyState(
            title: 'Belum ada brankas bareng',
            message: 'Buat brankas dan undang teman, atau gabung dengan kode undangan.',
            actionLabel: 'Buat brankas',
            onAction: () => context.push('/co-save/new'),
          ),
          const SizedBox(height: BauSpace.md),
          const _JoinButton(),
        ],
        AsyncData(:final value) when value.length == 1 => [
          VaultDetailView(vaultId: value.single.id),
          const SizedBox(height: BauSpace.lg),
          const _NewAndJoin(),
        ],
        AsyncData(:final value) => [
          Row(
            children: [
              const Expanded(
                child: Text('BRANKAS BARENG', style: BauText.headlineLg),
              ),
              BauBadge('${value.length} BRANKAS', tone: BauBadgeTone.yellow),
            ],
          ),
          const SizedBox(height: BauSpace.lg),
          for (final v in value) ...[
            VaultCard(vault: v),
            const SizedBox(height: BauSpace.lg),
          ],
          const _NewAndJoin(),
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
            onPressed: () => ref.invalidate(vaultsProvider),
          ),
        ],
        _ => const [
          SkeletonBlock(height: 140),
          SizedBox(height: BauSpace.lg),
          SkeletonBlock(height: 140),
        ],
      },
    );
  }
}

/// Kartu ringkas brankas di daftar: nama, persen, total/target, dan avatar anggota.
class VaultCard extends StatelessWidget {
  const VaultCard({super.key, required this.vault});

  final VaultSummary vault;

  @override
  Widget build(BuildContext context) {
    final d = parseApiDate(vault.targetDate);
    void open() => context.push('/co-save/${vault.id}');
    return Semantics(
      button: true,
      onTap: open,
      label:
          '${vault.name}, ${vault.percent} persen, ${vault.memberCount} anggota, ${vault.total} dari ${vault.targetAmount} rupiah',
      child: ExcludeSemantics(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: open,
          child: Container(
            padding: const EdgeInsets.all(BauSpace.lg),
            decoration: BoxDecoration(
              color: BauColors.card,
              border: Border.all(color: BauColors.ink, width: BauShape.border),
              boxShadow: BauShadow.lg,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: BauSpace.sm,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        vault.name.toUpperCase(),
                        style: BauText.titleMd,
                      ),
                    ),
                    BauBadge(
                      '${vault.percent.clamp(0, 100)}%',
                      tone: BauBadgeTone.cobalt,
                    ),
                  ],
                ),
                RupiahText(vault.total, style: BauText.headlineMd),
                Text(
                  'Target ${formatRupiah(vault.targetAmount)}${d == null ? '' : ' \u2022 ${formatDayMonth(d)}'}',
                  style: BauText.bodySm.copyWith(
                    color: BauColors.onSurfaceVariant,
                  ),
                ),
                Row(
                  spacing: BauSpace.xs,
                  children: [
                    for (final a in vault.avatars)
                      BauAvatar(
                        name: a.initial ?? '?',
                        accent: avatarAccent(a.accent ?? Accent.blue),
                        shape: avatarShape(a.shape ?? Shape.circle),
                        size: 32,
                      ),
                    if (vault.memberCount > vault.avatars.length)
                      Text(
                        '+${vault.memberCount - vault.avatars.length}',
                        style: BauText.labelSm,
                      ),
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

/// Layar penuh detail brankas `/co-save/:vaultId` (dari daftar, push, atau app link).
class VaultDetailScreen extends StatelessWidget {
  const VaultDetailScreen({super.key, required this.vaultId});

  final String vaultId;

  @override
  Widget build(BuildContext context) {
    return BauFormShell(
      title: 'Co-Save',
      fallback: '/co-save',
      child: Padding(
        padding: const EdgeInsets.all(BauSpace.pageMargin),
        child: VaultDetailView(vaultId: vaultId),
      ),
    );
  }
}

class _JoinButton extends StatelessWidget {
  const _JoinButton();

  @override
  Widget build(BuildContext context) => BauButton(
    label: 'Gabung pakai kode',
    variant: BauButtonVariant.neutral,
    onPressed: () => context.push('/co-save/join'),
  );
}

/// Pintu masuk buat/gabung brankas saat sudah ada brankas (L13).
class _NewAndJoin extends StatelessWidget {
  const _NewAndJoin();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: BauSpace.sm,
      children: [
        BauButton(
          label: '+ Brankas baru',
          variant: BauButtonVariant.neutral,
          onPressed: () => context.push('/co-save/new'),
        ),
        const _JoinButton(),
      ],
    );
  }
}
