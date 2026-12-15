import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stashly/core/api_providers.dart';
import 'package:stashly/core/clock.dart';
import 'package:stashly/core/format/date.dart';
import 'package:stashly/core/failure.dart';
import 'package:stashly/features/radar/radar_providers.dart';
import 'package:stashly/features/radar/radar_screen.dart';
import 'package:stashly/ui/bau_badge.dart';
import 'package:stashly/ui/bau_avatar.dart';
import 'package:stashly/ui/tokens.dart';
import 'package:stashly/api/stashly_api.dart';

import '../support/app_harness.dart';
import '../support/fake_adapter.dart';
import '../support/fake_auth.dart';
import '../support/fixtures.dart';

Future<AppHarness> _open(
  WidgetTester tester,
  Future<SubscriptionList> Function() load,
) async {
  final app = await AppHarness.start(
    tester,
    FakeAuthRepository(initial: FakeAuthRepository.demo),
    overrides: [
      subscriptionsProvider.overrideWith((ref) => load()),
      nowProvider.overrideWithValue(DateTime(2026, 12, 13)),
    ],
  );
  app.router.go('/radar');
  await tester.pumpAndSettle();
  return app;
}

void main() {
  test('SUB-010 badge_text_and_tone_by_days_until_due', () {
    expect(radarBadge(0), ('HARI INI', BauBadgeTone.red));
    expect(radarBadge(1), ('H-1', BauBadgeTone.red));
    expect(radarBadge(3), ('H-3', BauBadgeTone.red));
    expect(radarBadge(4), ('H-4', BauBadgeTone.yellow));
    expect(radarBadge(7), ('H-7', BauBadgeTone.yellow));
    expect(radarBadge(8), ('H-8', BauBadgeTone.neutral));
    expect(radarBadge(-2), (
      'HARI INI',
      BauBadgeTone.red,
    ), reason: 'nilai <= 0 dari server tidak jadi H--2');
  });

  test('SUB-011 highlight_only_when_three_days_or_less', () {
    expect(isUrgent(0), isTrue);
    expect(isUrgent(3), isTrue);
    expect(isUrgent(4), isFalse);
  });

  test('SUB-012 subtitle_has_day_month_and_payment_label_when_present', () {
    Subscription s(String? label, String date) =>
        Subscription.fromJson(subJson(label: label, date: date));
    expect(
      subscriptionSubtitle(s('Gopay Auto', '2026-12-16')),
      '16 Des • Gopay Auto',
    );
    expect(subscriptionSubtitle(s(null, '2027-01-02')), '02 Jan');
    expect(subscriptionSubtitle(s('', '2027-01-02')), '02 Jan');
  });

  test('SUB-031 month_header_and_day_month_formats', () {
    expect(formatMonthYear(DateTime(2026, 12, 13)), 'DESEMBER 2026');
    expect(formatMonthYear(DateTime(2027, 1, 1)), 'JANUARI 2027');
    expect(formatDayMonth(DateTime(2026, 12, 16)), '16 Des');
    expect(formatDayMonth(DateTime(2027, 1, 2)), '02 Jan');
  });

  testWidgets(
    'SUB-031 header_shows_monthly_gross_active_count_and_month_for_reference_data',
    (tester) async {
      await _open(tester, () async => referenceSubscriptions());
      expect(find.text('RADAR LANGGANAN / BLN'), findsOneWidget);
      expect(find.text('Rp 340.900'), findsOneWidget);
      expect(find.text('4 AKTIF'), findsOneWidget);
      expect(find.text('DESEMBER 2026'), findsOneWidget);
    },
  );

  testWidgets(
    'SUB-010 SUB-012 rows_show_name_date_label_amount_and_countdown_in_api_order',
    (tester) async {
      await _open(tester, () async => referenceSubscriptions());
      for (final t in [
        'Spotify Family',
        '16 Des • Gopay Auto',
        'Rp 86.900',
        'H-3',
        'Netflix',
        '20 Des • BCA Debit',
        'Rp 186.000',
        'H-7',
        'Google One',
        '27 Des • OVO Auto',
        'Rp 43.000',
        'H-14',
        'iCloud+ 50GB',
        '02 Jan • Jago Card',
        'Rp 25.000',
        'H-20',
      ]) {
        expect(find.text(t), findsOneWidget, reason: t);
      }
      final ys = [
        'Spotify Family',
        'Netflix',
        'Google One',
        'iCloud+ 50GB',
      ].map((n) => tester.getTopLeft(find.text(n)).dy).toList();
      expect(
        ys,
        [...ys]..sort(),
        reason: 'urutan sama dengan API (next_due_date naik)',
      );
    },
  );

  testWidgets('SUB-011 only_urgent_rows_get_tertiary_container_background', (
    tester,
  ) async {
    await _open(tester, () async => referenceSubscriptions());
    Color? bgOf(String name) {
      final row = find.ancestor(
        of: find.text(name),
        matching: find.byType(Container),
      );
      for (final e in row.evaluate()) {
        final c = (e.widget as Container).color;
        if (c == BauColors.tertiaryContainer) return c;
      }
      return null;
    }

    expect(bgOf('Spotify Family'), BauColors.tertiaryContainer);
    expect(bgOf('Netflix'), isNull, reason: 'H-7 tidak disorot');
    expect(bgOf('Google One'), isNull);
  });

  testWidgets(
    'SUB-032 family_plan_shortcut_only_on_linked_rows_and_opens_family_plan',
    (tester) async {
      final app = await _open(tester, () async => referenceSubscriptions());
      expect(find.text('PATUNGAN 5/6'), findsOneWidget);
      expect(find.text('PATUNGAN 4/4'), findsOneWidget);
      await tester.tap(find.text('PATUNGAN 5/6'));
      await tester.pumpAndSettle();
      expect(app.location, '/family-plan');
      expect(find.text('FAMILY PLAN'), findsWidgets);
    },
  );

  testWidgets('SUB-032 header_button_opens_family_plan', (tester) async {
    final app = await _open(tester, () async => referenceSubscriptions());
    await tester.tap(find.text('FAMILY PLAN'));
    await tester.pumpAndSettle();
    expect(app.location, '/family-plan');
  });

  testWidgets('SUB-012 yearly_subscription_is_labelled_per_year', (
    tester,
  ) async {
    await _open(
      tester,
      () async => subList([
        subJson(
          name: 'Domain',
          amount: 120000,
          cycle: 'yearly',
          monthly: 10000,
          days: 30,
        ),
      ]),
    );
    expect(find.text('Rp 120.000'), findsOneWidget);
    expect(find.text('per tahun'), findsOneWidget);
    expect(
      find.text('Rp 10.000'),
      findsOneWidget,
      reason: 'header = monthly_gross (ekuivalen bulanan)',
    );
  });

  testWidgets('SUB-012 monthly_subscriptions_have_no_per_year_label', (
    tester,
  ) async {
    await _open(tester, () async => referenceSubscriptions());
    expect(find.text('per tahun'), findsNothing);
  });

  testWidgets('SUB-010 due_today_shows_HARI_INI', (tester) async {
    await _open(
      tester,
      () async => subList([subJson(name: 'Hari ini', days: 0)]),
    );
    expect(find.text('HARI INI'), findsOneWidget);
  });

  testWidgets('radar_empty_state_keeps_header_with_zero', (tester) async {
    await _open(tester, () async => subList([]));
    expect(find.text('BELUM ADA LANGGANAN'), findsOneWidget);
    expect(find.text('Rp 0'), findsOneWidget);
    expect(find.text('0 AKTIF'), findsOneWidget);
  });

  testWidgets('radar_error_shows_message_and_retry_reloads', (tester) async {
    var n = 0;
    await _open(tester, () async {
      n++;
      if (n == 1) throw const NetworkFailure();
      return referenceSubscriptions();
    });
    expect(find.textContaining('Tidak ada koneksi internet'), findsOneWidget);
    expect(find.text('Rp 340.900'), findsNothing);
    await tester.tap(find.text('COBA LAGI'));
    await tester.pumpAndSettle();
    expect(n, 2);
    expect(find.text('Rp 340.900'), findsOneWidget);
  });

  testWidgets('radar_loading_shows_skeletons_not_empty_state', (tester) async {
    final app = await AppHarness.start(
      tester,
      FakeAuthRepository(initial: FakeAuthRepository.demo),
      overrides: [
        subscriptionsProvider.overrideWith(
          (ref) => Future.delayed(
            const Duration(seconds: 5),
            referenceSubscriptions,
          ),
        ),
        nowProvider.overrideWithValue(DateTime(2026, 12, 13)),
      ],
    );
    app.router.go('/radar');
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.bySemanticsLabel('Memuat'), findsWidgets);
    expect(find.text('BELUM ADA LANGGANAN'), findsNothing);
    expect(find.text('AKTIF'), findsNothing);
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    expect(find.text('Rp 340.900'), findsOneWidget);
  });

  test('subscription_shape_follows_mockup', () {
    expect(subscriptionShape(Accent.red), AvatarShape.circle);
    expect(subscriptionShape(Accent.black), AvatarShape.circle);
    expect(subscriptionShape(Accent.blue), AvatarShape.square);
    expect(subscriptionShape(Accent.yellow), AvatarShape.square);
  });

  testWidgets('SUB-032 family_plan_link_stays_without_count_when_plans_fail', (
    tester,
  ) async {
    final fake = fakeApi([
      FakeAdapter.json(503, {'code': 'UNAVAILABLE', 'message': 'x'}),
    ]);
    final app = await AppHarness.start(
      tester,
      FakeAuthRepository(initial: FakeAuthRepository.demo),
      stubFamilySlots: false,
      overrides: [
        apiProvider.overrideWithValue(fake.api),
        subscriptionsProvider.overrideWith(
          (ref) async => referenceSubscriptions(),
        ),
        nowProvider.overrideWithValue(DateTime(2026, 12, 13)),
      ],
    );
    app.router.go('/radar');
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('PATUNGAN'), findsNWidgets(2));
  });

  testWidgets('SUB-031 header_text_is_readable_on_cobalt', (tester) async {
    await _open(tester, () async => referenceSubscriptions());
    for (final s in ['RADAR LANGGANAN / BLN', 'Semua auto-debit terpantau']) {
      expect(
        tester.widget<Text>(find.text(s)).style?.color,
        BauColors.onCobalt,
        reason: s,
      );
    }
  });
}
