import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stashly/core/failure.dart';
import 'package:stashly/core/http.dart';

import '../support/fake_adapter.dart';

class _Tokens implements TokenSource {
  _Tokens(this.normal, this.fresh);
  final String? normal;
  final String? fresh;
  final calls = <bool>[];

  @override
  Future<String?> idToken({bool forceRefresh = false}) async {
    calls.add(forceRefresh);
    return forceRefresh ? fresh : normal;
  }
}

const _unauth = {'code': 'UNAUTHENTICATED', 'message': 'Sesi berakhir.'};

({Dio dio, FakeAdapter adapter, _Tokens tokens, List<String> expired}) _setup(
  List<Object> responses, {
  String? normal = 'old',
  String? fresh = 'new',
}) {
  final adapter = FakeAdapter(responses);
  final tokens = _Tokens(normal, fresh);
  final expired = <String>[];
  final dio = buildDio(
    baseUrl: 'http://x/v1',
    tokens: tokens,
    onSessionExpired: () => expired.add('x'),
    adapter: adapter,
  );
  return (dio: dio, adapter: adapter, tokens: tokens, expired: expired);
}

void main() {
  test('AUTH-005 attaches_bearer_id_token', () async {
    final s = _setup([
      FakeAdapter.json(200, {'ok': true}),
    ]);
    await s.dio.get<dynamic>('/me');
    expect(s.adapter.requests.single.headers['Authorization'], 'Bearer old');
  });

  test('no_signed_in_user_sends_no_authorization_header', () async {
    final s = _setup([FakeAdapter.json(200, {})], normal: null);
    await s.dio.get<dynamic>('/health');
    expect(
      s.adapter.requests.single.headers.containsKey('Authorization'),
      isFalse,
    );
  });

  test('AUTH-005 401_refreshes_token_and_retries_exactly_once', () async {
    final s = _setup([
      FakeAdapter.json(401, _unauth),
      FakeAdapter.json(200, {'ok': true}),
    ]);
    final res = await s.dio.get<dynamic>('/me');
    expect(res.statusCode, 200);
    expect(s.adapter.requests.length, 2);
    expect(s.adapter.requests[1].headers['Authorization'], 'Bearer new');
    expect(s.tokens.calls, contains(true), reason: 'forceRefresh dipakai');
    expect(s.expired, isEmpty);
  });

  test(
    'AUTH-005 second_401_stops_retrying_and_signals_session_expired',
    () async {
      final s = _setup([
        FakeAdapter.json(401, _unauth),
        FakeAdapter.json(401, _unauth),
      ]);
      await expectLater(
        s.dio.get<dynamic>('/me'),
        throwsA(
          isA<DioException>().having(
            (e) => ApiFailure.from(e),
            'failure',
            isA<UnauthenticatedFailure>(),
          ),
        ),
      );
      expect(
        s.adapter.requests.length,
        2,
        reason: 'tidak ada percobaan ketiga',
      );
      expect(s.expired.length, 1);
    },
  );

  test(
    'AUTH-005 unrefreshable_token_signals_session_expired_without_retry',
    () async {
      final s = _setup([FakeAdapter.json(401, _unauth)], fresh: null);
      await expectLater(
        s.dio.get<dynamic>('/me'),
        throwsA(isA<DioException>()),
      );
      expect(s.adapter.requests.length, 1);
      expect(s.expired.length, 1);
    },
  );

  test('503_unavailable_does_not_sign_the_user_out', () async {
    final s = _setup([
      FakeAdapter.json(503, {'code': 'UNAVAILABLE', 'message': 'Gangguan.'}),
    ]);
    await expectLater(s.dio.get<dynamic>('/me'), throwsA(isA<DioException>()));
    expect(s.expired, isEmpty);
    expect(s.adapter.requests.length, 1);
  });

  test('other_errors_are_not_retried', () async {
    final s = _setup([
      FakeAdapter.json(409, {'code': 'PLAN_FULL', 'message': 'Penuh.'}),
    ]);
    await expectLater(
      s.dio.post<dynamic>('/family-plans'),
      throwsA(isA<DioException>()),
    );
    expect(s.adapter.requests.length, 1);
    expect(s.expired, isEmpty);
  });

  test('log_never_contains_token_body_or_query', () async {
    final lines = <String>[];
    final adapter = FakeAdapter([
      FakeAdapter.json(200, {'display_name': 'Rahasia'}),
    ]);
    final dio = buildDio(
      baseUrl: 'http://x/v1',
      tokens: _Tokens('super-secret-token', null),
      onSessionExpired: () {},
      log: lines.add,
      adapter: adapter,
    );
    await dio.get<dynamic>('/me', queryParameters: {'email': 'a@b.c'});
    expect(lines, ['GET /v1/me -> 200']);
    expect(lines.join(), isNot(contains('super-secret-token')));
    expect(lines.join(), isNot(contains('Rahasia')));
    expect(lines.join(), isNot(contains('a@b.c')));
  });
}
