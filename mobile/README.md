# mobile/

Aplikasi Flutter Stashly (Android dulu). Rencana: [docs/mobile-plan.md](../docs/mobile-plan.md) (PR terpisah bila belum ter-merge); struktur: [docs/architecture.md](../docs/architecture.md#mobile-struktur).

```
flutter pub get
flutter analyze && flutter test
flutter run --flavor dev --dart-define-from-file=env/dev.json
```

- Package `id.stashly.app`, minSdk 24, target 36, flavor `dev` (`id.stashly.app.dev`) dan `prod`.
- `lib/ui/tokens.dart` memegang semua token desain; tidak ada hex atau spacing di luar berkas itu.
- `google-services.json`, keystore, dan rahasia tidak pernah di-commit (lihat `.gitignore`).
