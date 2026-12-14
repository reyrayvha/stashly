# 002 — Design

## Endpoint (tag `subscriptions`)
| Method | Path | AC |
|---|---|---|
| GET | `/subscriptions` → `{items, monthly_gross, active_count}` | SUB-003, SUB-030 |
| POST | `/subscriptions` | SUB-001, SUB-002, SUB-020 |
| PATCH | `/subscriptions/{subscription_id}` | SUB-004, SUB-020 |
| POST | `/subscriptions/{subscription_id}/archive` | SUB-005 |

## Penjadwalan (src/subscriptions/service.rs + src/notify/)
- `reminder_due_at(next_due_date, tz) -> DateTime<Utc>` = `(next_due_date - 3d) 09:00 tz`, dikonversi ke UTC. Bila hasilnya < now dan `next_due_date ≥ today`, nilainya diganti `now` (SUB-021).
- Saat create/update dalam satu transaksi:
  - `DELETE FROM reminders WHERE kind='subscription_due' AND ref_id=$1 AND sent_at IS NULL`
  - lalu `INSERT … ON CONFLICT DO NOTHING`.
- Payload push dirender saat dikirim (bukan saat dijadwalkan), supaya perubahan nama atau nominal ikut terkirim.
- Job harian (SUB-025/026) berjalan di loop yang sama. Setiap tick, ia memproses langganan dengan `next_due_date < today(tz)` (query per batch).

**Kasus uji wajib `advance_due_date`:**
- 31 Jan + 1 bulan → 28/29 Feb.
- 29 Feb + 1 tahun → 28 Feb.
- 16 Des + 1 bulan → 16 Jan tahun berikutnya.
- Jangkar 31: 31 Jan → 28 Feb → 31 Mar → 30 Apr → 31 Mei (SUB-028).
- Jangkar 29 tahunan: 29 Feb → 28 Feb ×3 → 29 Feb tahun kabisat berikutnya (SUB-028).

## Hari tagih jangkar (SUB-028)
- Kolom internal `subscriptions.due_day smallint NOT NULL CHECK (1..31)` (migrasi `0003`). Tidak muncul di API: klien tetap hanya mengirim/menerima `next_due_date`.
- `advance_due_date(due, cycle, anchor_day)`: bulan/tahun dari `due` + 1 siklus, hari = `min(anchor_day, hari terakhir bulan itu)`. `roll_forward` memanggilnya berulang, jadi satu lompatan setelah server mati berbulan-bulan sama dengan memajukan satu per satu.
- Kapan jangkar berubah:
  - **Create:** `due_day = day(next_due_date)`.
  - **PATCH `next_due_date` ke tanggal yang berbeda:** `due_day = day(tanggal baru)`. Pengguna yang memilih 28 Feb berarti jangkar 28.
  - **PATCH yang mengirim ulang tanggal yang sama** (form edit mengirim semua field) atau hanya field lain, termasuk `cycle`: jangkar tidak berubah. Ini sejalan dengan aturan jadwal ulang pengingat yang juga hanya terjadi bila tanggal berubah.
  - **Rollover (SUB-025):** jangkar tidak berubah.
- Data lama: migrasi mengisi `due_day` dari `EXTRACT(day FROM next_due_date)`. Langganan yang sudah terlanjur terpotong ke 28 Feb sebelum migrasi mendapat jangkar 28; pengguna bisa memperbaikinya dengan mengubah tanggal tagih.

## Layar ([radar.html](../../design/mockups/radar.html))
| Elemen | Data |
|---|---|
| Header biru: `RADAR LANGGANAN / BLN`, `4 AKTIF`, `Rp 340.900` | `monthly_gross`, `active_count` — SUB-030, SUB-031 |
| Tombol `FAMILY PLAN →` | Navigasi ke Family Plan |
| Tabel LAYANAN / TAGIHAN / RADAR | `items[]` — SUB-010..012 |
| Ikon link ke plan di baris yang terhubung | `family_plan_id` — SUB-032 |
| Tombol `+` merah | Form Tambah Langganan (**belum ada desain**) |
| Ketuk baris | Edit/arsip langganan (**belum ada desain**) |

## Edge case
- Perubahan zona waktu pengguna: semua pengingat yang belum terkirim dijadwalkan ulang (dipicu `PATCH /me` dengan `tz`).
- Langganan dibuat dengan tanggal tagih hari ini: tidak ada pengingat H-3. Pengingat langsung dikirim (SUB-021) dan badge menampilkan `HARI INI`.
