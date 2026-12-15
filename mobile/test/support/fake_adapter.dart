import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';

/// Adapter HTTP palsu: antrean respons berurutan, mencatat request yang masuk.
class FakeAdapter implements HttpClientAdapter {
  FakeAdapter(this._responses);

  final List<Object> _responses; // ResponseBody atau DioException builder
  final List<RequestOptions> requests = [];

  static ResponseBody json(int status, Object? body) => ResponseBody.fromString(
    jsonEncode(body),
    status,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    },
  );

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    final next = _responses.removeAt(0);
    if (next is DioException Function(RequestOptions)) throw next(options);
    return next as ResponseBody;
  }

  @override
  void close({bool force = false}) {}
}
