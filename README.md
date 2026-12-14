# Stashly

Pencatat target tabungan, radar langganan digital (pengingat H-3), tabungan bareng (co-saving), dan pengelola family plan. Dibuat untuk mahasiswa dan pekerja muda Indonesia.

> Status: **fase spesifikasi**. Kode belum dibuat. Mulai dari [`docs/specs/000-foundation/tasks.md`](docs/specs/000-foundation/tasks.md).

## Peta dokumen
| Dokumen | Isi |
|---|---|
| [AGENTS.md](AGENTS.md) | Panduan singkat untuk AI coding agent (dan manusia) |
| [docs/prd.md](docs/prd.md) | PRD: masalah, scope MVP, non-goals, rilis |
| [docs/constitution.md](docs/constitution.md) | 15 prinsip yang tidak bisa ditawar |
| [docs/glossary.md](docs/glossary.md) | Istilah, format, aturan pembulatan |
| [docs/architecture.md](docs/architecture.md) | Komponen, modul, alur pengingat, deploy |
| [docs/data-model.md](docs/data-model.md) | Tabel & relasi |
| [docs/testing-strategy.md](docs/testing-strategy.md) | Strategi test & traceability |
| [docs/mobile-plan.md](docs/mobile-plan.md) | Rencana frontend mobile: arsitektur, komponen, layar, fase |
| [docs/adr/](docs/adr/) | Keputusan arsitektur (tech stack, auth, uang, pengingat) |
| [docs/specs/](docs/specs/) | Spec per fitur: `spec.md` (apa/kenapa), `design.md` (bagaimana), `tasks.md` (langkah) |
| [docs/design/](docs/design/) | Design system Bauhaus, review desain, inventaris layar, mockup HTML |
| [api/openapi.yaml](api/openapi.yaml) | Kontrak API v0 |
| [reports/](reports/) | Laporan riset tech stack |

## Struktur repo
```
backend/   Rust (Axum + SQLx)        — belum di-scaffold
mobile/    Flutter                   — belum di-scaffold
api/       openapi.yaml (kontrak)
docs/      PRD, spec, ADR, desain
```

## Alur spec-driven (ringkas)
1. Fitur baru/berubah → ubah `spec.md` (AC ber-ID, format EARS).
2. Ubah `design.md` + `api/openapi.yaml` bila perlu.
3. Pecah jadi `tasks.md` (1 task ≈ 1 PR).
4. Kerjakan task: test dengan ID AC → kode → commit `Refs: <ID>`.

Bug kecil tidak perlu spec baru. Cukup test + perbaikan.

## Prasyarat development
- Rust stable (sudah terpasang), PostgreSQL 16+ (lokal atau Docker), sqlx-cli.
- Flutter 3.50+ (**belum terpasang** di mesin ini), Android Studio / SDK 36.
- Proyek Firebase (Auth + Cloud Messaging) dan file service account untuk backend.
