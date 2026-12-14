# Glosarium & aturan baku

| Istilah UI | Makna | Nama di kode/API |
|---|---|---|
| Target / Target Pribadi | Pos tabungan pribadi dengan nominal & tanggal target | `goal` |
| Setor | Mencatat setoran (bukan transfer uang) | `deposit` |
| Sisihkan … / hari | Hasil simulasi nominal harian/mingguan | `simulation` |
| Radar / Langganan | Layanan berlangganan pribadi dengan tanggal tagih | `subscription` |
| H-3 | 3 hari sebelum tanggal tagih (`next_due_date`) | `days_until_due = 3` |
| Burn rate / bln | Beban langganan bersih per bulan (setelah dikurangi iuran patungan) | `monthly_net_burn` |
| Total langganan / bln | Total tagihan auto-debit kotor per bulan | `monthly_gross` |
| Brankas Bareng / Tabungan Bareng / Co-Save | Target tabungan bersama beberapa pengguna | `vault` |
| Anggota | Pengguna Stashly yang tergabung di brankas | `vault_member` |
| Kode undangan | 6 karakter untuk bergabung ke brankas | `invite_code` |
| Family Plan / Patungan | Akun langganan yang slotnya dibagi | `family_plan` |
| Slot | Kursi dalam family plan (bisa diisi nama, tak harus pengguna Stashly) | `family_plan_member` |
| LUNAS / BELUM | Status iuran anggota untuk satu periode | `payment_status: paid / unpaid` |
| Host | Pemilik akun langganan yang membayar ke penyedia | `is_host = true` |

## Format
- Rupiah: `Rp 1.250.000` (spasi setelah `Rp`, titik pemisah ribuan, tanpa desimal). Ringkas di ruang sempit: `1,65jt`.
- Tanggal: `16 Des`, `16 Des 2026`, waktu `19:40 WIB` (singkatan zona sesuai `users.tz`).
- Persentase: dibulatkan ke bawah ke bilangan bulat (`65%`), maksimal `100%`.

## Pembulatan
Semua perhitungan memakai integer. `ceil_div(a, b) = (a + b - 1) / b`.

| Perhitungan | Rumus | Contoh |
|---|---|---|
| Simulasi harian | `ceil_to(ceil_div(sisa, hari_tersisa), 1_000)` | sisa 4.200.000, 170 hari → 24.706 → **25.000** |
| Simulasi mingguan | `harian × 7` | 25.000 → **175.000** |
| Iuran per slot family plan | `ceil_to(ceil_div(harga, total_slot), 100)` | 86.900 / 6 → 14.484 → **14.500** |
| Beban host family plan | `harga − iuran × (slot_terisi − 1)` | 86.900 − 14.500×4 = **28.900** |
| Ekuivalen bulanan langganan tahunan | `ceil_div(harga, 12)` | 300.000/thn → **25.000** |
| Persentase progres | `min(100, terkumpul × 100 / target)` (integer) | 7.800.000/12.000.000 → **65** |

`hari_tersisa` = jumlah hari dari *hari ini* (zona pengguna) sampai `target_date`, inklusif hari ini, minimal 1.
