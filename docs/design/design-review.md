# Review desain vs backend & spec

Hasil review 5 mockup HTML dan `stashly_bauhaus_design_system.md` (karya teman tim) terhadap PRD/spec.
Gaya visual Bauhaus **dipertahankan sepenuhnya**. Yang diubah hanya data, konsistensi, dan perilaku.
Mockup yang sudah dikoreksi ada di [`mockups/`](mockups/). File asli tetap ada di folder Downloads.

## Ringkasan perubahan di mockup
| # | Layar | Sebelum | Sesudah | Alasan / spec |
|---|---|---|---|---|
| 1 | Semua | Link nav `../home-dashboard/HomeDashboard.html`, dst. | `home.html`, `goals.html`, `radar.html`, `co-save.html`, `family-plan.html` | Navigasi antarmockup bisa diklik |
| 2 | Radar, Home | **Spotify Duo** Rp 64.900, padahal Family Plan memuat **Spotify Family** Rp 86.900 yang di-host Raka | Radar & banner H-3 memakai **Spotify Family Rp 86.900** | Host yang membayar family plan pasti punya tagihannya di Radar (FAM-002) |
| 3 | Radar | Total Rp 318.900 | **Rp 340.900** (86.900 + 186.000 + 43.000 + 25.000) | SUB-030 |
| 4 | Radar | Tidak ada hubungan ke family plan | Tautan `PATUNGAN 5/6` / `PATUNGAN 4/4` di baris terkait | SUB-032 |
| 5 | Home | `BURN RATE / BLN` Rp 318.900 (sama dengan total kotor Radar) | `BURN RATE BERSIH` **Rp 143.400** | Beban sebenarnya setelah iuran teman (HOME-010). Radar tetap menampilkan total kotor yang akan terdebit |
| 6 | Home | Family Plan "Spotify 5/6 (2 Belum Lunas)", padahal grid Spotify hanya punya 1 slot BELUM dan baru 1 anggota yang terdaftar | "Netflix 4/4 (1 Belum) • Spotify 5/6 (2 Belum)", dan halaman Family Plan kini mendaftar 5 anggota Spotify (2 BELUM) | HOME-032, FAM-024 |
| 7 | Home | Badge Dana Darurat kuning (di halaman Goals merah) | Merah, mengikuti aksen target | Aksen target konsisten |
| 8 | Home | Avatar brankas 3 (R, N, B) untuk "4 ANGGOTA" | 4 avatar (R, N, B, S) | HOME-031 (maks 4, lalu `+n`) |
| 9 | Family Plan | Warna status campur: Netflix BELUM merah, Spotify BELUM kuning, sel lunas Spotify hijau, dan toggle mengubah kuning jadi merah | **LUNAS = biru kobalt, BELUM = merah sinyal** di sel slot maupun tombol. Toggle ikut memperbarui sel grid | FAM-025, design system "Colors" |
| 10 | Family Plan | Host (Raka) bisa di-toggle BELUM | Label `HOST` tanpa toggle | FAM-022 |
| 11 | Family Plan | Tombol `+ Undang` | `+ Isi Slot` | Anggota slot hanya nama, tanpa undangan sungguhan (keputusan 004) |
| 12 | Co-Save | Bar kolektif dibagi rata 2/12 per anggota | Lebar per anggota sebanding kontribusi (16,5% / 18% / 16,5% / 15%) | VLT-022 |
| 13 | Co-Save | Ledger "Nadia Putri", kartu "Nadia" | Ledger memakai `display_name` yang sama ("Nadia") | Satu sumber nama: `users.display_name` |
| 14 | Goals | Auto-simulasi hardcoded untuk "Laptop Baru" | Ada pemilih target. Nominal dihitung dari rumus, dan pilihan HARIAN/MINGGUAN disimpan | GOAL-020, GOAL-021, GOAL-024, GOAL-025 |

## Angka yang sudah dicek konsisten (tidak diubah)
- **Total Tabungan Rp 14.850.000** = 7.800.000 (Laptop) + 5.400.000 (Dana Darurat) + 1.650.000 (kontribusi Raka di brankas Bali). ✔
- **Target Harian Rp 75.000** = 25.000 + 50.000. ✔
- **Simulasi:** 4.200.000 / 170 hari → 25.000/hari → 175.000/minggu. 6.600.000 / 132 hari → 50.000/hari → 350.000/minggu. ✔
- **Brankas Bali:** 1,65 + 1,80 + 1,65 + 1,50 = 6,6 jt = 66% dari 10 jt. ✔
- **Netflix:** 186.000 / 4 = 46.500 per orang. **Spotify:** 86.900 / 6 → 14.484 → dibulatkan ke ratusan ke atas = 14.500. ✔ (aturan ditulis di glossary)
- **Countdown radar** (dianggap hari ini = 13 Des): 16 Des H-3, 20 Des H-7, 27 Des H-14, 02 Jan H-20. ✔

## Token & design system
- **Font `label-sm`:** dokumen menyebut **Space Mono**, sedangkan konfigurasi Tailwind di semua mockup memakai **Space Grotesk**. Keputusannya, `label-sm` = Space Grotesk (sesuai tampilan mockup), dan Space Mono dipakai per elemen untuk countdown dan kode undangan. `design-system.md` sudah diperbarui.
- **Hex warna `success`:** prosa menulis `#15803D` dan YAML menulis `#157F3D`. Yang dipakai **`#157F3D`**. Setelah koreksi #9, warna hijau ini tidak lagi dipakai untuk status bayar dan hanya tersisa sebagai cadangan.
- **Folder `components/`:** dirujuk oleh design system tetapi tidak ikut diserahkan. Acuan komponen sekarang adalah mockup, lalu widget Flutter `mobile/lib/ui/` (T000-41).
- **Kontras:** `on-signal-red` = #111 di atas #E63946 sekitar 5,4:1 dan putih di atas #1D4ED8 sekitar 6,7:1, keduanya lolos AA. Teks `on-surface-variant` #474742 di atas #F4F1EA juga lolos AA.

## Catatan implementasi Flutter (bukan perubahan mockup)
- **Konversi gaya:** shadow keras `4px 4px 0 #111` → `BoxShadow(offset: Offset(4,4), blurRadius: 0)`. Efek tekan = `Transform.translate` sejauh offset, dan shadow hilang saat ditekan (durasi 100 ms ease-out).
- **Tinggi layar:** `min-h-[884px]` di mockup adalah artefak alat desain. Di app, layout mengikuti tinggi layar dengan `SafeArea` dan padding bawah 72 px + inset untuk bottom nav.
- **Tombol `+` merah:** fungsinya berbeda di tiap tab (Tambah transaksi cepat / Target / Langganan / Setor). Ini dipertahankan dan dirinci di spec masing-masing.
- **Bahasa label:** label English struktural (HOME, GOALS, RADAR, CO-SAVE) dipertahankan sesuai "Voice & Content Strategy".

## Yang belum didesain
Lihat [screen-inventory.md](screen-inventory.md). Prioritas untuk teman desainer: Login, form Target/Langganan, bottom sheet Setor, Gabung brankas, dan Pengaturan + Hapus Akun.
