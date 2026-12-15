import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../api/stashly_api.dart';
import '../../core/api_providers.dart';
import '../../core/failure.dart';

/// Daftar target aktif, terurut `target_date` terdekat (GOAL-003). Kegagalan dilempar sebagai [ApiFailure].
final goalsProvider = FutureProvider<List<Goal>>((ref) async {
  try {
    return await ref.watch(apiProvider).goals.listGoals();
  } on Object catch (e) {
    throw ApiFailure.from(e);
  }
});

/// Tampilan simulasi: nominal per hari atau per minggu (GOAL-024; penyimpanan lokal di T001-11).
enum Cadence { daily, weekly }

class CadenceNotifier extends Notifier<Cadence> {
  @override
  Cadence build() => Cadence.daily;

  void set(Cadence c) => state = c;
}

final cadenceProvider = NotifierProvider<CadenceNotifier, Cadence>(
  CadenceNotifier.new,
);
