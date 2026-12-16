import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Fungsi perangkat yang tidak disediakan Flutter, lewat method channel di `MainActivity.kt`.
class Device {
  const Device();

  static const channel = MethodChannel('id.stashly.app/device');

  /// Nama IANA zona waktu perangkat, mis. `Asia/Makassar`. Null bila tidak tersedia.
  Future<String?> timeZone() async {
    try {
      return await channel.invokeMethod<String>('timeZone');
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  /// Membuka lembar bagikan sistem. False bila tidak tersedia.
  Future<bool> shareText(String text) async {
    try {
      await channel.invokeMethod<void>('shareText', text);
      return true;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }
}

final deviceProvider = Provider<Device>((ref) => const Device());
