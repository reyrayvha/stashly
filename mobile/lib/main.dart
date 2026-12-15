import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';

void main() {
  // Tanpa percobaan ulang otomatis: kegagalan API ditampilkan dengan tombol Coba lagi.
  runApp(ProviderScope(retry: (_, _) => null, child: const StashlyApp()));
}
