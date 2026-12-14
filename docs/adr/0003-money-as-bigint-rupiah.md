# ADR-0003: Nominal uang sebagai integer Rupiah utuh

**Status:** Accepted · **Tanggal:** 14 Des 2026

## Context
Aplikasi hanya memakai IDR, dan sen tidak dipakai dalam praktik konsumen. Float menimbulkan galat pembulatan. Tipe `money` di Postgres bergantung pada locale dan tidak disarankan oleh wiki PostgreSQL.

## Decision
- **DB:** `BIGINT NOT NULL CHECK (amount >= 0)` (atau `> 0` untuk setoran).
- **Rust:** `i64`. **API:** `type: integer, format: int64`. **Dart:** `int`.
- **Pembulatan:** semua perhitungan turunan (simulasi, iuran, persentase) memakai aritmetika integer, mengikuti tabel di [glossary.md#pembulatan](../glossary.md#pembulatan).
- **Format tampilan:** hanya di klien (`Rp 1.250.000`). Server tidak pernah mengirim string berformat.

## Consequences
- **Plus:** angkanya selalu tepat dan sederhana. Batas `i64` jauh di atas kebutuhan.
- **Minus:** mata uang lain butuh migrasi kolom `currency` (di luar scope, lihat PRD non-goals).
