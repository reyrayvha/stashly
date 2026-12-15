import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Memuat font bundel ke test (tanpa ini Flutter memakai font Ahem: teks jadi kotak).
/// Dipakai juga oleh golden test supaya hasil deterministik (mobile-plan §6).
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  const fonts = {
    'SpaceGrotesk': ['assets/fonts/SpaceGrotesk.ttf'],
    'InstrumentSans': ['assets/fonts/InstrumentSans.ttf'],
    'SpaceMono': [
      'assets/fonts/SpaceMono-Regular.ttf',
      'assets/fonts/SpaceMono-Bold.ttf',
    ],
  };
  for (final e in fonts.entries) {
    final loader = FontLoader(e.key);
    for (final path in e.value) {
      loader.addFont(
        Future.value(ByteData.sublistView(File(path).readAsBytesSync())),
      );
    }
    await loader.load();
  }
  await testMain();
}
