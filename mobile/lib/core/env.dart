/// Konfigurasi lingkungan dari `--dart-define-from-file=env/<flavor>.json` (tanpa rahasia).
abstract final class Env {
  static const apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue:
        'http://10.0.2.2:8080/v1', // emulator Android → localhost host
  );
}
