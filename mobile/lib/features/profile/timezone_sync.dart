import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../api/stashly_api.dart';
import '../../core/api_providers.dart';
import '../../core/auth/auth_providers.dart';
import '../../core/device.dart';
import '../co_save/vault_providers.dart';
import '../family_plan/family_plan_providers.dart';
import '../goals/goals_providers.dart';
import '../home/home_providers.dart';
import '../radar/radar_providers.dart';
import 'profile_providers.dart';

/// Menyamakan `tz` pengguna dengan zona perangkat saat app dibuka atau kembali ke depan (AUTH-007).
/// Diam-diam: kegagalan diabaikan dan dicoba lagi di pembukaan berikutnya. Dipasang di akar app.
final timezoneSyncProvider = Provider<void>((ref) {
  var signedIn = false;
  var running = false;

  Future<void> sync() async {
    if (!signedIn || running) return;
    running = true;
    try {
      final tz = await ref.read(deviceProvider).timeZone();
      if (tz == null || !ref.mounted || !signedIn) return;
      final api = ref.read(apiProvider);
      if ((await api.me.getMe()).tz == tz || !ref.mounted || !signedIn) return;
      await api.me.updateMe(body: MeUpdate(tz: tz));
      if (!ref.mounted) return;
      // "Hari ini" ikut zona pengguna, jadi semua angka hari dari server bisa berubah.
      ref
        ..invalidate(meProvider)
        ..invalidate(dashboardProvider)
        ..invalidate(goalsProvider)
        ..invalidate(subscriptionsProvider)
        ..invalidate(familyPlansProvider)
        ..invalidate(vaultsProvider);
    } on Object {
      // Dicoba lagi di pembukaan berikutnya.
    } finally {
      running = false;
    }
  }

  ref.listen(authStateProvider, (_, next) {
    final now = next.value != null;
    final justSignedIn = now && !signedIn;
    signedIn = now;
    if (justSignedIn) unawaited(sync());
  }, fireImmediately: true);

  final lifecycle = AppLifecycleListener(onResume: () => unawaited(sync()));
  ref.onDispose(lifecycle.dispose);
});
