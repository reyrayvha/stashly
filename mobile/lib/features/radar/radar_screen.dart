import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../api/stashly_api.dart';
import '../../core/clock.dart';
import '../../core/failure.dart';
import '../../core/format/date.dart';
import '../../ui/accent_shape.dart';
import '../../ui/bau_avatar.dart';
import '../../ui/bau_badge.dart';
import '../../ui/bau_banner.dart';
import '../../ui/bau_button.dart';
import '../../ui/bau_card.dart';
import '../../ui/empty_state.dart';
import '../../ui/rupiah_text.dart';
import '../../ui/skeleton_block.dart';
import '../../ui/tokens.dart';
import '../../ui/icons/bau_icons.dart';
import '../family_plan/family_plan_providers.dart';
import '../goals/goal_card.dart' show avatarAccent;
import 'radar_providers.dart';

/// Badge hitung mundur (SUB-010): `H-3`, `HARI INI` bila 0 (juga bila server mengirim nilai <= 0).
/// Merah untuk 0-3, kuning untuk 4-7, netral untuk > 7. Selalu teks + warna.
(String, BauBadgeTone) radarBadge(int daysUntilDue) {
  if (daysUntilDue <= 0) return ('HARI INI', BauBadgeTone.red);
  final tone = daysUntilDue <= 3
      ? BauBadgeTone.red
      : (daysUntilDue <= 7 ? BauBadgeTone.yellow : BauBadgeTone.neutral);
  return ('H-$daysUntilDue', tone);
}

/// Baris dengan jatuh tempo <= 3 hari disorot (SUB-011).
bool isUrgent(int daysUntilDue) => daysUntilDue <= 3;

/// API langganan tidak membawa bentuk ikon; bentuk diturunkan dari aksen sesuai mockup radar.html
/// (merah dan hitam bulat, biru dan kuning persegi).
AvatarShape subscriptionShape(Accent a) => switch (a) {
  Accent.red || Accent.black => AvatarShape.circle,
  Accent.blue || Accent.yellow => AvatarShape.square,
};

String subscriptionSubtitle(Subscription s) {
  final due = parseApiDate(s.nextDueDate);
  final date = due == null ? s.nextDueDate : formatDayMonth(due);
  final label = s.paymentLabel;
  return label == null || label.isEmpty ? date : '$date • $label';
}

/// Tab Radar: header total bulanan (SUB-030, 031) dan tabel jadwal auto-debit (SUB-010..012, 032).
class RadarScreen extends ConsumerWidget {
  const RadarScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final subs = ref.watch(subscriptionsProvider);
    final now = ref.watch(nowProvider);
    return ListView(
      padding: const EdgeInsets.all(BauSpace.pageMargin),
      children: [
        _Header(list: subs.value),
        const SizedBox(height: BauSpace.lg),
        Row(
          children: [
            Expanded(
              child: Semantics(
                header: true,
                child: const Text('JADWAL AUTO-DEBIT', style: BauText.labelLg),
              ),
            ),
            Text(
              formatMonthYear(now),
              style: BauText.labelSm.copyWith(
                color: BauColors.onSurfaceVariant,
              ),
            ),
          ],
        ),
        const SizedBox(height: BauSpace.md),
        ...switch (subs) {
          AsyncData(:final value) when value.items.isEmpty => const [
            EmptyState(
              title: 'Belum ada langganan',
              message: 'Langganan yang kamu catat akan muncul di sini dengan hitung mundur tagihannya.',
            ),
          ],
          AsyncData(:final value) => [
            _Table(items: value.items),
            const SizedBox(height: BauSpace.lg),
            BauButton(
              label: '+ Langganan baru',
              variant: BauButtonVariant.neutral,
              onPressed: () => context.push('/radar/new'),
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
              onPressed: () => ref.invalidate(subscriptionsProvider),
            ),
          ],
          _ => const [
            SkeletonBlock(height: 72),
            SizedBox(height: BauSpace.sm),
            SkeletonBlock(height: 72),
            SizedBox(height: BauSpace.sm),
            SkeletonBlock(height: 72),
          ],
        },
      ],
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.list});

  final SubscriptionList? list;

  @override
  Widget build(BuildContext context) {
    final l = list;
    return BauCard(
      variant: BauCardVariant.elevated,
      color: BauColors.cobalt,
      // Baris tombol setinggi area sentuh 48; jarak bawah dikurangi supaya tampak 16.
      padding: const EdgeInsets.fromLTRB(
        BauSpace.lg,
        BauSpace.lg,
        BauSpace.lg,
        6,
      ),
      child: DefaultTextStyle.merge(
        style: const TextStyle(color: BauColors.onCobalt),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: BauSpace.sm,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'RADAR LANGGANAN / BLN',
                    style: BauText.labelLg.copyWith(color: BauColors.onCobalt),
                  ),
                ),
                if (l != null)
                  BauBadge('${l.activeCount} AKTIF', tone: BauBadgeTone.yellow),
              ],
            ),
            if (l == null)
              const SkeletonBlock(width: 180, height: 36)
            else
              RupiahText(
                l.monthlyGross,
                style: BauText.displayLg.copyWith(color: BauColors.onCobalt),
              ),
            Container(
              decoration: const BoxDecoration(
                border: Border(
                  top: BorderSide(
                    color: BauColors.onCobalt,
                    width: BauShape.border,
                  ),
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Semua auto-debit terpantau',
                      style: BauText.bodySm.copyWith(color: BauColors.onCobalt),
                    ),
                  ),
                  Semantics(
                    button: true,
                    label: 'Buka Family Plan',
                    onTap: () => context.push('/family-plan'),
                    child: ExcludeSemantics(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => context.push('/family-plan'),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(
                            minHeight: BauShape.minTouch,
                          ),
                          child: Align(
                            widthFactor: 1,
                            heightFactor: 1,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: BauSpace.sm,
                                vertical: BauSpace.xs,
                              ),
                              decoration: BoxDecoration(
                                color: BauColors.card,
                                border: Border.all(
                                  color: BauColors.ink,
                                  width: BauShape.border,
                                ),
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                spacing: BauSpace.xs,
                                children: [
                                  Text('FAMILY PLAN', style: BauText.labelSm),
                                  BauIcon(BauIconKind.arrow, size: 14),
                                ],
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
          ],
        ),
      ),
    );
  }
}

class _Table extends ConsumerWidget {
  const _Table({required this.items});

  final List<Subscription> items;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Jumlah slot hanya pelengkap: bila belum termuat atau gagal, tautan tetap tampil tanpa angka.
    final linked = items.any((s) => s.familyPlanId != null);
    final slots = linked
        ? ref.watch(familySlotsProvider).value ?? const <String, String>{}
        : const <String, String>{};
    return Container(
      decoration: BoxDecoration(
        color: BauColors.card,
        border: Border.all(color: BauColors.ink, width: BauShape.border),
        boxShadow: BauShadow.lg,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            color: BauColors.ink,
            padding: const EdgeInsets.all(BauSpace.md),
            child: const Row(
              children: [
                Expanded(flex: 6, child: _Th('LAYANAN')),
                Expanded(flex: 4, child: _Th('TAGIHAN')),
                SizedBox(width: 72, child: _Th('RADAR', right: true)),
              ],
            ),
          ),
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0)
              const SizedBox(
                height: BauShape.border,
                child: ColoredBox(color: BauColors.ink),
              ),
            _SubRow(sub: items[i], slots: slots[items[i].familyPlanId]),
          ],
        ],
      ),
    );
  }
}

class _Th extends StatelessWidget {
  const _Th(this.text, {this.right = false});

  final String text;
  final bool right;

  @override
  Widget build(BuildContext context) => Text(
    text,
    textAlign: right ? TextAlign.right : TextAlign.left,
    style: BauText.labelSm.copyWith(color: BauColors.onInk),
  );
}

class _SubRow extends StatelessWidget {
  const _SubRow({required this.sub, this.slots});

  final Subscription sub;

  /// `5/6` untuk langganan yang tertaut ke family plan.
  final String? slots;

  @override
  Widget build(BuildContext context) {
    final (badgeText, tone) = radarBadge(sub.daysUntilDue);
    final yearly = sub.cycle == SubscriptionInputCycle.yearly;
    return Semantics(
      container: true,
      button: true,
      onTap: () => context.push('/radar/${sub.id}/edit'),
      label:
          '${sub.name}, ${subscriptionSubtitle(sub)}, ${sub.amount} rupiah${yearly ? ' per tahun' : ''}, $badgeText',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => context.push('/radar/${sub.id}/edit'),
        child: Container(
          color: isUrgent(sub.daysUntilDue)
              ? BauColors.tertiaryContainer
              : null,
          padding: const EdgeInsets.all(BauSpace.md),
          child: Row(
            children: [
              Expanded(
                flex: 6,
                child: Row(
                  spacing: BauSpace.sm,
                  children: [
                    AccentShape(
                      accent: avatarAccent(sub.accent),
                      shape: subscriptionShape(sub.accent),
                      size: 12,
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(sub.name, style: BauText.titleMd),
                          Text(
                            subscriptionSubtitle(sub),
                            style: BauText.bodySm.copyWith(
                              color: BauColors.onSurfaceVariant,
                            ),
                          ),
                          if (sub.familyPlanId != null)
                            Semantics(
                              button: true,
                              label: 'Buka Family Plan ${sub.name}',
                              onTap: () => context.push('/family-plan'),
                              child: ExcludeSemantics(
                                child: GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onTap: () => context.push('/family-plan'),
                                  child: Container(
                                    constraints: const BoxConstraints(
                                      minHeight: BauShape.minTouch - 24,
                                    ),
                                    alignment: Alignment.centerLeft,
                                    child: DecoratedBox(
                                      decoration: const BoxDecoration(
                                        border: Border(
                                          bottom: BorderSide(
                                            color: BauColors.cobalt,
                                          ),
                                        ),
                                      ),
                                      child: Text(
                                        slots == null
                                            ? 'PATUNGAN'
                                            : 'PATUNGAN $slots',
                                        style: BauText.labelSm.copyWith(
                                          color: BauColors.cobalt,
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
                  ],
                ),
              ),
              Expanded(
                flex: 4,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    RupiahText(
                      sub.amount,
                      style: BauText.bodyMd.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (yearly)
                      Text(
                        'per tahun',
                        style: BauText.bodySm.copyWith(
                          color: BauColors.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
              SizedBox(
                width: 72,
                child: Align(
                  alignment: Alignment.centerRight,
                  child: BauBadge(badgeText, tone: tone),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
