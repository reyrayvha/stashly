import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/stashly_api.dart';
import 'auth/auth_providers.dart';
import 'env.dart';
import 'http.dart';

/// Sumber ID token. Default: tanpa sesi (tidak ada token). Implementasi Firebase dipasang lewat
/// override saat Firebase dikonfigurasi (T000-43 lanjutan).
final tokenSourceProvider = Provider<TokenSource>(
  (ref) => const _NoTokenSource(),
);

class _NoTokenSource implements TokenSource {
  const _NoTokenSource();

  @override
  Future<String?> idToken({bool forceRefresh = false}) async => null;
}

final dioProvider = Provider<Dio>((ref) {
  return buildDio(
    baseUrl: Env.apiBaseUrl,
    tokens: ref.watch(tokenSourceProvider),
    onSessionExpired: () {
      ref.read(sessionNoticeProvider.notifier).expired();
      ref.read(authRepositoryProvider).signOut();
    },
  );
});

final apiProvider = Provider<StashlyApi>(
  (ref) => StashlyApi(ref.watch(dioProvider)),
);
