// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'subscriptions_client.dart';

// dart format off

// **************************************************************************
// RetrofitGenerator
// **************************************************************************

// ignore_for_file: type=lint
// ignore_for_file: unnecessary_brace_in_string_interps,no_leading_underscores_for_local_identifiers,unused_element,unnecessary_string_interpolations,unused_element_parameter,avoid_unused_constructor_parameters,unreachable_from_main,avoid_redundant_argument_values

class _SubscriptionsClient extends SubscriptionsClient {
  _SubscriptionsClient._(
    this._dio,
    Dio _transport, {
    this.baseUrl,
    this.errorLogger,
  }) : super._(_transport);

  final Dio _dio;

  String? baseUrl;

  final ParseErrorLogger? errorLogger;

  @override
  Future<SubscriptionList> listSubscriptions({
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
  }) async {
    final _extra = <String, dynamic>{};
    _extra.addAll(extra);
    final queryParameters = <String, dynamic>{};
    queryParameters.removeWhere((k, v) => v == null);
    final _headers = <String, dynamic>{r'Accept': 'application/json'};
    _headers.removeWhere((k, v) => v == null);
    const Map<String, dynamic>? _data = null;
    final _options = _setStreamType<SubscriptionList>(
      Options(method: 'GET', headers: _headers, extra: _extra)
          .compose(
            _dio.options,
            '/subscriptions',
            queryParameters: queryParameters,
            data: _data,
            cancelToken: cancelToken,
          )
          .copyWith(baseUrl: _combineBaseUrls(_dio.options.baseUrl, baseUrl)),
    );
    final _result = await _dio.fetch<Map<String, Object?>>(_options);
    late SubscriptionList _value;
    try {
      _value = SubscriptionList.fromJson(_result.data!);
    } on Object catch (e, s) {
      errorLogger?.logError(e, s, _options, response: _result);
      rethrow;
    }
    return _value;
  }

  @override
  Future<Subscription> createSubscription({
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
    required SubscriptionInput body,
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
    final _options = _setStreamType<Subscription>(
      Options(
            method: 'POST',
            headers: _headers,
            extra: _extra,
            contentType: 'application/json',
          )
          .compose(
            _dio.options,
            '/subscriptions',
            queryParameters: queryParameters,
            data: _data,
            cancelToken: cancelToken,
          )
          .copyWith(baseUrl: _combineBaseUrls(_dio.options.baseUrl, baseUrl)),
    );
    final _result = await _dio.fetch<Map<String, Object?>>(_options);
    late Subscription _value;
    try {
      _value = Subscription.fromJson(_result.data!);
    } on Object catch (e, s) {
      errorLogger?.logError(e, s, _options, response: _result);
      rethrow;
    }
    return _value;
  }

  @override
  Future<Subscription> updateSubscription({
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
    required String subscriptionId,
    required SubscriptionPatch body,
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
    final _options = _setStreamType<Subscription>(
      Options(
            method: 'PATCH',
            headers: _headers,
            extra: _extra,
            contentType: 'application/json',
          )
          .compose(
            _dio.options,
            '/subscriptions/${subscriptionId}',
            queryParameters: queryParameters,
            data: _data,
            cancelToken: cancelToken,
          )
          .copyWith(baseUrl: _combineBaseUrls(_dio.options.baseUrl, baseUrl)),
    );
    final _result = await _dio.fetch<Map<String, Object?>>(_options);
    late Subscription _value;
    try {
      _value = Subscription.fromJson(_result.data!);
    } on Object catch (e, s) {
      errorLogger?.logError(e, s, _options, response: _result);
      rethrow;
    }
    return _value;
  }

  @override
  Future<void> archiveSubscription({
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
    required String subscriptionId,
  }) async {
    final _extra = <String, dynamic>{};
    _extra.addAll(extra);
    final queryParameters = <String, dynamic>{};
    queryParameters.removeWhere((k, v) => v == null);
    final _headers = <String, dynamic>{r'Accept': 'application/json'};
    _headers.removeWhere((k, v) => v == null);
    const Map<String, dynamic>? _data = null;
    final _options = _setStreamType<void>(
      Options(method: 'POST', headers: _headers, extra: _extra)
          .compose(
            _dio.options,
            '/subscriptions/${subscriptionId}/archive',
            queryParameters: queryParameters,
            data: _data,
            cancelToken: cancelToken,
          )
          .copyWith(baseUrl: _combineBaseUrls(_dio.options.baseUrl, baseUrl)),
    );
    await _dio.fetch<void>(_options);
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
