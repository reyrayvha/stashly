import 'package:flutter/widgets.dart';

import 'bau_badge.dart';
import 'rupiah_text.dart';
import 'tokens.dart';

enum LedgerKind { deposit, withdrawal, reversal }

/// Baris riwayat setoran/penarikan/pembatalan (GOAL-013, VLT-012). Setoran append-only:
/// baris yang sudah dibatalkan tetap tampil, dicoret dan berlabel DIBATALKAN.
/// [amount] selalu positif; tanda ditentukan [kind] (setoran +, penarikan dan pembatalan -).
class LedgerRow extends StatelessWidget {
  const LedgerRow({
    super.key,
    required this.kind,
    required this.amount,
    required this.who,
    required this.dateLabel,
    this.reversed = false,
    this.onReverse,
  });

  final LedgerKind kind;
  final int amount;
  final String who;
  final String dateLabel;
  final bool reversed;

  /// Tombol batalkan (hanya untuk baris milik sendiri yang belum dibatalkan; VLT-010/011).
  final VoidCallback? onReverse;

  @override
  Widget build(BuildContext context) {
    final signed = kind == LedgerKind.deposit ? amount : -amount;
    final title = switch (kind) {
      LedgerKind.deposit => 'Setoran',
      LedgerKind.withdrawal => 'Penarikan',
      LedgerKind.reversal => 'Pembatalan',
    };
    final strike = reversed ? TextDecoration.lineThrough : null;
    return Semantics(
      container: true,
      label:
          '$title ${signed.abs()} rupiah, $who, $dateLabel${reversed ? ', dibatalkan' : ''}',
      child: ExcludeSemantics(
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: BauSpace.md),
          decoration: const BoxDecoration(
            border: Border(
              bottom: BorderSide(color: BauColors.outlineVariant, width: 1),
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      who,
                      style: BauText.titleMd.copyWith(decoration: strike),
                    ),
                    Text(
                      '$title  $dateLabel',
                      style: BauText.bodySm.copyWith(
                        color: BauColors.onSurfaceVariant,
                      ),
                    ),
                    if (reversed)
                      const Padding(
                        padding: EdgeInsets.only(top: BauSpace.xs),
                        child: BauBadge('DIBATALKAN', tone: BauBadgeTone.ink),
                      ),
                  ],
                ),
              ),
              RupiahText(
                signed,
                mode: RupiahStyle.signed,
                style: BauText.titleMd.copyWith(decoration: strike),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
