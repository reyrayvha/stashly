# 005 — Design

## Endpoint (tag `dashboard`)
`GET /dashboard` → `Dashboard` (lihat openapi). Endpoint ini memakai ulang fungsi service modul lain (`goals::service`, `subscriptions::service`, `family_plans::service`, `vaults::service`) **tanpa** logika baru. Query per pengguna dan terindeks, tanpa N+1 (sekitar 9 query; dipadatkan hanya bila load test menunjukkan p95 HOME-040 terlampaui).

## Contoh data acuan (harus cocok dengan mockup)
| Sumber | Nilai |
|---|---|
| Laptop Baru: saved 7.800.000 / 12.000.000, 170 hari | daily 25.000 |
| Dana Darurat: saved 5.400.000 / 12.000.000, 132 hari | daily 50.000 |
| Kontribusi Raka di "Liburan Bareng Bali" | 1.650.000 |
| **total_savings** | **14.850.000** |
| Spotify Family 86.900 (plan 6 slot, terisi 5) | host_net 28.900 |
| Netflix 186.000 (plan 4 slot, terisi 4) | host_net 46.500 |
| Google One 43.000, iCloud+ 25.000 | 68.000 |
| monthly_gross (Radar) | 340.900 |
| **monthly_net_burn** | **143.400** |
| **daily_target** | **75.000** |

Contoh ini dijadikan satu test integrasi (`home_040_reference_dataset`) yang memakai seed di `backend/tests/fixtures/reference.sql`. Seed yang sama dipakai untuk golden test mobile.

## Pertumbuhan bulan ini (HOME-003)
`total_awal_bulan` = total_savings yang dihitung hanya dari entri dengan `occurred_at < awal bulan (tz)`, untuk target/brankas yang sekarang aktif. Ini sengaja disederhanakan: target yang diarsipkan bulan ini tidak ikut dihitung.

## Layar ([home.html](../../design/mockups/home.html))
Urutan kartu: Ringkasan (hero + strip hitam) → Banner H-3 → Target Pribadi → Brankas Bareng (kartu co-save + pintasan Family Plan). Tombol `+` merah di Home membuka *quick action sheet*: Setor ke target, Tambah langganan, Setor ke brankas (**belum ada desain**).
