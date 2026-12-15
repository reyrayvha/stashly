# backend/

API Rust (Axum 0.8 + SQLx 0.9 + PostgreSQL). Arsitektur: [docs/architecture.md](../docs/architecture.md).

## Menjalankan lokal
```powershell
docker compose up -d --wait db          # dari root repo: Postgres 16 di localhost:5432
Copy-Item .env.example .env              # dari folder backend/
cargo run                                # migrasi otomatis, server di http://localhost:8080/v1
curl http://localhost:8080/v1/healthz    # {"status":"ok"}
```

## Cek sebelum commit
```powershell
cargo fmt --check; cargo clippy --all-targets -- -D warnings; cargo test
cargo run -q --bin export-openapi > ../api/openapi.generated.yaml
```
Push notifikasi hanya aktif bila `GOOGLE_APPLICATION_CREDENTIALS` menunjuk ke file service account Firebase (jangan di-commit); tanpa itu server tetap jalan dengan peringatan.

`cargo run` butuh `CONTACT_EMAIL` (email kontak di halaman publik; ganti dengan milikmu sebelum rilis) dan `FIREBASE_PROJECT_ID` (ID proyek Firebase). Test memakai kunci RSA palsu di `tests/fixtures/`, bukan kunci asli.

`cargo test` butuh `DATABASE_URL` (diambil dari `.env` atau environment). Test `#[sqlx::test]` membuat database sementara sendiri per test.

## Struktur
| Path | Isi |
|---|---|
| `src/lib.rs` | `AppState`, router `/v1`, fallback 404 JSON |
| `src/account.rs` | `DELETE /me`: hapus akun satu transaksi, pindah owner brankas, anonimkan ledger (AUTH-020/021) |
| `src/auth.rs` | Verifikasi ID token Firebase (kunci Google di-cache) + extractor `CurrentUser` (AUTH-003/004) |
| `src/authz.rs` | `owned()`, `vault_role()`, `ApiPath` — milik orang lain / ID rusak → 404 (AUTH-031). Baca doc modulnya sebelum menulis handler ber-ID |
| `src/devices.rs` | `POST/DELETE /me/devices` — token FCM unik, pindah ke user yang login (AUTH-010/011) |
| `src/error.rs` | `AppError` → `{code, message, fields?}` (AUTH-030) |
| `src/money.rs` | `ceil_div`, `ceil_to`, `percent` — aturan [glossary#pembulatan](../docs/glossary.md#pembulatan) |
| `src/notify.rs` | Klien FCM HTTP v1 + loop outbox `reminders` (`SKIP LOCKED`), hapus token `UNREGISTERED` (AUTH-013). Fitur menambah renderer per `kind` di `notify::render` |
| `src/goals/` | Target tabungan: `service.rs` (simulasi, validasi; murni), `mod.rs` (`/v1/goals`, GOAL-001..005, 020..023, 031), `entries.rs` (setor/tarik/batalkan/riwayat, GOAL-010..013) |
| `src/subscriptions/` | Radar langganan: `service.rs` (ekuivalen bulanan, majukan tanggal, validasi; murni) `mod.rs` (`/v1/subscriptions`, SUB-001..005, 030), `push.rs` (isi dan keputusan kirim pengingat H-3, SUB-023/024), dan `rollover.rs` (perpanjangan/arsip otomatis tiap tick, aktif walau FCM mati, SUB-025/026) |
| `src/vaults/` | Brankas bareng: `service.rs` (validasi, kode undangan acak, gaya anggota berurutan; murni, VLT-001/023) dan `mod.rs` (`/v1/vaults`: buat, daftar, detail, gabung, kode baru, keluar, arsip, VLT-001..008/020/021). `entries.rs` (setor, batalkan setoran sendiri, ledger transparan dengan cursor, VLT-010..013). `push.rs` (outbox dan isi push setoran dan target tercapai, VLT-030/031). |
| `src/family_plans/` | Family plan: `service.rs` (validasi, iuran per slot, beban host, periode; murni, FAM-001/010/011/023) dan `mod.rs` (`/v1/family-plans`: buat, daftar, detail, ubah, hapus, tautan ke langganan Radar, sinkron harga, FAM-001..003/005/007). `members.rs` (isi, ganti nama, kosongkan slot, FAM-004..006). `payments.rs` (status bayar periode berjalan, FAM-020..024). |
| `src/dashboard.rs` | `GET /v1/dashboard`: total tabungan, pertumbuhan bulan ini, beban langganan bersih, target harian, banner H-3, pintasan target/brankas/plan (HOME-001/003/010/011/020/030..032). Hanya menyusun hasil modul lain; aturan hitung murni di `dashboard::service`. Seed acuan: `tests/fixtures/reference.sql`. |
| `src/style.rs` | Aksen warna dan bentuk ikon yang dibagi target/langganan/brankas |
| `src/pages.rs` | Halaman publik `/hapus-akun` dan `/privasi` (HTML di `src/pages/`, email dari `CONTACT_EMAIL`) untuk Google Play (AUTH-023) |
| `src/time.rs` | `today_in`, `days_left_inclusive`, `days_until`, `reminder_due_at` |
| `src/firebase_admin.rs` | Hapus user Firebase dari `pending_firebase_deletions` + retry berjeda (AUTH-022) |
| `src/health.rs` | `GET /v1/healthz` (AUTH-032) |
| `src/openapi.rs` | Daftar endpoint untuk utoipa — setiap endpoint baru wajib didaftarkan |
| `migrations/0001_init.sql` | Semua tabel MVP |
| `migrations/0003_subscription_due_day.sql` | Kolom jangkar `subscriptions.due_day` + isi data lama (SUB-028) |
| `tests/` | Test integrasi per fitur |
