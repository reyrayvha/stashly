# Arsitektur

## Gambaran besar
```mermaid
flowchart LR
  subgraph Phone["HP (Flutter)"]
    UI[Layar Bauhaus] --> State[Riverpod]
    State --> Api[Client API hasil generate<br/>Dio + swagger_parser]
    State --> Cache[(drift: cache baca)]
    FA[Firebase Auth SDK] --> Api
    FM[firebase_messaging] --> UI
  end
  Api -- "HTTPS + Bearer ID token" --> Axum
  subgraph Server["Fly.io sin / VPS (satu binary Rust)"]
    Axum[Axum router] --> Mods[Modul domain]
    Mods --> DB[(PostgreSQL)]
    Job[Loop Tokio 60 dtk] --> DB
    Job --> FCM
  end
  Axum -. "verifikasi token (public key di-cache)" .-> Google[Google securetoken JWKs]
  FCM[FCM HTTP v1] --> FM
```

## Backend: struktur modul
```
backend/
├─ Cargo.toml
├─ migrations/             # 0001_init.sql, ...  (sqlx migrate)
├─ src/
│  ├─ main.rs              # config, pool, router, spawn job loop
│  ├─ config.rs            # env vars
│  ├─ error.rs             # AppError → JSON {code, message} + status
│  ├─ auth.rs              # extractor CurrentUser (verifikasi Firebase)
│  ├─ money.rs             # ceil_div, ceil_to, aturan pembulatan (unit-tested)
│  ├─ time.rs              # today_in(tz), days_left, due_at untuk H-3
│  ├─ goals/               # mod.rs (routes), service.rs (logika), repo.rs (SQL)
│  ├─ subscriptions/
│  ├─ vaults/
│  ├─ family_plans/
│  ├─ dashboard/
│  ├─ me/                  # profil, devices, hapus akun
│  ├─ notify/              # job loop + klien FCM (reqwest + gcp_auth)
│  └─ bin/export_openapi.rs
└─ tests/                  # integrasi per fitur: goals.rs, vaults.rs, ...
```

**Aturan lapisan:**
- `routes` hanya parsing/validasi dan memanggil `service`.
- `service` berisi logika murni (sebisa mungkin tanpa I/O, supaya mudah di-unit test).
- `repo` berisi SQL `sqlx::query_as!`.
- Tidak ada trait/abstraksi repository generik. Fungsi biasa sudah cukup.

## Alur request
1. Aplikasi mengambil ID token dari Firebase SDK (refresh otomatis), lalu mengirim `Authorization: Bearer …`.
2. Extractor `CurrentUser` memverifikasi token dan meng-upsert `users`, lalu menyuntikkan `user_id`.
3. Handler memvalidasi input, lalu `service` menjalankan logika dan `repo` menjalankan query yang **selalu** difilter oleh `user_id`/keanggotaan.
4. Error dikembalikan dalam bentuk seragam `{"code":"GOAL_NOT_FOUND","message":"..."}`. Kode error didaftarkan di openapi.yaml.

## Alur pengingat H-3
1. Saat langganan dibuat, diubah, atau digeser: hapus reminder lama yang belum terkirim, lalu sisipkan `subscription_due` dengan `due_at = (next_due_date − 3 hari) 09:00 tz` dikonversi ke UTC.
2. Loop job tiap 60 detik:
   - `SKIP LOCKED` mengambil maksimal 100 baris.
   - Kirim FCM ke semua device milik user (bila `notify_enabled`).
   - Isi `sent_at`, atau tambah `attempts`.
3. Sekali sehari (≈ 00:10 WIB), langganan `auto_renew` yang tanggal tagihnya sudah lewat digeser satu siklus, dan reminder baru dijadwalkan.
4. Setoran brankas langsung menyisipkan reminder `vault_deposit` (`due_at = now()`) untuk anggota lain.

## Mobile: struktur
```
mobile/lib/
├─ main.dart, app.dart       # ProviderScope, GoRouter, tema Bauhaus
├─ api/                      # HASIL GENERATE — jangan diedit
├─ ui/                       # widget design system: BauCard, BauButton, SegmentBar, BauBadge, RupiahText, ikon SVG
├─ features/
│  ├─ auth/  home/  goals/  radar/  co_save/  family_plan/  settings/
│  │   └─ <fitur>_screen.dart, <fitur>_providers.dart, widgets/
└─ core/                     # format rupiah/tanggal, error mapping, push setup
```
- Semua penulisan memanggil API, lalu meng-*invalidate* provider terkait. Tidak ada optimistic update di MVP.
- `drift` hanya menyimpan respons terakhir per layar, supaya layar langsung tampil saat dibuka lalu diperbarui di latar.

## Lingkungan & konfigurasi
| Env var | Contoh | Catatan |
|---|---|---|
| `DATABASE_URL` | postgres://… | |
| `FIREBASE_PROJECT_ID` | stashly-prod | Untuk `aud`/`iss` |
| `GOOGLE_APPLICATION_CREDENTIALS` | /secrets/sa.json | Service account FCM + hapus user |
| `JOB_INTERVAL_SECS` | 60 | |
| `RUST_LOG` | info | |

Lingkungan: `local` (Postgres Docker, proyek Firebase dev), `staging` (Render + Neon, paket gratis), dan `prod`.

## CI (GitHub Actions, satu workflow)
- **backend:** `fmt --check`, `clippy -D warnings`, `cargo test` (service Postgres), ekspor OpenAPI → `oasdiff breaking` vs `api/openapi.yaml`.
- **mobile:** `flutter analyze`, `flutter test`.
- **spec:** `scripts/ac-coverage` mendaftar ID AC yang belum punya test (peringatan dulu, wajib lulus sebelum M3).
