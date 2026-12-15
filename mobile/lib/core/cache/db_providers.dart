import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app_database.dart';

/// Database lokal. Test meng-override dengan `AppDatabase(NativeDatabase.memory())`.
final appDatabaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase.persistent();
  ref.onDispose(db.close);
  return db;
});
