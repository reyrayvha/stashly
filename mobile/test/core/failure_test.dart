import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stashly/core/failure.dart';

DioException _res(int status, [Object? data]) {
  final opts = RequestOptions(path: '/x');
  return DioException(
    requestOptions: opts,
    type: DioExceptionType.badResponse,
    response: Response(requestOptions: opts, statusCode: status, data: data),
  );
}

DioException _type(DioExceptionType t) => DioException(
  requestOptions: RequestOptions(path: '/x'),
  type: t,
);

void main() {
  test('AUTH-030 422_maps_fields_and_uses_server_message', () {
    final f = ApiFailure.from(
      _res(422, {
        'code': 'VALIDATION_FAILED',
        'message': 'Data belum valid.',
        'fields': {
          'name': 'Nama wajib diisi',
          'target_amount': 'Minimal Rp 10.000',
        },
      }),
    );
    expect(f, isA<ValidationFailure>());
    f as ValidationFailure;
    expect(f.code, 'VALIDATION_FAILED');
    expect(f.message, 'Data belum valid.');
    expect(f.fields, {
      'name': 'Nama wajib diisi',
      'target_amount': 'Minimal Rp 10.000',
    });
  });

  test('status_codes_map_to_failure_types', () {
    expect(
      ApiFailure.from(_res(401, {'code': 'UNAUTHENTICATED', 'message': 'x'})),
      isA<UnauthenticatedFailure>(),
    );
    expect(
      ApiFailure.from(
        _res(403, {
          'code': 'NOT_ENTRY_OWNER',
          'message': 'Bukan setoran Anda.',
        }),
      ),
      isA<ForbiddenFailure>(),
    );
    expect(
      ApiFailure.from(
        _res(404, {'code': 'NOT_FOUND', 'message': 'Tidak ada.'}),
      ),
      isA<NotFoundFailure>(),
    );
    final c = ApiFailure.from(
      _res(409, {'code': 'PLAN_FULL', 'message': 'Slot penuh.'}),
    ) as ConflictFailure;
    expect((c.code, c.message), ('PLAN_FULL', 'Slot penuh.'));
    expect(
      ApiFailure.from(
        _res(503, {'code': 'UNAVAILABLE', 'message': 'Gangguan.'}),
      ),
      isA<UnavailableFailure>(),
    );
    expect(
      ApiFailure.from(
        _res(500, {'code': 'INTERNAL', 'message': 'internal detail'}),
      ),
      isA<UnknownFailure>(),
    );
  });

  test('server_internal_error_detail_is_not_shown_to_user', () {
    final f = ApiFailure.from(
      _res(500, {
        'code': 'INTERNAL',
        'message': 'pg: relation x does not exist',
      }),
    );
    expect(f.message, isNot(contains('pg:')));
  });

  test('missing_or_malformed_body_falls_back_to_client_copy', () {
    expect(
      ApiFailure.from(_res(404, '<html>')).message,
      'Data tidak ditemukan.',
    );
    expect(ApiFailure.from(_res(422, null)), isA<ValidationFailure>());
    expect(
      (ApiFailure.from(
        _res(422, {'fields': 'bukan map'}),
      ) as ValidationFailure).fields,
      isEmpty,
    );
    expect(
      (ApiFailure.from(
        _res(422, {
          'fields': {'a': 1, 'b': 'ok'},
        }),
      ) as ValidationFailure).fields,
      {'b': 'ok'},
    );
  });

  test('no_response_maps_to_network_or_timeout', () {
    expect(
      ApiFailure.from(_type(DioExceptionType.connectionError)),
      isA<NetworkFailure>(),
    );
    expect(
      ApiFailure.from(_type(DioExceptionType.connectionTimeout)),
      isA<TimeoutFailure>(),
    );
    expect(
      ApiFailure.from(_type(DioExceptionType.receiveTimeout)),
      isA<TimeoutFailure>(),
    );
    expect(
      ApiFailure.from(_type(DioExceptionType.unknown)),
      isA<NetworkFailure>(),
    );
    expect(ApiFailure.from(StateError('x')), isA<UnknownFailure>());
  });
}
