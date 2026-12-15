import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../api/stashly_api.dart';
import '../../core/api_providers.dart';
import '../../core/cache/db_providers.dart';
import '../../core/failure.dart';

/// Daftar target aktif, terurut `target_date` terdekat (GOAL-003). Kegagalan dilempar sebagai [ApiFailure].
final goalsProvider = FutureProvider<List<Goal>>((ref) async {
  try {
    return await ref.watch(apiProvider).goals.listGoals();
  } on Object catch (e) {
    throw ApiFailure.from(e);
  }
});

/// Tampilan simulasi: nominal per hari atau per minggu (GOAL-024).
enum Cadence { daily, weekly }

const _cadenceKey = 'goals.cadence';

/// Pilihan HARIAN/MINGGUAN. Disimpan di database lokal dan dibaca lagi saat app dibuka (GOAL-024).
/// Sebelum nilai tersimpan terbaca, tampilan memakai HARIAN; pilihan pengguna tidak pernah ditimpa
/// oleh pembacaan yang terlambat.
class CadenceNotifier extends Notifier<Cadence> {
  bool _touched = false;

  @override
  Cadence build() {
    _load();
    return Cadence.daily;
  }

  Future<void> _load() async {
    try {
      final saved = await ref.read(appDatabaseProvider).getPref(_cadenceKey);
      if (ref.mounted && !_touched && saved != null) {
        state = Cadence.values.firstWhere(
          (c) => c.name == saved,
          orElse: () => Cadence.daily,
        );
      }
    } on Object {
      // Preferensi gagal dibaca: tetap HARIAN.
    }
  }

  void set(Cadence c) {
    _touched = true;
    state = c;
    unawaited(
      ref
          .read(appDatabaseProvider)
          .setPref(_cadenceKey, c.name)
          .catchError((Object _) {}),
    );
  }
}

final cadenceProvider = NotifierProvider<CadenceNotifier, Cadence>(
  CadenceNotifier.new,
);

/// Target bawaan untuk modul simulasi (GOAL-025): `days_left` terkecil di antara yang belum
/// tercapai (urutan API = `target_date` terdekat menjadi pemutus seri). Bila semuanya tercapai,
/// target pertama. Daftar kosong -> null.
Goal? defaultSimulationGoal(List<Goal> goals) {
  if (goals.isEmpty) return null;
  Goal? best;
  for (final g in goals) {
    if (g.simulation.state == SimulationState.reached) continue;
    if (best == null || g.daysLeft < best.daysLeft) best = g;
  }
  return best ?? goals.first;
}

/// Pilihan pengguna di pemilih target (hanya selama sesi app; bukan preferensi tersimpan).
class SimulationGoalChoice extends Notifier<String?> {
  @override
  String? build() => null;

  void choose(String goalId) => state = goalId;
}

final simulationGoalChoiceProvider =
    NotifierProvider<SimulationGoalChoice, String?>(SimulationGoalChoice.new);

/// Target yang dipakai modul simulasi: pilihan pengguna bila masih ada di daftar, selain itu bawaan.
final simulationGoalProvider = Provider<Goal?>((ref) {
  final goals = ref.watch(goalsProvider).value;
  if (goals == null) return null;
  final choice = ref.watch(simulationGoalChoiceProvider);
  for (final g in goals) {
    if (g.id == choice) return g;
  }
  return defaultSimulationGoal(goals);
});
