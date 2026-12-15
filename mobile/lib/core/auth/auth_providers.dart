import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'auth_repository.dart';

/// Di-override di `main.dart` dengan implementasi Firebase; test memakai fake.
final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => const UnconfiguredAuthRepository(),
);

/// Status sesi. `AsyncLoading` = belum diketahui (splash); `data(null)` = keluar.
final authStateProvider = StreamProvider<AuthUser?>(
  (ref) => ref.watch(authRepositoryProvider).authStateChanges(),
);

/// Pesan di layar login setelah sesi dipaksa berakhir (AUTH-005: token tidak bisa diperbarui).
class SessionNotice extends Notifier<String?> {
  @override
  String? build() => null;

  void expired() => state = 'Sesi berakhir. Silakan masuk lagi.';

  void accountDeleted() => state = 'Akun Anda sudah dihapus.';

  void clear() => state = null;
}

final sessionNoticeProvider = NotifierProvider<SessionNotice, String?>(
  SessionNotice.new,
);
