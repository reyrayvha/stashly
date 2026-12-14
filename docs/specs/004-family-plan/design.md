# 004 — Design

## Endpoint (tag `family-plans`)
| Method | Path | AC |
|---|---|---|
| GET | `/family-plans` | FAM-012, FAM-020, FAM-024 |
| POST | `/family-plans` | FAM-001, FAM-002 |
| GET | `/family-plans/{plan_id}` | FAM-010..012, FAM-020 |
| PATCH | `/family-plans/{plan_id}` | FAM-002, FAM-005 |
| DELETE | `/family-plans/{plan_id}` | FAM-007 |
| POST | `/family-plans/{plan_id}/members` | FAM-004, FAM-005 |
| PATCH | `/family-plans/{plan_id}/members/{member_id}` | FAM-006 |
| DELETE | `/family-plans/{plan_id}/members/{member_id}` | FAM-006 |
| PUT | `/family-plans/{plan_id}/members/{member_id}/payments/{period}` `{status}` | FAM-021, FAM-022 |

`period` harus sama dengan periode berjalan di zona host. Periode lain ditolak dengan `422`. Klien mengirim status tujuan (`PUT`, idempoten), bukan perintah "toggle".

## Kasus uji wajib (unit)
| Harga | Slot | Terisi | share | host_net |
|---|---|---|---|---|
| 186.000 | 4 | 4 | 46.500 | 46.500 |
| 86.900 | 6 | 5 | 14.500 | 28.900 |
| 100.000 | 3 | 1 | 33.400 | 100.000 |
| 50.000 | 2 | 2 | 25.000 | 25.000 |

## Layar ([family-plan.html](../../design/mockups/family-plan.html))
| Elemen | Data |
|---|---|
| Header hitam/biru: nama, `Rp … / bln → Rp … / org`, `n/m SLOTS` | FAM-012 |
| Grid slot berwarna | FAM-025 |
| Baris anggota: avatar, nama, iuran, tombol LUNAS/BELUM | FAM-020..022 |
| Baris "N Slot Kosong" + `+ Isi Slot` | FAM-004 (sebelumnya `+ Undang`, diganti karena tidak ada undangan sungguhan) |
| Badge `DES 2026` di header | periode berjalan |
| Tombol `+` merah | Buat plan baru (**belum ada desain**) |

## Edge case
- Host mengganti `display_name`: nama di slot host ikut berubah (dibaca dari `users`, tidak disalin).
- Plan terhubung ke langganan yang kemudian diarsipkan: tautan dilepas (`subscription_id = NULL`) dan plan tetap ada.
