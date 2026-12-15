import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stashly/core/cache/app_database.dart';
import 'package:stashly/core/cache/db_providers.dart';
import 'package:stashly/features/goals/goals_providers.dart';

/// Database yang membaca preferensi dengan lambat, untuk menguji balapan baca-tulis.
class _SlowDb extends AppDatabase {
  _SlowDb() : super(NativeDatabase.memory());

  @override
  Future<String?> getPref(String key) async {
    await Future<void>.delayed(const Duration(milliseconds: 40));
    return 'weekly';
  }
}

void main() {
  test('GOAL-024 late_read_of_saved_value_never_overwrites_a_choice_made_meanwhile', () async {
    final db = _SlowDb();
    final container = ProviderContainer(
      overrides: [appDatabaseProvider.overrideWithValue(db)],
    );
    addTearDown(() async {
      container.dispose();
      await db.close();
    });
    expect(container.read(cadenceProvider), Cadence.daily);
    container
        .read(cadenceProvider.notifier)
        .set(Cadence.daily); // pengguna memilih HARIAN sebelum baca selesai
    await Future<void>.delayed(const Duration(milliseconds: 120));
    expect(container.read(cadenceProvider), Cadence.daily);
  });

  test('GOAL-024 saved_value_is_applied_when_user_has_not_chosen', () async {
    final db = _SlowDb();
    final container = ProviderContainer(
      overrides: [appDatabaseProvider.overrideWithValue(db)],
    );
    addTearDown(() async {
      container.dispose();
      await db.close();
    });
    container.listen(cadenceProvider, (_, _) {});
    await Future<void>.delayed(const Duration(milliseconds: 120));
    expect(container.read(cadenceProvider), Cadence.weekly);
  });

  test('disposing_before_the_read_finishes_does_not_throw', () async {
    final db = _SlowDb();
    final container = ProviderContainer(
      overrides: [appDatabaseProvider.overrideWithValue(db)],
    );
    container.read(cadenceProvider);
    container.dispose();
    await Future<void>.delayed(const Duration(milliseconds: 120));
    await db.close();
  });
}
