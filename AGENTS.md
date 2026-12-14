# Stashly — panduan agent

Aplikasi pencatat target tabungan, radar langganan, co-saving, dan family plan.
Backend Rust (Axum + SQLx + Postgres) di `backend/`, aplikasi Flutter di `mobile/`.
**Stashly hanya MENCATAT. Tidak ada fitur yang memindahkan uang sungguhan.**

## Sumber kebenaran (urutan prioritas)
1. `docs/constitution.md`: prinsip yang tidak bisa ditawar.
2. `docs/specs/NNN-*/spec.md`: perilaku (acceptance criteria ber-ID, mis. `GOAL-003`).
3. `api/openapi.yaml`: kontrak HTTP. Ubah kontrak dulu, baru kode.
4. `backend/migrations/*.sql`: skema DB. `docs/data-model.md` hanya ringkasan.
5. `docs/design/`: visual (Bauhaus). Mockup HTML acuan tampilan, bukan kode.

Kalau spec ambigu → tulis `[NEEDS CLARIFICATION: ...]` di spec dan tanya, jangan menebak.
Kalau mau menambah sesuatu yang tidak ada di spec → jangan. Usulkan dulu.

## Alur kerja per task
1. Baca `tasks.md` fitur terkait, ambil satu task (± satu PR).
2. Tulis/ubah test yang namanya memuat ID AC: `goal_021_weekly_simulation`.
3. Implementasi minimal sampai test hijau.
4. Centang task, commit dengan trailer `Refs: GOAL-021`.

## Perintah
```
# backend (dari folder backend/)
cargo fmt --check && cargo clippy -- -D warnings
cargo test                      # butuh DATABASE_URL ke Postgres lokal
sqlx migrate run
cargo run --bin export-openapi > ../api/openapi.generated.yaml

# mobile (dari folder mobile/)
flutter analyze && flutter test
dart run build_runner build -d  # generate client API & model
```

## Aturan yang sering salah
- Uang = `i64` Rupiah utuh (`BIGINT` di DB, `int64` di API). Tidak boleh `f64`/`double`/`money`.
- Pembulatan simulasi/iuran ada di `docs/glossary.md#pembulatan`. Jangan mengarang sendiri.
- Waktu disimpan `timestamptz` (UTC). Tanggal jatuh tempo = `date`. "Hari ini" dihitung di zona `users.tz` (default `Asia/Jakarta`).
- Setoran (`goal_deposits`, `vault_deposits`) append-only. Koreksi = baris baru bertipe `reversal`, bukan UPDATE/DELETE.
- Setiap query data milik user wajib difilter `user_id`/keanggotaan. Akses milik orang lain → 404, bukan 403.
- Teks UI berbahasa Indonesia. Format `Rp 1.250.000` (titik ribuan, tanpa desimal).
- Jangan pakai Material look default. Pakai widget Bauhaus di `mobile/lib/ui/` (border 2px #111, shadow keras, radius 0).

## Jangan
- Menambah crate/package baru tanpa alasan di PR. Cek dulu apakah stdlib/dep yang ada cukup.
- Microservice, message queue, GraphQL, flutter_rust_bridge, Isar, Hive. Lihat `docs/adr/`.
- Mengedit `api/openapi.yaml` tanpa mengubah spec atau test terkait.
