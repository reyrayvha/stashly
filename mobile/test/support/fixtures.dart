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
