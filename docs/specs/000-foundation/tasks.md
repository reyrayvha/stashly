# 000 — Tasks

Satu baris ≈ satu PR. Centang saat merge. Sebut ID AC di nama test dan di trailer commit.

## Setup
- [x] T000-01 Repo: `git init`, `.gitignore` (Rust, Flutter, `.env`, `*.json` service account), dan workflow CI kosong yang lulus.
- [x] T000-02 `backend/`: `cargo new`, dependensi inti (axum 0.8, tokio, sqlx 0.9, serde, utoipa 6, uuid v7, chrono-tz, tracing); jsonwebtoken, reqwest, gcp_auth ditambahkan di T000-10/T000-21 saat dipakai, `config.rs`, `error.rs` — AUTH-030
- [x] T000-03 Docker compose Postgres 16 lokal + `migrations/0001_init.sql` (semua tabel data-model)
- [x] T000-04 `money.rs` + `time.rs` dengan unit test untuk tabel pembulatan di glossary (dipakai fitur 001–005)
- [x] T000-05 `/healthz` + bin `export-openapi` + CI — AUTH-032
- [ ] T000-06 Aktifkan `oasdiff breaking` di CI setelah endpoint fitur pertama ada (sekarang kode baru punya `/healthz`, jadi diff pasti dianggap breaking)

## Auth & profil
- [ ] T000-10 Extractor `CurrentUser` + verifikasi token + test token palsu (signature, aud, iss, exp) — AUTH-003, AUTH-004
- [ ] T000-11 `GET/PATCH /me` — AUTH-006
- [ ] T000-12 Helper otorisasi 404 untuk resource asing (dipakai semua modul) — AUTH-031

## Perangkat & push
- [ ] T000-20 `POST/DELETE /me/devices` — AUTH-010, AUTH-011
- [ ] T000-21 `notify/`: klien FCM (gcp_auth + reqwest) + loop job `SKIP LOCKED` + hapus token UNREGISTERED — AUTH-013 (dipakai SUB-020, VLT-030)

## Hapus akun
- [ ] T000-30 `DELETE /me` transaksi + pemindahan owner + anonimisasi ledger — AUTH-020, AUTH-021
- [ ] T000-31 Panggilan Firebase delete + retry — AUTH-022
- [ ] T000-32 Halaman statis `/hapus-akun` dan `/privasi` (disajikan Axum) — AUTH-023

## Mobile
- [ ] T000-40 `flutter create` (package `id.stashly.app`), minSdk 24, target 36, font (Space Grotesk, Instrument Sans, Space Mono), tema & token warna
- [ ] T000-41 Pustaka widget Bauhaus di `lib/ui/` + golden test: BauCard, BauButton (tekan = translate ke shadow), BauBadge, SegmentBar, RupiahText, BottomNav, ikon SVG
- [ ] T000-42 swagger_parser + build_runner → `lib/api/`, interceptor Dio untuk ID token
- [ ] T000-43 Layar login (Google, email) + router guard — AUTH-001, AUTH-002, AUTH-005
- [ ] T000-44 Firebase Messaging: daftar token, izin kontekstual — AUTH-010, AUTH-012
- [ ] T000-45 Layar Profil & Pengaturan: ubah nama, saklar notifikasi, keluar, hapus akun — AUTH-006, AUTH-007, AUTH-011, AUTH-020
- [ ] T000-46 Deploy staging Fly.io `sin` + Postgres; HP asli bisa login dan `/me` tampil
