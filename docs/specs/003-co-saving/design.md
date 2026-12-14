# 003 — Design

## Endpoint (tag `vaults`)
| Method | Path | AC |
|---|---|---|
| GET | `/vaults` | ringkasan untuk Home & daftar |
| POST | `/vaults` | VLT-001 |
| POST | `/vaults/join` `{invite_code}` | VLT-002, VLT-003 |
| GET | `/vaults/{vault_id}` → detail + members + contributions | VLT-008, VLT-020..023 |
| POST | `/vaults/{vault_id}/invite-code` | VLT-005 |
| POST | `/vaults/{vault_id}/leave` | VLT-006 |
| POST | `/vaults/{vault_id}/archive` | VLT-007 |
| GET | `/vaults/{vault_id}/entries?cursor=` | VLT-012 |
| POST | `/vaults/{vault_id}/entries` | VLT-010, VLT-030, VLT-031 |
| POST | `/vaults/{vault_id}/entries/{entry_id}/reverse` | VLT-011 |

## Data
- **Tabel:** `vaults`, `vault_members`, `vault_deposits`.
- **Hapus akun:** `vault_deposits.user_id` di-SET NULL (lihat AUTH-020).
- **Ledger:** di-join ke `users` (bukan ke `vault_members`), supaya mantan anggota tetap bernama.
- **Kode undangan:** dibuat acak (`rand`) dengan retry bila bentrok UNIQUE, maksimal 5 kali.
- **Target tercapai (VLT-031):** untuk setiap anggota disisipkan reminder `vault_reached` dengan `ref_id = vault_id` dan `due_at = '1970-01-01'` (nilai tetap). `ON CONFLICT DO NOTHING` menjamin hanya terkirim sekali per anggota. Loop job memperlakukan `due_at` lampau sebagai "kirim sekarang".

## Layar ([co-save.html](../../design/mockups/co-save.html))
| Elemen | Data |
|---|---|
| Badge `TABUNGAN BARENG`, `%` | `percent` |
| Nama, total besar, "Target Kolektif: Rp … • Berangkat 14 Feb" | `name`, `total`, `target_amount`, `target_date` |
| Bar bersegmen per anggota | `contributions[]` — VLT-022 |
| `Setor ke Brankas` | Bottom sheet setor (**belum ada desain**) |
| `Patungan` | Ke Family Plan (sesuai mockup) |
| ANGGOTA (N): avatar bentuk Bauhaus + kontribusi ringkas | VLT-023, VLT-024 |
| CATATAN SETORAN TRANSPARAN | `entries` — VLT-012 |
| Tombol `+` merah | Setor (sama dengan tombol utama) |
| **Belum ada desain:** daftar brankas (bila > 1), buat brankas, gabung via kode, bagikan undangan, menu owner (kode baru, arsip), keluar | VLT-001..007 |

## Edge case
- Setor ke brankas yang diarsipkan → `409 VAULT_ARCHIVED`.
- Owner tidak bisa `leave`. Ia harus mengarsipkan brankas, atau menghapus akun (owner lalu berpindah otomatis).
- Total melewati 100% lalu turun lagi karena reversal: notifikasi VLT-031 tidak dikirim ulang.
