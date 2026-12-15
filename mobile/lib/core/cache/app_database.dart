import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

part 'app_database.g.dart';

/// Preferensi sederhana kunci-nilai (mis. pilihan HARIAN/MINGGUAN, GOAL-024).
/// Cache respons API per layar ditambahkan di tabel terpisah saat dibutuhkan (docs/mobile-plan.md §2.5).
class Prefs extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column<Object>> get primaryKey => {key};
}

@DriftDatabase(tables: [Prefs])
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.e);

  /// Database di berkas aplikasi (Android/iOS).
  factory AppDatabase.persistent() =>
      AppDatabase(driftDatabase(name: 'stashly'));

  @override
  int get schemaVersion => 1;

  Future<String?> getPref(String key) async {
    final row = await (select(
      prefs,
    )..where((p) => p.key.equals(key))).getSingleOrNull();
    return row?.value;
  }

  Future<void> setPref(String key, String value) => into(prefs)
      .insertOnConflictUpdate(PrefsCompanion.insert(key: key, value: value));

  Future<void> clearPrefs() => delete(prefs).go();
}
