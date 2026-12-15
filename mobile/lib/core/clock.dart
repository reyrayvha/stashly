import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Waktu sekarang untuk tampilan (mis. bulan berjalan di header Radar). Test meng-override
/// supaya hasilnya deterministik.
final nowProvider = Provider<DateTime>((ref) => DateTime.now());
