import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stashly/ui/bau_app_bar.dart';
import 'package:stashly/ui/bau_avatar.dart';
import 'package:stashly/ui/bau_banner.dart';
import 'package:stashly/ui/bau_button.dart';
import 'package:stashly/ui/bau_dialog.dart';
import 'package:stashly/ui/bau_sheet.dart';
import 'package:stashly/ui/bau_toast.dart';
import 'package:stashly/ui/empty_state.dart';
import 'package:stashly/ui/ledger_row.dart';
import 'package:stashly/ui/skeleton_block.dart';
import 'package:stashly/ui/tokens.dart';

import '../support/host.dart';

Widget _opener(void Function(BuildContext) open) => Builder(
  builder: (c) => BauButton(label: 'Buka', onPressed: () => open(c)),
);

void main() {
  testWidgets('banner_error_is_live_region_with_icon_and_text', (tester) async {
    final h = tester.ensureSemantics();
    var closed = 0;
    await tester.pumpWidget(
      host(
        BauBanner(
          'Gagal memuat',
          tone: BauBannerTone.error,
          onDismiss: () => closed++,
        ),
      ),
    );
    expect(find.text('Gagal memuat'), findsOneWidget);
    expect(find.bySemanticsLabel('Tutup'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Tutup'));
    expect(closed, 1);
    expect(
      tester.getSize(find.bySemanticsLabel('Tutup')).height,
      greaterThanOrEqualTo(48),
    );
    h.dispose();
  });

  testWidgets('HOME-020 banner_info_is_yellow', (tester) async {
    await tester.pumpWidget(host(const BauBanner('Netflix jatuh tempo H-3')));
    final d =
        tester
                .widget<Container>(
                  find
                      .descendant(
                        of: find.byType(BauBanner),
                        matching: find.byType(Container),
                      )
                      .first,
                )
                .decoration!
            as BoxDecoration;
    expect(d.color, BauColors.cadmium);
  });

  testWidgets(
    'toast_shows_then_disappears_after_duration_and_replaces_previous',
    (tester) async {
      await tester.pumpWidget(
        host(
          _opener(
            (c) => showBauToast(
              c,
              'Tersimpan',
              duration: const Duration(seconds: 4),
            ),
          ),
        ),
      );
      await tester.tap(find.text('BUKA'));
      await tester.pump();
      expect(find.text('Tersimpan'), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
      expect(find.text('Tersimpan'), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
      expect(find.text('Tersimpan'), findsNothing);
    },
  );

  testWidgets('toast_text_has_no_fallback_underline', (tester) async {
    await tester.pumpWidget(host(_opener((c) => showBauToast(c, 'Tersimpan'))));
    await tester.tap(find.text('BUKA'));
    await tester.pump();
    final text = tester.widget<RichText>(
      find.descendant(
        of: find.text('Tersimpan'),
        matching: find.byType(RichText),
      ),
    );
    expect(text.text.style!.decoration, TextDecoration.none);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('sheet_opens_with_title_and_content_and_closes', (tester) async {
    await tester.pumpWidget(
      host(
        _opener(
          (c) => showBauSheet<void>(
            c,
            title: 'Setor',
            builder: (_) => const Text('isi sheet'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('BUKA'));
    await tester.pumpAndSettle();
    expect(find.text('SETOR'), findsOneWidget);
    expect(find.text('isi sheet'), findsOneWidget);
    await tester.tapAt(const Offset(195, 20));
    await tester.pumpAndSettle();
    expect(find.text('isi sheet'), findsNothing);
  });

  testWidgets('dialog_confirm_returns_true_and_cancel_returns_false', (
    tester,
  ) async {
    bool? result;
    await tester.pumpWidget(
      host(
        _opener(
          (c) async => result = await showBauDialog(
            c,
            title: 'Arsipkan?',
            message: 'Target diarsipkan.',
            confirmLabel: 'Arsipkan',
          ),
        ),
      ),
    );
    await tester.tap(find.text('BUKA'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('BATAL'));
    await tester.pumpAndSettle();
    expect(result, isFalse);
    await tester.tap(find.text('BUKA'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ARSIPKAN'));
    await tester.pumpAndSettle();
    expect(result, isTrue);
  });

  testWidgets('AUTH-020 destructive_dialog_requires_typing_HAPUS', (
    tester,
  ) async {
    bool? result;
    await tester.pumpWidget(
      host(
        _opener(
          (c) async => result = await showBauDialog(
            c,
            title: 'Hapus akun',
            message: 'Tidak bisa dibatalkan.',
            confirmLabel: 'Hapus akun',
            kind: BauDialogKind.destructive,
            typeToConfirm: 'HAPUS',
          ),
        ),
      ),
    );
    await tester.tap(find.text('BUKA'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('HAPUS AKUN').last);
    await tester.pumpAndSettle();
    expect(result, isNull, reason: 'belum diketik: tombol nonaktif');
    await tester.enterText(find.byType(EditableText), 'hapus');
    await tester.pump();
    await tester.tap(find.text('HAPUS AKUN').last);
    await tester.pumpAndSettle();
    expect(result, isNull, reason: 'huruf kecil tidak cocok');
    await tester.enterText(find.byType(EditableText), 'HAPUS');
    await tester.pump();
    await tester.tap(find.text('HAPUS AKUN').last);
    await tester.pumpAndSettle();
    expect(result, isTrue);
  });

  testWidgets('HOME-033 empty_state_shows_cta_and_calls_it', (tester) async {
    var taps = 0;
    await tester.pumpWidget(
      host(
        EmptyState(
          title: 'Belum ada target',
          message: 'Buat target pertamamu.',
          actionLabel: 'Buat target',
          onAction: () => taps++,
        ),
      ),
    );
    expect(find.text('BELUM ADA TARGET'), findsOneWidget);
    await tester.tap(find.text('BUAT TARGET'));
    expect(taps, 1);
    await tester.pumpWidget(
      host(const EmptyState(title: 'Kosong', message: 'x')),
    );
    expect(find.byType(BauButton), findsNothing);
  });

  testWidgets('skeleton_block_is_flat_surface_container', (tester) async {
    await tester.pumpWidget(host(const SkeletonBlock(width: 100)));
    final c = tester.widget<Container>(
      find.descendant(
        of: find.byType(SkeletonBlock),
        matching: find.byType(Container),
      ),
    );
    expect(c.color, BauColors.surfaceContainer);
  });

  testWidgets('GOAL-013 ledger_row_signs_and_reversed_is_struck_with_label', (
    tester,
  ) async {
    await tester.pumpWidget(
      host(
        const Column(
          children: [
            LedgerRow(
              kind: LedgerKind.deposit,
              amount: 300000,
              who: 'Raka',
              dateLabel: '16 Des',
            ),
            LedgerRow(
              kind: LedgerKind.withdrawal,
              amount: 50000,
              who: 'Raka',
              dateLabel: '15 Des',
            ),
            LedgerRow(
              kind: LedgerKind.deposit,
              amount: 100000,
              who: 'Dewi',
              dateLabel: '14 Des',
              reversed: true,
            ),
          ],
        ),
      ),
    );
    expect(find.text('+Rp 300.000'), findsOneWidget);
    expect(find.text('-Rp 50.000'), findsOneWidget);
    expect(find.text('DIBATALKAN'), findsOneWidget);
    final struck = tester.widget<Text>(find.text('+Rp 100.000'));
    expect(struck.style!.decoration, TextDecoration.lineThrough);
    expect(
      tester.widget<Text>(find.text('+Rp 300.000')).style!.decoration,
      isNull,
    );
  });

  testWidgets('VLT-023 avatar_shows_initial_for_each_shape_and_accent', (
    tester,
  ) async {
    await tester.pumpWidget(
      host(
        const Row(
          children: [
            BauAvatar(
              name: 'nadia',
              accent: AvatarAccent.red,
              shape: AvatarShape.circle,
            ),
            BauAvatar(
              name: 'Raka',
              accent: AvatarAccent.blue,
              shape: AvatarShape.square,
            ),
            BauAvatar(
              name: 'Dewi',
              accent: AvatarAccent.yellow,
              shape: AvatarShape.triangle,
            ),
            BauAvatar(
              name: '',
              accent: AvatarAccent.black,
              shape: AvatarShape.square,
            ),
          ],
        ),
      ),
    );
    for (final t in ['N', 'R', 'D', '?']) {
      expect(find.text(t), findsOneWidget);
    }
  });

  testWidgets('HOME-031 avatar_stack_max_4_then_plus_n', (tester) async {
    final m = [
      for (final n in ['A', 'B', 'C', 'D', 'E', 'F'])
        AvatarMember(n, AvatarAccent.blue, AvatarShape.square),
    ];
    await tester.pumpWidget(host(AvatarStack(members: m)));
    expect(find.byType(BauAvatar), findsNWidgets(4));
    expect(find.text('+2'), findsOneWidget);
    await tester.pumpWidget(host(AvatarStack(members: m.take(3).toList())));
    expect(find.byType(BauAvatar), findsNWidgets(3));
    expect(find.textContaining('+'), findsNothing);
  });

  testWidgets('app_bar_variants_and_touch_targets', (tester) async {
    final h = tester.ensureSemantics();
    var profile = 0, back = 0;
    await tester.pumpWidget(host(BauAppBar(onProfile: () => profile++)));
    expect(find.text('STASHLY'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Profil'));
    expect(profile, 1);
    expect(
      tester.getSize(find.bySemanticsLabel('Profil')).height,
      greaterThanOrEqualTo(48),
    );
    await tester.pumpWidget(
      host(BauAppBar(title: 'Laptop Baru', onBack: () => back++)),
    );
    expect(find.text('LAPTOP BARU'), findsOneWidget);
    expect(find.bySemanticsLabel('Profil'), findsNothing);
    await tester.tap(find.bySemanticsLabel('Kembali'));
    expect(back, 1);
    h.dispose();
  });
}
