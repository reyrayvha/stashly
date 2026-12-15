// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'family_plans_client.dart';

// dart format off

// **************************************************************************
// RetrofitGenerator
// **************************************************************************

// ignore_for_file: type=lint
// ignore_for_file: unnecessary_brace_in_string_interps,no_leading_underscores_for_local_identifiers,unused_element,unnecessary_string_interpolations,unused_element_parameter,avoid_unused_constructor_parameters,unreachable_from_main,avoid_redundant_argument_values

class _FamilyPlansClient extends FamilyPlansClient {
  _FamilyPlansClient._(
    this._dio,
    Dio _transport, {
    this.baseUrl,
    this.errorLogger,
  }) : super._(_transport);

  final Dio _dio;

  String? baseUrl;

  final ParseErrorLogger? errorLogger;

  @override
  Future<FamilyPlan> createFamilyPlan({
    Map<String, Object?> extra = const {
      "openapi.servers": [
        {"url": "https://api.stashly.id/v1"},
        {"url": "http://localhost:8080/v1"},
      ],
      "openapi.security": [
        {"firebase": []},
      ],
      "openapi.securitySchemes": {
        "firebase": {
          "type": "http",
          "scheme": "bearer",
          "bearerFormat": "Firebase ID token (JWT RS256)",
        },
      },
    },
    CancelToken? cancelToken,
    Options? options,
    required FamilyPlanInput body,
  }) async {
    final _extra = <String, dynamic>{};
    _extra.addAll(extra);
    final queryParameters = <String, dynamic>{};
    queryParameters.removeWhere((k, v) => v == null);
    final _headers = <String, dynamic>{
      r'Accept': 'application/json',
      r'Content-Type': 'application/json',
    };
    _headers.removeWhere((k, v) => v == null);
    final _data = <String, dynamic>{};
    _data.addAll(body.toJson());
    final _options = _setStreamType<FamilyPlan>(
      Options(
            method: 'POST',
            headers: _headers,
            extra: _extra,
            contentType: 'application/json',
          )
          .compose(
            _dio.options,
            '/family-plans',
            queryParameters: queryParameters,
            data: _data,
            cancelToken: cancelToken,
          )
          .copyWith(baseUrl: _combineBaseUrls(_dio.options.baseUrl, baseUrl)),
    );
    final _result = await _dio.fetch<Map<String, Object?>>(_options);
    late FamilyPlan _value;
    try {
      _value = FamilyPlan.fromJson(_result.data!);
    } on Object catch (e, s) {
      errorLogger?.logError(e, s, _options, response: _result);
      rethrow;
    }
    return _value;
  }

  @override
  Future<FamilyPlan> getFamilyPlan({
    Map<String, Object?> extra = const {
      "openapi.servers": [
        {"url": "https://api.stashly.id/v1"},
        {"url": "http://localhost:8080/v1"},
      ],
      "openapi.security": [
        {"firebase": []},
      ],
      "openapi.securitySchemes": {
        "firebase": {
          "type": "http",
          "scheme": "bearer",
          "bearerFormat": "Firebase ID token (JWT RS256)",
        },
      },
    },
    CancelToken? cancelToken,
    Options? options,
    required String planId,
  }) async {
    final _extra = <String, dynamic>{};
    _extra.addAll(extra);
    final queryParameters = <String, dynamic>{};
    queryParameters.removeWhere((k, v) => v == null);
    final _headers = <String, dynamic>{r'Accept': 'application/json'};
    _headers.removeWhere((k, v) => v == null);
    const Map<String, dynamic>? _data = null;
    final _options = _setStreamType<FamilyPlan>(
      Options(method: 'GET', headers: _headers, extra: _extra)
          .compose(
            _dio.options,
            '/family-plans/${planId}',
            queryParameters: queryParameters,
            data: _data,
            cancelToken: cancelToken,
          )
          .copyWith(baseUrl: _combineBaseUrls(_dio.options.baseUrl, baseUrl)),
    );
    final _result = await _dio.fetch<Map<String, Object?>>(_options);
    late FamilyPlan _value;
    try {
      _value = FamilyPlan.fromJson(_result.data!);
    } on Object catch (e, s) {
      errorLogger?.logError(e, s, _options, response: _result);
      rethrow;
    }
    return _value;
  }

  @override
  Future<void> deleteFamilyPlan({
    Map<String, Object?> extra = const {
      "openapi.servers": [
        {"url": "https://api.stashly.id/v1"},
        {"url": "http://localhost:8080/v1"},
      ],
      "openapi.security": [
        {"firebase": []},
      ],
      "openapi.securitySchemes": {
        "firebase": {
          "type": "http",
          "scheme": "bearer",
          "bearerFormat": "Firebase ID token (JWT RS256)",
        },
      },
    },
    CancelToken? cancelToken,
    Options? options,
    required String planId,
  }) async {
    final _extra = <String, dynamic>{};
    _extra.addAll(extra);
    final queryParameters = <String, dynamic>{};
    queryParameters.removeWhere((k, v) => v == null);
    final _headers = <String, dynamic>{r'Accept': 'application/json'};
    _headers.removeWhere((k, v) => v == null);
    const Map<String, dynamic>? _data = null;
    final _options = _setStreamType<void>(
      Options(method: 'DELETE', headers: _headers, extra: _extra)
          .compose(
            _dio.options,
            '/family-plans/${planId}',
            queryParameters: queryParameters,
            data: _data,
            cancelToken: cancelToken,
          )
          .copyWith(baseUrl: _combineBaseUrls(_dio.options.baseUrl, baseUrl)),
    );
    await _dio.fetch<void>(_options);
  }

  @override
  Future<FamilyPlan> updateFamilyPlan({
    Map<String, Object?> extra = const {
      "openapi.servers": [
        {"url": "https://api.stashly.id/v1"},
        {"url": "http://localhost:8080/v1"},
      ],
      "openapi.security": [
        {"firebase": []},
      ],
      "openapi.securitySchemes": {
        "firebase": {
          "type": "http",
          "scheme": "bearer",
          "bearerFormat": "Firebase ID token (JWT RS256)",
        },
      },
    },
    CancelToken? cancelToken,
    Options? options,
    required String planId,
    required FamilyPlanPatch body,
  }) async {
    final _extra = <String, dynamic>{};
    _extra.addAll(extra);
    final queryParameters = <String, dynamic>{};
    queryParameters.removeWhere((k, v) => v == null);
    final _headers = <String, dynamic>{
      r'Accept': 'application/json',
      r'Content-Type': 'application/json',
    };
    _headers.removeWhere((k, v) => v == null);
    final _data = <String, dynamic>{};
    _data.addAll(body.toJson());
    final _options = _setStreamType<FamilyPlan>(
      Options(
            method: 'PATCH',
            headers: _headers,
            extra: _extra,
            contentType: 'application/json',
          )
          .compose(
            _dio.options,
            '/family-plans/${planId}',
            queryParameters: queryParameters,
            data: _data,
            cancelToken: cancelToken,
          )
          .copyWith(baseUrl: _combineBaseUrls(_dio.options.baseUrl, baseUrl)),
    );
    final _result = await _dio.fetch<Map<String, Object?>>(_options);
    late FamilyPlan _value;
    try {
      _value = FamilyPlan.fromJson(_result.data!);
    } on Object catch (e, s) {
      errorLogger?.logError(e, s, _options, response: _result);
      rethrow;
    }
    return _value;
  }

  @override
  Future<FamilyPlan> addFamilyPlanMember({
    Map<String, Object?> extra = const {
      "openapi.servers": [
        {"url": "https://api.stashly.id/v1"},
        {"url": "http://localhost:8080/v1"},
      ],
      "openapi.security": [
        {"firebase": []},
      ],
      "openapi.securitySchemes": {
        "firebase": {
          "type": "http",
          "scheme": "bearer",
          "bearerFormat": "Firebase ID token (JWT RS256)",
        },
      },
    },
    CancelToken? cancelToken,
    Options? options,
    required String planId,
    required MemberName body,
  }) async {
    final _extra = <String, dynamic>{};
    _extra.addAll(extra);
    final queryParameters = <String, dynamic>{};
    queryParameters.removeWhere((k, v) => v == null);
    final _headers = <String, dynamic>{
      r'Accept': 'application/json',
      r'Content-Type': 'application/json',
    };
    _headers.removeWhere((k, v) => v == null);
    final _data = <String, dynamic>{};
    _data.addAll(body.toJson());
    final _options = _setStreamType<FamilyPlan>(
      Options(
            method: 'POST',
            headers: _headers,
            extra: _extra,
            contentType: 'application/json',
          )
          .compose(
            _dio.options,
            '/family-plans/${planId}/members',
            queryParameters: queryParameters,
            data: _data,
            cancelToken: cancelToken,
          )
          .copyWith(baseUrl: _combineBaseUrls(_dio.options.baseUrl, baseUrl)),
    );
    final _result = await _dio.fetch<Map<String, Object?>>(_options);
    late FamilyPlan _value;
    try {
      _value = FamilyPlan.fromJson(_result.data!);
    } on Object catch (e, s) {
      errorLogger?.logError(e, s, _options, response: _result);
      rethrow;
    }
    return _value;
  }

  @override
  Future<void> removeFamilyPlanMember({
    Map<String, Object?> extra = const {
      "openapi.servers": [
        {"url": "https://api.stashly.id/v1"},
        {"url": "http://localhost:8080/v1"},
      ],
      "openapi.security": [
        {"firebase": []},
      ],
      "openapi.securitySchemes": {
        "firebase": {
          "type": "http",
          "scheme": "bearer",
          "bearerFormat": "Firebase ID token (JWT RS256)",
        },
      },
    },
    CancelToken? cancelToken,
    Options? options,
    required String planId,
    required String memberId,
  }) async {
    final _extra = <String, dynamic>{};
    _extra.addAll(extra);
    final queryParameters = <String, dynamic>{};
    queryParameters.removeWhere((k, v) => v == null);
    final _headers = <String, dynamic>{r'Accept': 'application/json'};
    _headers.removeWhere((k, v) => v == null);
    const Map<String, dynamic>? _data = null;
    final _options = _setStreamType<void>(
      Options(method: 'DELETE', headers: _headers, extra: _extra)
          .compose(
            _dio.options,
            '/family-plans/${planId}/members/${memberId}',
            queryParameters: queryParameters,
            data: _data,
            cancelToken: cancelToken,
          )
          .copyWith(baseUrl: _combineBaseUrls(_dio.options.baseUrl, baseUrl)),
    );
    await _dio.fetch<void>(_options);
  }

  @override
  Future<FamilyPlan> renameFamilyPlanMember({
    Map<String, Object?> extra = const {
      "openapi.servers": [
        {"url": "https://api.stashly.id/v1"},
        {"url": "http://localhost:8080/v1"},
      ],
      "openapi.security": [
        {"firebase": []},
      ],
      "openapi.securitySchemes": {
        "firebase": {
          "type": "http",
          "scheme": "bearer",
          "bearerFormat": "Firebase ID token (JWT RS256)",
        },
      },
    },
    CancelToken? cancelToken,
    Options? options,
    required String planId,
    required String memberId,
    required MemberName body,
  }) async {
    final _extra = <String, dynamic>{};
    _extra.addAll(extra);
    final queryParameters = <String, dynamic>{};
    queryParameters.removeWhere((k, v) => v == null);
    final _headers = <String, dynamic>{
      r'Accept': 'application/json',
      r'Content-Type': 'application/json',
    };
    _headers.removeWhere((k, v) => v == null);
    final _data = <String, dynamic>{};
    _data.addAll(body.toJson());
    final _options = _setStreamType<FamilyPlan>(
      Options(
            method: 'PATCH',
            headers: _headers,
            extra: _extra,
            contentType: 'application/json',
          )
          .compose(
            _dio.options,
            '/family-plans/${planId}/members/${memberId}',
            queryParameters: queryParameters,
            data: _data,
            cancelToken: cancelToken,
          )
          .copyWith(baseUrl: _combineBaseUrls(_dio.options.baseUrl, baseUrl)),
    );
    final _result = await _dio.fetch<Map<String, Object?>>(_options);
    late FamilyPlan _value;
    try {
      _value = FamilyPlan.fromJson(_result.data!);
    } on Object catch (e, s) {
      errorLogger?.logError(e, s, _options, response: _result);
      rethrow;
    }
    return _value;
  }

  @override
  Future<FamilyPlan> setPaymentStatus({
    Map<String, Object?> extra = const {
      "openapi.servers": [
        {"url": "https://api.stashly.id/v1"},
        {"url": "http://localhost:8080/v1"},
      ],
      "openapi.security": [
        {"firebase": []},
      ],
      "openapi.securitySchemes": {
        "firebase": {
          "type": "http",
          "scheme": "bearer",
          "bearerFormat": "Firebase ID token (JWT RS256)",
        },
      },
    },
    CancelToken? cancelToken,
    Options? options,
    required String planId,
    required String memberId,
    required String period,
    required PaymentInput body,
  }) async {
    final _extra = <String, dynamic>{};
    _extra.addAll(extra);
    final queryParameters = <String, dynamic>{};
    queryParameters.removeWhere((k, v) => v == null);
    final _headers = <String, dynamic>{
      r'Accept': 'application/json',
      r'Content-Type': 'application/json',
    };
    _headers.removeWhere((k, v) => v == null);
    final _data = <String, dynamic>{};
    _data.addAll(body.toJson());
    final _options = _setStreamType<FamilyPlan>(
      Options(
            method: 'PUT',
            headers: _headers,
            extra: _extra,
            contentType: 'application/json',
          )
          .compose(
            _dio.options,
            '/family-plans/${planId}/members/${memberId}/payments/${period}',
            queryParameters: queryParameters,
            data: _data,
            cancelToken: cancelToken,
          )
          .copyWith(baseUrl: _combineBaseUrls(_dio.options.baseUrl, baseUrl)),
    );
    final _result = await _dio.fetch<Map<String, Object?>>(_options);
    late FamilyPlan _value;
    try {
      _value = FamilyPlan.fromJson(_result.data!);
    } on Object catch (e, s) {
      errorLogger?.logError(e, s, _options, response: _result);
      rethrow;
    }
    return _value;
  }

  RequestOptions _setStreamType<T>(RequestOptions requestOptions) {
    if (T != dynamic &&
        !(requestOptions.responseType == ResponseType.bytes ||
            requestOptions.responseType == ResponseType.stream)) {
      if (T == String) {
        requestOptions.responseType = ResponseType.plain;
      } else {
        requestOptions.responseType = ResponseType.json;
      }
    }
    return requestOptions;
  }

  String _combineBaseUrls(String dioBaseUrl, String? baseUrl) {
    if (baseUrl == null || baseUrl.trim().isEmpty) {
      return dioBaseUrl;
    }

    final url = Uri.parse(baseUrl);

    if (url.isAbsolute) {
      return url.toString();
    }

    return Uri.parse(dioBaseUrl).resolveUri(url).toString();
  }
}

// dart format on
