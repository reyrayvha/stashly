import 'dart:async';

import 'package:flutter/widgets.dart';

import 'bau_banner.dart';
import 'tokens.dart';

/// Umpan balik singkat setelah aksi. Hilang sendiri setelah [duration] (default 4 dtk).
/// Memakai [Overlay] terdekat; satu toast pada satu waktu (yang lama diganti).
OverlayEntry? _current;
Timer? _timer;

void showBauToast(
  BuildContext context,
  String message, {
  bool error = false,
  Duration duration = const Duration(seconds: 4),
}) {
  _timer?.cancel();
  _current?.remove();
  final overlay = Overlay.of(context);
  final entry = OverlayEntry(
    builder: (_) => Positioned(
      left: BauSpace.pageMargin,
      right: BauSpace.pageMargin,
      bottom: 96,
      // Overlay berada di luar Scaffold; tanpa ini teks memakai gaya cadangan bergaris bawah ganda.
      child: DefaultTextStyle(
        style: const TextStyle(decoration: TextDecoration.none),
        child: BauBanner(
          message,
          tone: error ? BauBannerTone.error : BauBannerTone.success,
        ),
      ),
    ),
  );
  _current = entry;
  overlay.insert(entry);
  _timer = Timer(duration, () {
    if (_current == entry) {
      entry.remove();
      _current = null;
    }
  });
}
