import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart' show ResponseBody;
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
({StashlyApi api, FakeAdapter adapter}) fakeApi(List<Object> responses) {
  final adapter = FakeAdapter(responses);
  final dio = buildDio(
    baseUrl: 'http://x/v1',
    tokens: _Tokens(),
    onSessionExpired: () {},
    adapter: adapter,
  );
  return (api: StashlyApi(dio), adapter: adapter);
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

ResponseBody fakeJson(Object? body, [int status = 200]) => FakeAdapter.json(status, body);
