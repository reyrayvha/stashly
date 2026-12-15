// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'vaults_client.dart';

// dart format off

// **************************************************************************
// RetrofitGenerator
// **************************************************************************

// ignore_for_file: type=lint
// ignore_for_file: unnecessary_brace_in_string_interps,no_leading_underscores_for_local_identifiers,unused_element,unnecessary_string_interpolations,unused_element_parameter,avoid_unused_constructor_parameters,unreachable_from_main,avoid_redundant_argument_values

class _VaultsClient extends VaultsClient {
  _VaultsClient._(this._dio, Dio _transport, {this.baseUrl, this.errorLogger})
    : super._(_transport);

  final Dio _dio;

  String? baseUrl;

  final ParseErrorLogger? errorLogger;

  @override
  Future<VaultDetail> createVault({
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
    required VaultInput body,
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
    final _options = _setStreamType<VaultDetail>(
      Options(
            method: 'POST',
            headers: _headers,
            extra: _extra,
            contentType: 'application/json',
          )
          .compose(
            _dio.options,
            '/vaults',
            queryParameters: queryParameters,
            data: _data,
            cancelToken: cancelToken,
          )
          .copyWith(baseUrl: _combineBaseUrls(_dio.options.baseUrl, baseUrl)),
    );
    final _result = await _dio.fetch<Map<String, Object?>>(_options);
    late VaultDetail _value;
    try {
      _value = VaultDetail.fromJson(_result.data!);
    } on Object catch (e, s) {
      errorLogger?.logError(e, s, _options, response: _result);
      rethrow;
    }
    return _value;
  }

  @override
  Future<VaultDetail> joinVault({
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
    required JoinVaultRequest body,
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
    final _options = _setStreamType<VaultDetail>(
      Options(
            method: 'POST',
            headers: _headers,
            extra: _extra,
            contentType: 'application/json',
          )
          .compose(
            _dio.options,
            '/vaults/join',
            queryParameters: queryParameters,
            data: _data,
            cancelToken: cancelToken,
          )
          .copyWith(baseUrl: _combineBaseUrls(_dio.options.baseUrl, baseUrl)),
    );
    final _result = await _dio.fetch<Map<String, Object?>>(_options);
    late VaultDetail _value;
    try {
      _value = VaultDetail.fromJson(_result.data!);
    } on Object catch (e, s) {
      errorLogger?.logError(e, s, _options, response: _result);
      rethrow;
    }
    return _value;
  }

  @override
  Future<VaultDetail> getVault({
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
    required String vaultId,
  }) async {
    final _extra = <String, dynamic>{};
    _extra.addAll(extra);
    final queryParameters = <String, dynamic>{};
    queryParameters.removeWhere((k, v) => v == null);
    final _headers = <String, dynamic>{r'Accept': 'application/json'};
    _headers.removeWhere((k, v) => v == null);
    const Map<String, dynamic>? _data = null;
    final _options = _setStreamType<VaultDetail>(
      Options(method: 'GET', headers: _headers, extra: _extra)
          .compose(
            _dio.options,
            '/vaults/${vaultId}',
            queryParameters: queryParameters,
            data: _data,
            cancelToken: cancelToken,
          )
          .copyWith(baseUrl: _combineBaseUrls(_dio.options.baseUrl, baseUrl)),
    );
    final _result = await _dio.fetch<Map<String, Object?>>(_options);
    late VaultDetail _value;
    try {
      _value = VaultDetail.fromJson(_result.data!);
    } on Object catch (e, s) {
      errorLogger?.logError(e, s, _options, response: _result);
      rethrow;
    }
    return _value;
  }

  @override
  Future<RegenerateInviteCodeResponse200> regenerateInviteCode({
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
    required String vaultId,
  }) async {
    final _extra = <String, dynamic>{};
    _extra.addAll(extra);
    final queryParameters = <String, dynamic>{};
    queryParameters.removeWhere((k, v) => v == null);
    final _headers = <String, dynamic>{r'Accept': 'application/json'};
    _headers.removeWhere((k, v) => v == null);
    const Map<String, dynamic>? _data = null;
    final _options = _setStreamType<RegenerateInviteCodeResponse200>(
      Options(method: 'POST', headers: _headers, extra: _extra)
          .compose(
            _dio.options,
            '/vaults/${vaultId}/invite-code',
            queryParameters: queryParameters,
            data: _data,
            cancelToken: cancelToken,
          )
          .copyWith(baseUrl: _combineBaseUrls(_dio.options.baseUrl, baseUrl)),
    );
    final _result = await _dio.fetch<Map<String, Object?>>(_options);
    late RegenerateInviteCodeResponse200 _value;
    try {
      _value = RegenerateInviteCodeResponse200.fromJson(_result.data!);
    } on Object catch (e, s) {
      errorLogger?.logError(e, s, _options, response: _result);
      rethrow;
    }
    return _value;
  }

  @override
  Future<void> leaveVault({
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
    required String vaultId,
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
            '/vaults/${vaultId}/leave',
            queryParameters: queryParameters,
            data: _data,
            cancelToken: cancelToken,
          )
          .copyWith(baseUrl: _combineBaseUrls(_dio.options.baseUrl, baseUrl)),
    );
    await _dio.fetch<void>(_options);
  }

  @override
  Future<void> archiveVault({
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
    required String vaultId,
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
            '/vaults/${vaultId}/archive',
            queryParameters: queryParameters,
            data: _data,
            cancelToken: cancelToken,
          )
          .copyWith(baseUrl: _combineBaseUrls(_dio.options.baseUrl, baseUrl)),
    );
    await _dio.fetch<void>(_options);
  }

  @override
  Future<LedgerPage> listVaultEntries({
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
    required String vaultId,
    String? cursor,
  }) async {
    final _extra = <String, dynamic>{};
    _extra.addAll(extra);
    final queryParameters = <String, dynamic>{r'cursor': cursor};
    queryParameters.removeWhere((k, v) => v == null);
    final _headers = <String, dynamic>{r'Accept': 'application/json'};
    _headers.removeWhere((k, v) => v == null);
    const Map<String, dynamic>? _data = null;
    final _options = _setStreamType<LedgerPage>(
      Options(method: 'GET', headers: _headers, extra: _extra)
          .compose(
            _dio.options,
            '/vaults/${vaultId}/entries',
            queryParameters: queryParameters,
            data: _data,
            cancelToken: cancelToken,
          )
          .copyWith(baseUrl: _combineBaseUrls(_dio.options.baseUrl, baseUrl)),
    );
    final _result = await _dio.fetch<Map<String, Object?>>(_options);
    late LedgerPage _value;
    try {
      _value = LedgerPage.fromJson(_result.data!);
    } on Object catch (e, s) {
      errorLogger?.logError(e, s, _options, response: _result);
      rethrow;
    }
    return _value;
  }

  @override
  Future<VaultDetail> createVaultEntry({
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
    required String vaultId,
    required CreateVaultEntryRequest body,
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
    final _options = _setStreamType<VaultDetail>(
      Options(
            method: 'POST',
            headers: _headers,
            extra: _extra,
            contentType: 'application/json',
          )
          .compose(
            _dio.options,
            '/vaults/${vaultId}/entries',
            queryParameters: queryParameters,
            data: _data,
            cancelToken: cancelToken,
          )
          .copyWith(baseUrl: _combineBaseUrls(_dio.options.baseUrl, baseUrl)),
    );
    final _result = await _dio.fetch<Map<String, Object?>>(_options);
    late VaultDetail _value;
    try {
      _value = VaultDetail.fromJson(_result.data!);
    } on Object catch (e, s) {
      errorLogger?.logError(e, s, _options, response: _result);
      rethrow;
    }
    return _value;
  }

  @override
  Future<VaultDetail> reverseVaultEntry({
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
    required String vaultId,
    required String entryId,
  }) async {
    final _extra = <String, dynamic>{};
    _extra.addAll(extra);
    final queryParameters = <String, dynamic>{};
    queryParameters.removeWhere((k, v) => v == null);
    final _headers = <String, dynamic>{r'Accept': 'application/json'};
    _headers.removeWhere((k, v) => v == null);
    const Map<String, dynamic>? _data = null;
    final _options = _setStreamType<VaultDetail>(
      Options(method: 'POST', headers: _headers, extra: _extra)
          .compose(
            _dio.options,
            '/vaults/${vaultId}/entries/${entryId}/reverse',
            queryParameters: queryParameters,
            data: _data,
            cancelToken: cancelToken,
          )
          .copyWith(baseUrl: _combineBaseUrls(_dio.options.baseUrl, baseUrl)),
    );
    final _result = await _dio.fetch<Map<String, Object?>>(_options);
    late VaultDetail _value;
    try {
      _value = VaultDetail.fromJson(_result.data!);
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
