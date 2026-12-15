# Langkah Firebase untuk Stashly (dikerjakan pemilik proyek)

Semua langkah di sini butuh akun Google kamu, jadi tidak bisa dikerjakan agen. Setelah selesai, kabari agen untuk mengerjakan T000-43 (login), T000-44 (FCM), dan T002-12 (deep-link push).

Jangan pernah commit: `google-services.json`, service account JSON, keystore, `backend/.env`. Semuanya sudah di `.gitignore`; cek dengan `git status` sebelum commit.

## 1. Proyek dev
1. Buka https://console.firebase.google.com → **Add project** → nama `stashly-dev` (ID proyek dicatat; di `backend/.env.example` dipakai `stashly-dev`, ganti bila ID berbeda). Google Analytics boleh dimatikan.
2. **Build → Authentication → Get started** → tab **Sign-in method**: aktifkan **Google** (isi email dukungan) dan **Email/Password**.
3. **Project settings → Your apps → Add app → Android**: package name `id.stashly.app.dev`, nickname `Stashly Dev`.
4. Tambahkan **SHA-1** dan **SHA-256** keystore debug (Google Sign-In gagal tanpa ini). Ambil dari folder `mobile/android`:
   ```powershell
   ./gradlew signingReport
   ```
   Salin SHA-1 dan SHA-256 dari varian `devDebug` ke Firebase (app Android → Add fingerprint).
5. Unduh `google-services.json` → simpan di `mobile/android/app/src/dev/google-services.json` (folder `dev` dibuat sendiri).
6. **Build → Cloud Messaging**: pastikan **Firebase Cloud Messaging API (V1)** aktif.

## 2. Service account untuk backend (push FCM)
1. **Project settings → Service accounts → Generate new private key** → simpan di luar repo, mis. `C:/secrets/stashly-dev-sa.json`.
2. Di `backend/.env` (tidak ikut git):
   ```
   FIREBASE_PROJECT_ID=<ID proyek dev>
   GOOGLE_APPLICATION_CREDENTIALS=C:/secrets/stashly-dev-sa.json
   ```
   Backend hanya memverifikasi ID token dan mengirim FCM; tanpa variabel kedua push nonaktif (aman untuk lokal).

## 3. Proyek prod (nanti, sebelum rilis)
Ulangi langkah 1-2 dengan proyek terpisah (`stashly-prod`), package `id.stashly.app`, fingerprint **keystore rilis dan Play App Signing** (Play Console → App integrity), dan simpan `google-services.json` di `mobile/android/app/src/prod/`. Jangan memakai satu proyek untuk dev dan prod.

## 4. Yang dibutuhkan agen setelah ini
- Konfirmasi `google-services.json` dev sudah ada di tempatnya (agen tidak membaca isinya).
- **ID proyek Firebase dev** (bukan rahasia).
- Keputusan **K1**: Google Sign-In lewat `signInWithProvider` (tanpa paket tambahan, default usulan) atau `google_sign_in` (pemilih akun native, paket baru).
- Izin menambah paket: `firebase_core`, `firebase_auth`, `firebase_messaging` (sudah disebut ADR-0002/0004), dan plugin Gradle `com.google.gms.google-services`.

## 5. Uji di HP/emulator
```powershell
cd mobile
flutter run --flavor dev --dart-define-from-file=env/dev.json
```
Emulator memakai backend lokal di `http://10.0.2.2:8080/v1`; jalankan backend dengan `cargo run` dari `backend/` (Postgres lokal aktif).
