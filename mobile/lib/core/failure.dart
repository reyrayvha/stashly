import 'package:dio/dio.dart';

/// Semua kegagalan API dipetakan ke sini (docs/mobile-plan.md §2.6). UI hanya mengenal tipe ini,
/// bukan DioException. [message] sudah berbahasa Indonesia: dari server (AUTH-030) untuk
/// respons berbadan `{code, message, fields?}`, dari klien untuk kegagalan jaringan.
sealed class ApiFailure implements Exception {
  const ApiFailure(this.message);

  final String message;

  /// Mengubah error Dio (atau lainnya) menjadi [ApiFailure].
  factory ApiFailure.from(Object error) {
    if (error is ApiFailure) return error;
    if (error is! DioException) return const UnknownFailure(_unknownMessage);
    switch (error.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.transformTimeout:
        return const TimeoutFailure();
      case DioExceptionType.connectionError:
        return const NetworkFailure();
      case DioExceptionType.cancel:
      case DioExceptionType.badCertificate:
        return const UnknownFailure(_unknownMessage);
      case DioExceptionType.badResponse:
      case DioExceptionType.unknown:
        final res = error.response;
        if (res == null) {
          return error.error is ApiFailure
              ? error.error! as ApiFailure
              : const NetworkFailure();
        }
        return _fromResponse(res);
    }
  }

  static ApiFailure _fromResponse(Response<dynamic> res) {
    final body = _Body.parse(res.data);
    final status = res.statusCode ?? 0;
    final message = body.message;
    switch (status) {
      case 401:
        return UnauthenticatedFailure(
          message ?? 'Sesi berakhir. Silakan masuk lagi.',
        );
      case 403:
        return ForbiddenFailure(
          body.code,
          message ?? 'Anda tidak punya akses untuk aksi ini.',
        );
      case 404:
        return NotFoundFailure(message ?? 'Data tidak ditemukan.');
      case 409:
        return ConflictFailure(
          body.code,
          message ?? 'Aksi ini bentrok dengan data terbaru.',
        );
      case 422:
        return ValidationFailure(
          body.code,
          message ?? 'Data belum valid.',
          body.fields,
        );
      case 503:
        return UnavailableFailure(
          message ?? 'Layanan sedang gangguan. Coba lagi sebentar.',
        );
      default:
        return const UnknownFailure(_unknownMessage);
    }
  }
}

const _unknownMessage = 'Terjadi kesalahan. Coba lagi.';

/// Tanpa respons: offline, DNS gagal, dst. (teks dari klien).
final class NetworkFailure extends ApiFailure {
  const NetworkFailure()
    : super('Tidak ada koneksi internet. Periksa jaringan lalu coba lagi.');
}

final class TimeoutFailure extends ApiFailure {
  const TimeoutFailure() : super('Koneksi terlalu lama. Coba lagi.');
}

/// 401 yang tidak terpulihkan (token tidak bisa diperbarui) → keluar ke layar login (AUTH-005).
final class UnauthenticatedFailure extends ApiFailure {
  const UnauthenticatedFailure(super.message);
}

final class NotFoundFailure extends ApiFailure {
  const NotFoundFailure(super.message);
}

/// 422. [fields] memetakan nama field ke pesan (hanya untuk `VALIDATION_FAILED`).
final class ValidationFailure extends ApiFailure {
  const ValidationFailure(this.code, super.message, this.fields);

  final String? code;
  final Map<String, String> fields;
}

final class ConflictFailure extends ApiFailure {
  const ConflictFailure(this.code, super.message);

  final String? code;
}

final class ForbiddenFailure extends ApiFailure {
  const ForbiddenFailure(this.code, super.message);

  final String? code;
}

/// 503: bukan logout; tampilkan banner dengan tombol coba lagi.
final class UnavailableFailure extends ApiFailure {
  const UnavailableFailure(super.message);
}

final class UnknownFailure extends ApiFailure {
  const UnknownFailure(super.message);
}

class _Body {
  const _Body(this.code, this.message, this.fields);

  final String? code;
  final String? message;
  final Map<String, String> fields;

  static _Body parse(Object? data) {
    if (data is! Map) return const _Body(null, null, {});
    final rawFields = data['fields'];
    return _Body(
      data['code'] is String ? data['code'] as String : null,
      data['message'] is String ? data['message'] as String : null,
      rawFields is Map
          ? {
              for (final e in rawFields.entries)
                if (e.value is String) e.key.toString(): e.value as String,
            }
          : const {},
    );
  }
}
