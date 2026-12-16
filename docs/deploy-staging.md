# Deploy staging (T000-46)

Dikerjakan pemilik proyek karena butuh akun Fly.io (berbayar) dan kunci Firebase. Konfigurasi: [`backend/fly.toml`](../backend/fly.toml) dan [`backend/Dockerfile`](../backend/Dockerfile).

Prasyarat: `flyctl` terpasang, `fly auth login` sudah jalan, dan service account dev dari [firebase-setup.md](firebase-setup.md#2-service-account-untuk-backend-push-fcm).

Dari folder `backend/` (PowerShell):

1. Buat app dan Postgres di Singapura:
   ```powershell
   fly apps create stashly-staging
   fly postgres create --name stashly-staging-db --region sin
   fly postgres attach stashly-staging-db --app stashly-staging
   ```
   `attach` mengisi secret `DATABASE_URL`. Nama app bersifat global; bila sudah dipakai orang, ganti di `fly.toml` dan `mobile/env/staging.json`.
2. Isi secret:
   ```powershell
   $sa = [Convert]::ToBase64String([IO.File]::ReadAllBytes("C:/secrets/stashly-dev-sa.json"))
   fly secrets set --app stashly-staging "FIREBASE_SA_B64=$sa" "CONTACT_EMAIL=<email kontak>"
   ```
3. Deploy satu mesin, lalu cek:
   ```powershell
   fly deploy --ha=false
   curl https://stashly-staging.fly.dev/v1/healthz   # {"status":"ok"}
   ```
   Migrasi berjalan otomatis saat server menyala. Di log harus ada `loop notifikasi ... aktif`.
4. Pasang di HP asli:
   ```powershell
   cd ../mobile
   flutter run --release --flavor dev --dart-define-from-file=env/staging.json
   ```
   T000-46 selesai bila login berhasil dan Profil menampilkan nama. Lanjutkan dengan [checklist manual](testing-strategy.md#checklist-manual-sebelum-rilis-hp-asli-android-13-dan-android-1516).

## Kunci rilis Android
Buat keystore di luar repo, lalu `mobile/android/key.properties` (tidak ikut git):
```
storeFile=C:/secrets/stashly-upload.jks
storePassword=...
keyAlias=upload
keyPassword=...
```
Tanpa file ini, build rilis ditandatangani kunci debug dan ditolak Play Store.
