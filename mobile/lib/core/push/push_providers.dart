import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../api/stashly_api.dart';
import '../api_providers.dart';
import '../auth/auth_providers.dart';
import '../router.dart';
import 'push_client.dart';
import 'push_route.dart';

final pushClientProvider = Provider<PushClient>(
  (ref) => const NoopPushClient(),
);

/// Push yang tiba saat app di depan, untuk ditampilkan sebagai toast.
final foregroundPushProvider = StreamProvider<PushMessage>(
  (ref) => ref.watch(pushClientProvider).foreground,
);

/// Naik setiap ada alasan menawarkan izin notifikasi (langganan atau brankas pertama dibuat).
class NotificationPromptRequest extends Notifier<int> {
  @override
  int build() => 0;

  void request() => state++;
}

final notificationPromptProvider =
    NotifierProvider<NotificationPromptRequest, int>(
      NotificationPromptRequest.new,
    );

/// Mendaftarkan token FCM setelah login dan saat token berganti (AUTH-010), serta membuka
/// layar tujuan saat push diketuk (SUB-024). Dipasang sekali di akar app.
final pushRegistrarProvider = Provider<void>((ref) {
  final client = ref.watch(pushClientProvider);
  var signedIn = false;
  var initialHandled = false;

  Future<void> register(String? token) async {
    if (token == null || !signedIn) return;
    try {
      await ref
          .read(apiProvider)
          .me
          .registerDevice(
            body: DeviceRegister(fcmToken: token, platform: Platform.android),
          );
    } on Object {
      // Gagal mendaftar tidak boleh mengganggu app; dicoba lagi saat login berikutnya atau token berganti.
    }
  }

  void open(String? raw) {
    final route = resolvePushRoute(raw);
    if (route != null) ref.read(routerProvider).go(route);
  }

  Future<void> onSignedIn() async {
    await register(await client.token());
    if (initialHandled) return;
    initialHandled = true;
    open(await client.initialRoute());
  }

  ref.listen(authStateProvider, (_, next) {
    final nowSignedIn = next.value != null;
    if (nowSignedIn && !signedIn) {
      signedIn = true;
      unawaited(onSignedIn());
    } else if (!nowSignedIn) {
      signedIn = false;
    }
  }, fireImmediately: true);

  final subs = [
    client.tokenRefreshes.listen(register),
    client.routeOpens.listen(open),
  ];
  ref.onDispose(() {
    for (final s in subs) {
      s.cancel();
    }
  });
});

/// Mencabut token perangkat dari server sebelum sign out (AUTH-011). Gagal jaringan tidak memblokir keluar.
Future<void> unregisterPushToken({
  required PushClient client,
  required StashlyApi api,
}) async {
  try {
    final token = await client.token();
    if (token == null) return;
    await api.me.unregisterDevice(fcmToken: token);
  } on Object {
    // Keluar tetap lanjut.
  }
}
