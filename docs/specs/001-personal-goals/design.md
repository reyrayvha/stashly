# 001 — Design

## Endpoint (tag `goals`)
| Method | Path | AC |
|---|---|---|
| GET | `/goals` | GOAL-003 |
| POST | `/goals` | GOAL-001, GOAL-002 |
| GET | `/goals/{goal_id}` | GOAL-003 |
| PATCH | `/goals/{goal_id}` | GOAL-004 |
| POST | `/goals/{goal_id}/archive` | GOAL-005 |
| GET | `/goals/{goal_id}/entries?cursor=` | GOAL-013 |
| POST | `/goals/{goal_id}/entries` | GOAL-010, GOAL-011 |
| POST | `/goals/{goal_id}/entries/{entry_id}/reverse` | GOAL-012 |

Simulasi dihitung **di server** (`goals::service::simulate`) dan dikirim di setiap objek `Goal`, supaya logika uang ada di satu tempat. Klien hanya memilih menampilkan `daily` atau `weekly`.

## Logika (unit test murni di `goals/service.rs`)
```rust
fn simulate(target: i64, saved: i64, today: NaiveDate, target_date: NaiveDate) -> Simulation
// remaining = max(0, target - saved)
// days_left = (target_date - today).num_days() + 1   // inklusif hari ini
// reached if remaining == 0; overdue if target_date < today; else daily/weekly
```
**Kasus uji wajib:**
- 4.200.000 / 170 hari → harian 25.000, mingguan 175.000.
- 6.600.000 / 132 hari → harian 50.000, mingguan 350.000.
- remaining = 0 → reached.
- target_date = hari ini → `days_left` 1.
- target_date kemarin → overdue.

## Saldo
`saved = Σ deposit − Σ withdrawal − Σ(efek reversal)`, dihitung dengan satu query agregat per target. Untuk daftar target, pakai satu query `GROUP BY` (hindari N+1). Validasi penarikan dan setoran dijalankan dalam transaksi dengan `SELECT … FOR UPDATE` pada baris goal.

## Layar ([goals.html](../../design/mockups/goals.html))
| Elemen | Data |
|---|---|
| Badge `2 AKTIF` | `count(goals)` — GOAL-006 |
| Modul AUTO-SIMULASI + toggle HARIAN/MINGGUAN + pemilih target | `goal.simulation` — GOAL-020..025 |
| Kartu target: ikon aksen, nama, "Target: Rp … • N hari lagi", badge %, saved, "Kurang Rp …", bar 10 segmen, pill nominal, tombol + Setor | GOAL-030, GOAL-031 |
| Tombol `+` merah di nav | Buka form Target Baru (**belum ada desain**) |
| + Setor | Bottom sheet Setor/Tarik (**belum ada desain**) |
| Ketuk kartu | Detail target + riwayat entri (**belum ada desain**) |

## Edge case
- Mengubah nominal target sehingga ≤ saved: diizinkan, dan statusnya langsung `reached`.
- Target diarsipkan: endpoint entri membalas `409 GOAL_ARCHIVED`.
- Zona waktu: "hari ini" selalu memakai `users.tz`, bukan zona server.
