import 'package:dio/dio.dart';

import 'failure.dart';

/// Sumber ID token (Firebase Auth di Fase 1 lanjutan). Dipisah supaya interceptor bisa diuji
/// tanpa Firebase. Mengembalikan null bila tidak ada pengguna masuk.
abstract interface class TokenSource {
  Future<String?> idToken({bool forceRefresh = false});
}

const _retriedKey = 'stashly_retried_after_401';

/// Menempelkan `Authorization: Bearer <ID token>`. Pada 401: ambil token segar lalu ulangi
/// request **sekali** (AUTH-005). Bila tetap gagal atau token tidak bisa diperbarui,
/// panggil [onSessionExpired] dan teruskan error sebagai [UnauthenticatedFailure].
class AuthInterceptor extends Interceptor {
  AuthInterceptor({
    required this.dio,
    required this.tokens,
    required this.onSessionExpired,
  });

  final Dio dio;
  final TokenSource tokens;
  final void Function() onSessionExpired;

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    // Percobaan ulang membawa token segar dari onError; jangan ditimpa.
    if (options.extra[_retriedKey] == true) return handler.next(options);
    final token = await tokens.idToken();
    if (token != null) options.headers['Authorization'] = 'Bearer $token';
    handler.next(options);
  }

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    if (err.response?.statusCode != 401) return handler.next(err);
    final opts = err.requestOptions;
    if (opts.extra[_retriedKey] == true) {
      onSessionExpired();
      return handler.next(err);
    }
    final fresh = await _refresh();
    if (fresh == null) {
      onSessionExpired();
      return handler.next(err);
    }
    opts.extra[_retriedKey] = true;
    opts.headers['Authorization'] = 'Bearer $fresh';
    try {
      handler.resolve(await dio.fetch<dynamic>(opts));
    } on DioException catch (e) {
      handler.next(e);
    }
  }

  Future<String?> _refresh() async {
    try {
      return await tokens.idToken(forceRefresh: true);
    } on Object {
      return null;
    }
  }
}

/// Log aman: hanya `METHOD path -> status`. Tidak pernah mencatat header (Authorization),
/// body, atau query (bisa memuat PII). Hanya dipasang di flavor dev.
class SafeLogInterceptor extends Interceptor {
  SafeLogInterceptor(this.sink);

  final void Function(String line) sink;

  @override
  void onResponse(
    Response<dynamic> response,
    ResponseInterceptorHandler handler,
  ) {
    sink(
      '${response.requestOptions.method} ${response.requestOptions.uri.path} -> ${response.statusCode}',
    );
    handler.next(response);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    sink(
      '${err.requestOptions.method} ${err.requestOptions.uri.path} -> ${err.response?.statusCode ?? err.type.name}',
    );
    handler.next(err);
  }
}

/// Membuat Dio untuk klien API. Error selalu diubah menjadi [ApiFailure] (lewat `DioException.error`),
/// jadi pemanggil cukup `ApiFailure.from(e)`.
Dio buildDio({
  required String baseUrl,
  required TokenSource tokens,
  required void Function() onSessionExpired,
  void Function(String line)? log,
  HttpClientAdapter? adapter,
}) {
  final dio = Dio(
    BaseOptions(
      baseUrl: baseUrl,
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 20),
      sendTimeout: const Duration(seconds: 20),
      contentType: Headers.jsonContentType,
      responseType: ResponseType.json,
    ),
  );
  if (adapter != null) dio.httpClientAdapter = adapter;
  dio.interceptors.add(
    AuthInterceptor(
      dio: dio,
      tokens: tokens,
      onSessionExpired: onSessionExpired,
    ),
  );
  if (log != null) dio.interceptors.add(SafeLogInterceptor(log));
  return dio;
}
