import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../api/stashly_api.dart';
import '../../core/api_providers.dart';
import '../../core/failure.dart';
import '../co_save/vault_providers.dart';
import '../family_plan/family_plan_providers.dart';
import '../goals/goals_providers.dart';
import '../home/home_providers.dart';
import '../radar/radar_providers.dart';

/// Profil pengguna (AUTH-006). Kegagalan dilempar sebagai [ApiFailure].
final meProvider = FutureProvider<Me>((ref) async {
  try {
    return await ref.watch(apiProvider).me.getMe();
  } on Object catch (e) {
    throw ApiFailure.from(e);
  }
});

/// Membuang data pengguna yang tersimpan di provider, supaya akun berikutnya tidak melihat data lama.
void clearUserData(WidgetRef ref) {
  ref
    ..invalidate(meProvider)
    ..invalidate(dashboardProvider)
    ..invalidate(goalsProvider)
    ..invalidate(subscriptionsProvider)
    ..invalidate(familyPlansProvider)
    ..invalidate(vaultsProvider);
}

/// Memuat ulang data yang memuat nama pengguna (nama host family plan, anggota brankas, Home).
void refreshAfterProfileChange(WidgetRef ref) {
  ref
    ..invalidate(meProvider)
    ..invalidate(familyPlansProvider)
    ..invalidate(vaultsProvider)
    ..invalidate(dashboardProvider);
}
