import 'package:dio/dio.dart';

import 'dart:convert';
import 'dart:io';

import 'package:stashly/api/stashly_api.dart';
import 'package:stashly/core/http.dart';

import 'fake_adapter.dart';

/// Data acuan dari backend/tests/fixtures/reference.sql (angka uang sama; tanggal tetap supaya deterministik).
List<Goal> referenceGoals() => [
  for (final j in jsonDecode(
    File('test/fixtures/reference/goals.json').readAsStringSync(),
  ) as List<dynamic>)
    Goal.fromJson(j as Map<String, Object?>),
];

Goal goalWith({
  String name = 'Mobil',
  int target = 1000000,
  int saved = 0,
  int percent = 0,
  int daysLeft = 30,
  String state = 'on_track',
  int daily = 0,
  int weekly = 0,
  String accent = 'yellow',
  String shape = 'triangle',
  String date = '2027-01-01',
}) => Goal.fromJson({
  'id': 'g-$name',
  'name': name,
  'target_amount': target,
  'target_date': date,
  'accent': accent,
  'shape': shape,
  'saved': saved,
  'remaining': target - saved > 0 ? target - saved : 0,
  'percent': percent,
  'days_left': daysLeft,
  'simulation': {'state': state, 'daily': daily, 'weekly': weekly},
});

/// API palsu: klien generate di atas [FakeAdapter] (urutan respons = urutan request).
({StashlyApi api, FakeAdapter adapter, Dio dio}) fakeApi(
  List<Object> responses,
) {
  final adapter = FakeAdapter(responses);
  final dio = buildDio(
    baseUrl: 'http://x/v1',
    tokens: _Tokens(),
    onSessionExpired: () {},
    adapter: adapter,
  );
  return (api: StashlyApi(dio), adapter: adapter, dio: dio);
}

class _Tokens implements TokenSource {
  @override
  Future<String?> idToken({bool forceRefresh = false}) async => 't';
}

/// JSON mentah target acuan ke-[i] (untuk respons API palsu).
Map<String, Object?> referenceGoalJson(int i) =>
    (jsonDecode(File('test/fixtures/reference/goals.json').readAsStringSync())
            as List<dynamic>)[i]
        as Map<String, Object?>;

/// Data acuan Radar (mockup radar.html; hari ini 13 Des 2026): 4 langganan, Rp 340.900/bln.
SubscriptionList referenceSubscriptions() => SubscriptionList.fromJson(
  jsonDecode(
    File('test/fixtures/reference/subscriptions.json').readAsStringSync(),
  ) as Map<String, Object?>,
);

Map<String, Object?> subJson({
  String name = 'Langganan',
  int amount = 50000,
  String cycle = 'monthly',
  String date = '2026-12-20',
  String? label,
  String accent = 'blue',
  int days = 10,
  String? plan,
  int? monthly,
}) => {
  'id': 's-$name',
  'name': name,
  'amount': amount,
  'cycle': cycle,
  'next_due_date': date,
  'payment_label': label,
  'accent': accent,
  'auto_renew': true,
  'days_until_due': days,
  'monthly_equivalent': monthly ?? amount,
  'family_plan_id': plan,
};

SubscriptionList subList(List<Map<String, Object?>> items, {int? gross}) =>
    SubscriptionList.fromJson({
      'items': items,
      'monthly_gross':
          gross ??
          items.fold<int>(0, (a, e) => a + (e['monthly_equivalent']! as int)),
      'active_count': items.length,
    });

/// Jumlah slot per plan pada data acuan, untuk tautan PATUNGAN di Radar.
Map<String, String> get referenceFamilySlots => {
  for (final p in referenceFamilyPlans())
    p.id: '${p.filledSlots}/${p.totalSlots}',
};

/// Data acuan Family Plan (mockup family-plan.html): Netflix 4/4 dengan 1 BELUM, Spotify 5/6 dengan 2 BELUM.
List<FamilyPlan> referenceFamilyPlans() => [
  for (final e in jsonDecode(
    File('test/fixtures/reference/family_plans.json').readAsStringSync(),
  ) as List<Object?>)
    FamilyPlan.fromJson(e! as Map<String, Object?>),
];

Map<String, Object?> referencePlanJson(int i) =>
    (jsonDecode(
          File('test/fixtures/reference/family_plans.json').readAsStringSync(),
        ) as List<Object?>)[i]!
        as Map<String, Object?>;

/// Brankas acuan (mockup co-save.html): Liburan Bareng Bali, 4 anggota, Rp 6.600.000 dari Rp 10.000.000.
Map<String, Object?> vaultMember(
  String name,
  int contribution,
  String accent,
  String shape, {
  String role = 'member',
}) => {
  'user_id': 'u-$name',
  'display_name': name,
  'role': role,
  'accent': accent,
  'shape': shape,
  'contribution': contribution,
};

Map<String, Object?> vaultJson({
  String id = 'v-bali',
  String name = 'Liburan Bareng Bali',
  int total = 6600000,
  int target = 10000000,
  int percent = 66,
  String date = '2027-02-14',
  List<Map<String, Object?>>? members,
  int others = 0,
  bool archived = false,
  String role = 'owner',
}) {
  final m =
      members ??
      [
        vaultMember('Raka', 1650000, 'blue', 'circle', role: 'owner'),
        vaultMember('Nadia', 1800000, 'red', 'square'),
        vaultMember('Bima', 1650000, 'yellow', 'triangle'),
        vaultMember('Siti', 1500000, 'black', 'circle'),
      ];
  return {
    'id': id,
    'name': name,
    'total': total,
    'target_amount': target,
    'target_date': date,
    'percent': percent,
    'member_count': m.length,
    'my_contribution': 1650000,
    'avatars': [
      for (final x in m.take(4))
        {
          'initial': (x['display_name']! as String)[0],
          'accent': x['accent'],
          'shape': x['shape'],
        },
    ],
    'my_role': role,
    'invite_code': 'ABC234',
    'members': m,
    'others_contribution': others,
    'archived': archived,
  };
}

VaultDetail vaultDetail([Map<String, Object?>? json]) =>
    VaultDetail.fromJson(json ?? vaultJson());

VaultSummary vaultSummary([Map<String, Object?>? json]) =>
    VaultSummary.fromJson(json ?? vaultJson());

/// Entri ledger; [at] diberi sebagai waktu LOKAL supaya jam tampil sama di zona mana pun.
Map<String, Object?> entryJson({
  String id = 'e1',
  String kind = 'deposit',
  int amount = 300000,
  String? author = 'Nadia',
  DateTime? at,
  bool reversed = false,
  bool mine = false,
  String? note,
}) => {
  'id': id,
  'kind': kind,
  'amount': amount,
  'note': note,
  'occurred_at': (at ?? DateTime(2026, 12, 12, 19, 40))
      .toUtc()
      .toIso8601String(),
  'reversed': reversed,
  'author_name': author,
  'is_mine': mine,
};

Object ledgerPage(List<Map<String, Object?>> items, {String? next}) =>
    FakeAdapter.json(200, {'items': items, 'next_cursor': next});

/// Data acuan Home (mockup home.html): Rp 14.850.000, +12%, burn Rp 143.400, harian Rp 75.000,
/// satu langganan H-3 (Spotify), dua target, satu brankas, dua family plan.
Map<String, Object?> dashboardJson({
  int total = 14850000,
  Object? growth = 12,
  int goalCount = 2,
  int vaultCount = 1,
  int burn = 143400,
  int daily = 75000,
  List<Map<String, Object?>>? dueSoon,
  List<Object?>? goals,
  List<Map<String, Object?>>? vaults,
  List<Map<String, Object?>>? plans,
}) => {
  'total_savings': total,
  'growth_percent_this_month': growth,
  'goal_count': goalCount,
  'vault_count': vaultCount,
  'monthly_net_burn': burn,
  'monthly_gross': 340900,
  'daily_target': daily,
  'due_soon':
      dueSoon ??
      [
        {
          ...subJson(
            name: 'Spotify Family',
            amount: 86900,
            date: '2026-12-16',
            label: 'Gopay Auto',
            accent: 'red',
            days: 3,
          ),
        },
      ],
  'goals':
      goals ??
      (jsonDecode(
        File('test/fixtures/reference/goals.json').readAsStringSync(),
      ) as List<Object?>).take(2).toList(),
  'vaults': vaults ?? [vaultJson()],
  'family_plans':
      plans ??
      [
        {
          'id': 'p1',
          'name': 'Netflix',
          'filled_slots': 4,
          'total_slots': 4,
          'unpaid_count': 1,
        },
        {
          'id': 'p2',
          'name': 'Spotify',
          'filled_slots': 5,
          'total_slots': 6,
          'unpaid_count': 2,
        },
      ],
};

Map<String, Object?> meJson({
  String name = 'Raka Pratama',
  Object? email = 'raka@example.com',
  bool notify = true,
}) => {
  'id': 'u-1',
  'display_name': name,
  'email': email,
  'tz': 'Asia/Jakarta',
  'notify_enabled': notify,
};
