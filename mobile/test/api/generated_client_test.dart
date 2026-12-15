// Menguji klien hasil generate terhadap kontrak: uang int, allOf tergabung, PATCH tidak mengirim null.
import 'package:flutter_test/flutter_test.dart';
import 'package:stashly/api/stashly_api.dart';
import 'package:stashly/core/http.dart';

import '../support/fake_adapter.dart';

class _Tokens implements TokenSource {
  @override
  Future<String?> idToken({bool forceRefresh = false}) async => 't';
}

({StashlyApi api, FakeAdapter adapter}) _api(List<Object> responses) {
  final adapter = FakeAdapter(responses);
  final dio = buildDio(
    baseUrl: 'http://x/v1',
    tokens: _Tokens(),
    onSessionExpired: () {},
    adapter: adapter,
  );
  return (api: StashlyApi(dio), adapter: adapter);
}

void main() {
  test('getMe_parses_profile_and_null_email', () async {
    final c = _api([
      FakeAdapter.json(200, {
        'id': 'u1',
        'display_name': 'Raka',
        'email': null,
        'tz': 'Asia/Jakarta',
        'notify_enabled': true,
      }),
    ]);
    final me = await c.api.me.getMe();
    expect(
      (me.displayName, me.email, me.tz, me.notifyEnabled),
      ('Raka', null, 'Asia/Jakarta', true),
    );
    expect(c.adapter.requests.single.path, '/me');
    expect(c.adapter.requests.single.method, 'GET');
  });

  test('updateMe_sends_only_given_fields', () async {
    final c = _api([
      FakeAdapter.json(200, {
        'id': 'u1',
        'display_name': 'Raka B',
        'tz': 'Asia/Jakarta',
        'notify_enabled': true,
      }),
    ]);
    await c.api.me.updateMe(body: const MeUpdate(displayName: 'Raka B'));
    expect(c.adapter.requests.single.data, {'display_name': 'Raka B'});
  });

  test('GOAL-004 goal_patch_omits_unset_fields_instead_of_sending_null', () {
    expect(const GoalPatch(name: 'Laptop').toJson(), {'name': 'Laptop'});
    expect(const GoalPatch(targetAmount: 25000000).toJson(), {
      'target_amount': 25000000,
    });
  });

  test(
    'money_is_int_rupiah_and_allOf_models_merge_input_and_derived_fields',
    () {
      final g = Goal.fromJson({
        'name': 'Laptop Baru',
        'target_amount': 25000000,
        'target_date': '2027-03-01',
        'accent': 'blue',
        'shape': 'square',
        'id': 'g1',
        'saved': 16250000,
        'remaining': 8750000,
        'percent': 65,
        'days_left': 105,
        'simulation': {
          'state': 'on_track',
          'daily': 83334,
          'weekly': 583338,
          'min_daily': 83334,
        },
      });
      expect(g.targetAmount, isA<int>());
      expect(
        (g.saved, g.remaining, g.percent, g.daysLeft),
        (16250000, 8750000, 65, 105),
      );
      expect(g.name, 'Laptop Baru');
    },
  );
}
