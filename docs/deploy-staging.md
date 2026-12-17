# Deploy staging (T000-46)

Staging memakai paket gratis: backend di [Render](https://render.com), Postgres di [Neon](https://neon.com), keduanya di Singapura. Konfigurasi: [`render.yaml`](../render.yaml) dan [`backend/Dockerfile`](../backend/Dockerfile). Akun dan rahasia diisi pemilik proyek langsung di dashboard, jangan di repo atau chat.

## Batas paket gratis
- Server tidur setelah 15 menit tanpa permintaan dan butuh sekitar 1 menit untuk bangun. Aplikasi menyerah lebih dulu ("Koneksi terlalu lama"), jadi buka `/v1/healthz` di browser sebelum tes.
- Pengingat tidak terkirim selama server tidur; yang tertunda dikirim saat bangun.
- Jangan pasang pinger 24 jam. Selama server menyala database ikut menyala, dan jatah Neon (100 CU-jam/bulan) habis sebelum akhir bulan.

## Langkah
Prasyarat: `render.yaml` sudah ada di `main`, dan service account dev dari [firebase-setup.md](firebase-setup.md#2-service-account-untuk-backend-push-fcm).

1. **Neon:** buat proyek `stashly-staging`, region AWS Asia Pacific (Singapore). Di **Connect**, matikan **Connection pooling**, lalu salin connection string. Koneksi langsung wajib karena migrasi memakai advisory lock.
2. **Render:** **New > Blueprint**, hubungkan repo ini, lalu isi:
   - `DATABASE_URL`: connection string dari Neon
   - `CONTACT_EMAIL`: email kontak, tampil publik di `/privasi` dan `/hapus-akun`

   Pastikan paketnya **Free** sebelum menekan **Deploy Blueprint**.
3. **Kunci Firebase:** setelah deploy pertama berhasil, buka **Environment** di service `stashly-staging`:
   - **Secret Files**: nama `firebase.json`, isi dari file service account dev
   - **Environment Variables**: `GOOGLE_APPLICATION_CREDENTIALS` = `/etc/secrets/firebase.json`

   Simpan dan deploy ulang. Di log harus ada `loop notifikasi ... aktif`.
4. **Cek:**
   ```powershell
   curl.exe https://stashly-staging.onrender.com/v1/healthz   # {"status":"ok"}
   ```
   Bila Render memberi alamat lain, sesuaikan `mobile/env/staging.json`. Migrasi berjalan otomatis saat server menyala.
5. **Pasang di HP asli**, dari folder `mobile/`:
   ```powershell
   flutter run --release --flavor dev --dart-define-from-file=env/staging.json
   ```
   T000-46 selesai bila login berhasil dan Profil menampilkan nama. Lanjutkan dengan [checklist manual](testing-strategy.md#checklist-manual-sebelum-rilis-hp-asli-android-13-dan-android-1516).

## Alternatif berbayar: Fly.io
Untuk beta dan rilis, saat server harus selalu menyala. Konfigurasi: [`backend/fly.toml`](../backend/fly.toml). Belum pernah dijalankan; sesudahnya ubah `API_BASE_URL` di `mobile/env/staging.json`.

Prasyarat: `flyctl` terpasang, `fly auth login` sudah jalan, dan service account dev dari [firebase-setup.md](firebase-setup.md#2-service-account-untuk-backend-push-fcm).

Dari folder `backend/` (PowerShell):

1. Buat app dan Postgres di Singapura:
   ```powershell
   fly apps create stashly-staging
   fly postgres create --name stashly-staging-db --region sin
   fly postgres attach stashly-staging-db --app stashly-staging
   ```
   `attach` mengisi secret `DATABASE_URL`. Nama app bersifat global; bila sudah dipakai orang, ganti di `fly.toml`.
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

## Kunci rilis Android
Buat keystore di luar repo, lalu `mobile/android/key.properties` (tidak ikut git):
```
storeFile=C:/secrets/stashly-upload.jks
storePassword=...
keyAlias=upload
keyPassword=...
```
Tanpa file ini, build rilis ditandatangani kunci debug dan ditolak Play Store.
