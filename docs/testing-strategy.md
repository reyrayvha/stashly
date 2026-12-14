# Strategi testing

Tujuannya: **setiap acceptance criterion terbukti oleh test**, dan bug uang tertangkap sebelum rilis, tanpa membangun infrastruktur test yang lebih besar dari aplikasinya.

## Piramida
```
            ▲  Manual di HP asli (checklist rilis, closed test 12+ tester)
           ▲▲  1 integration test Flutter (alur inti) + golden test per layar
         ▲▲▲▲  Test integrasi API: Axum + Postgres asli (sqlx::test) — tiap endpoint & otorisasi
     ▲▲▲▲▲▲▲▲  Unit test logika domain Rust (murni, cepat) — pembulatan, simulasi, H-3, iuran, agregasi
```

## Per area
| Area | Jenis test | Yang diuji | Target |
|---|---|---|---|
| `money.rs`, `time.rs`, `*/service.rs` | Unit (Rust) | Semua baris tabel [glossary#pembulatan](glossary.md#pembulatan), `simulate`, `advance_due_date`, `reminder_due_at`, `share_per_slot`, `host_net_cost`, batas tanggal/zona | ≥ 90% line coverage modul domain |
| Handler + SQL | Integrasi (`#[sqlx::test]`, DB baru per test) | Setiap AC yang punya endpoint: sukses, validasi 422, 404 lintas user, 409 konflik | Setiap endpoint ≥ 1 test sukses + 1 test otorisasi |
| Verifikasi token | Integrasi | Token palsu: signature salah, `aud`/`iss` salah, kedaluwarsa, tanpa header | Semua cabang AUTH-003 |
| Job pengingat | Integrasi | 2 worker paralel → tepat 1 kiriman. Notifikasi mati → `skipped`. Rollover akhir bulan | SUB-020..026, VLT-030/031 |
| Kontrak API | CI | `export-openapi` vs `api/openapi.yaml` (oasdiff: perubahan breaking gagal) | Tanpa drift |
| Widget Bauhaus (`lib/ui/`) | Widget + golden | Border, shadow, state tekan, SegmentBar (0%, 45%, 65%, 100%) | Tiap widget |
| Layar | Golden (data acuan + empty state) | Home, Goals, Radar, Co-Save, Family Plan | 2 golden/layar |
| Alur inti | `integration_test` Flutter (emulator, backend staging) | Login email → buat target → setor → Home berubah | 1 alur, dijalankan sebelum rilis |
| Format | Unit (Dart) | `Rp 1.250.000`, `1,65jt`, `16 Des`, `H-3`/`HARI INI` | Semua formatter |

## Yang sengaja TIDAK dibuat
- E2E lintas device/browser farm, load test, dan chaos test. Bebannya kecil.
- Mock database. Postgres asli lewat Docker sudah cepat dan menangkap bug SQL.
- Test untuk kode hasil generate (`lib/api/`), getter trivial, dan kode framework.
- Coverage 100% untuk handler/UI. Fokusnya pada AC, bukan persentase.

## Traceability AC → test
- **Penamaan:** nama test diawali ID AC dalam huruf kecil.
  - Rust: `fn goal_021_weekly_is_daily_times_seven()`.
  - Dart: `testWidgets('SUB-010 badge red at H-3', ...)`.
- **Satu AC boleh diuji oleh beberapa test**, dan satu test boleh menyebut beberapa ID.
- **Skrip `scripts/ac-coverage`** (± 30 baris Python/bash) yang dijalankan di CI:
  1. Ambil semua ID dari `docs/specs/*/spec.md` dengan regex `\b[A-Z]{3,4}-\d{3}\b`.
  2. Ambil semua ID yang muncul di `backend/tests`, `backend/src` (modul test), dan `mobile/test`.
  3. Cetak ID yang belum punya test. Sampai M2 hanya peringatan; mulai M3 (closed test) wajib kosong.
- **Commit:** gunakan trailer `Refs: GOAL-021, GOAL-020`.

## Data uji
- `backend/tests/fixtures/reference.sql` berisi data acuan dari [005 design](specs/005-home-dashboard/design.md) (Raka, Laptop Baru, Netflix 4/4, dst.). Dipakai oleh test integrasi dan sebagai data golden test mobile (diekspor ke JSON).
- **Waktu:** semua logika menerima `today`/`now` sebagai parameter, sehingga test tidak pernah bergantung pada jam sistem.

## Contoh kasus uji (awal)
| ID | Given | When | Then |
|---|---|---|---|
| GOAL-020 | target 12.000.000, saved 7.800.000, 170 hari | simulate | daily 25.000 |
| GOAL-011 | saved 100.000 | tarik 150.000 | 422 `INSUFFICIENT_SAVED`, saldo tetap |
| SUB-020 | tz Asia/Jakarta, tagih 16 Des 2026 | create | reminder `due_at` = 2026-12-13T02:00:00Z |
| SUB-025 | tagih 31 Jan, monthly, auto_renew | rollover 1 Feb | next_due_date 28 Feb |
| VLT-011 | setoran milik Nadia | Raka reverse | 403 `NOT_ENTRY_OWNER` |
| VLT-008 | Siti bukan anggota | GET vault | 404 |
| FAM-010 | harga 86.900, 6 slot | hitung | 14.500 |
| HOME-010 | data acuan | GET /dashboard | monthly_net_burn 143.400 |
| AUTH-020 | Raka owner brankas dengan Nadia | DELETE /me | Nadia jadi owner, ledger Raka tampil "Anggota terhapus", total tetap |

## Checklist manual sebelum rilis (HP asli Android 13+ dan Android 15/16)
- [ ] Izin notifikasi diminta saat menambah langganan pertama, bukan saat app dibuka.
- [ ] Push H-3 diterima saat app ditutup penuh. Mengetuknya membuka Radar.
- [ ] Hapus akun berhasil, dan login ulang memulai akun kosong.
- [ ] Teks tidak terpotong pada font size sistem 130%.
- [ ] Mode gelap sistem tidak merusak tampilan (app tetap tema terang).
