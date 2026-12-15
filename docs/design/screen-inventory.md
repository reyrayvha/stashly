# Inventaris layar

Status: ✅ ada mockup · 🟡 ada mockup, perlu varian state · ⬜ belum didesain.
Prioritas: **P0** wajib untuk M0/M1 · **P1** untuk M2 · **P2** boleh menyusul.

| Layar / komponen | Status | Prioritas | Spec | Catatan untuk desainer |
|---|---|---|---|---|
| Home Dashboard | 🟡 | P0 | 005 | Varian yang dibutuhkan: pengguna baru (empty state per bagian), tanpa banner H-3, `BARU` vs `+x%` |
| Target & Simulasi | 🟡 | P0 | 001 | Varian: 0 target, target tercapai, target lewat tanggal |
| Radar Langganan | 🟡 | P0 | 002 | Varian: 0 langganan, badge `HARI INI` |
| Family Plan | 🟡 | P1 | 004 | Varian: belum ada plan |
| Tabungan Bareng (detail) | 🟡 | P1 | 003 | Varian: baru dibuat (1 anggota), arsip/hanya-baca, tercapai 100% |
| Splash + Login (Google, email) | ⬜ | P0 | AUTH-001/002 | Logo geometris + 2 tombol. Email: form masuk/daftar/lupa password (Firebase) |
| Form Target baru/edit | ⬜ | P0 | GOAL-001/004 | Nama, nominal (keypad angka, format Rp live), tanggal, pilih aksen + bentuk. Pratinjau simulasi langsung |
| Bottom sheet Setor/Tarik (target) | ⬜ | P0 | GOAL-010/011 | Toggle Setor/Tarik, nominal, catatan, chip cepat (+50rb, +100rb) |
| Detail target + riwayat | ⬜ | P1 | GOAL-013 | Daftar entri, aksi "Batalkan" per entri, arsip target |
| Form Langganan baru/edit | ⬜ | P0 | SUB-001/004 | Nama, nominal, siklus, tanggal tagih, label metode bayar (hint: "jangan isi nomor kartu"), aksen, auto-renew |
| Prompt izin notifikasi (pra-izin) | ⬜ | P0 | AUTH-012 | Layar/kartu penjelasan sebelum dialog sistem Android |
| Daftar brankas (bila > 1) | ⬜ | P1 | 003 | Bisa memakai kartu co-save Home |
| Buat brankas | ⬜ | P1 | VLT-001 | Nama, target, tanggal |
| Gabung via kode | ⬜ | P1 | VLT-002/003 | Input 6 kotak (Space Mono), error kode salah/penuh |
| Bagikan undangan | ⬜ | P1 | VLT-004/005 | Kode besar + tombol Bagikan + "Buat kode baru" (owner) |
| Bottom sheet Setor ke brankas | ⬜ | P1 | VLT-010 | Mirip setor target |
| Menu brankas (arsip, keluar) | ⬜ | P1 | VLT-006/007 | Dialog konfirmasi bergaya Bauhaus |
| Form Family Plan | ✅ | P1 | FAM-001/002/005/007 | L21 → [family-plan-forms.html](mockups/family-plan-forms.html): buat/ubah, pilih langganan Radar, stepper, hapus plan, state 409/422/404 |
| Isi/ubah slot | ✅ | P1 | FAM-004/006 | L22 → [family-plan-forms.html](mockups/family-plan-forms.html): sheet isi/ubah, kosongkan + konfirmasi, `PLAN_FULL`, `HOST_SLOT`, penanda non-warna `SlotGrid` |
| Quick action sheet (tombol + di Home) | ⬜ | P1 | HOME-033 | 3 aksi: Setor target, Tambah langganan, Setor brankas |
| Profil & Pengaturan | ✅ | P0 | AUTH-006/007/011 | L23 → [profile.html](mockups/profile.html): nama + 422, saklar notifikasi + izin OS ditolak, kebijakan privasi, keluar |
| Hapus akun (konfirmasi ketik HAPUS) | ✅ | P0 | AUTH-020/021 | L24 → [profile.html](mockups/profile.html): layar dampak, dialog ketik HAPUS, menghapus/gagal/sukses |
| State umum: loading, error jaringan, offline | ✅ | P0 | — | L25 → [states.html](mockups/states.html): skeleton, refresh, offline + cache, error tanpa cache, tulis gagal, timeout/503, 404, sesi berakhir |
| Halaman web `/hapus-akun`, `/privasi` | ⬜ | P0 | AUTH-023 | HTML statis sederhana dengan gaya yang sama |
| Ikon aplikasi & feature graphic Play Store | ✅ | P0 (M3) | PRD §8 | L26 → [brand.html](mockups/brand.html) + SVG di [`brand/`](brand/): adaptive icon (depan + latar), splash, feature graphic 1024×500 |

## Desain L21–L26: keputusan dan pertanyaan terbuka

Kode layar L21–L26 mengikuti tabel `docs/mobile-plan.md` §4.1. Setiap mockup memuat catatan desain, komponen `mobile/lib/ui/` yang dipakai, dan label per state.

### Keputusan
- **Penanda non-warna `SlotGrid` (D-11):** sel BELUM = merah sinyal + arsir diagonal ink (1,5 px tiap 8 px, 45°) + ikon silang di atas pelat merah polos. LUNAS = kobalt polos + centang, kosong = kertas + strip. Grid selebar kartu dengan label `S1` (≤ 4 slot) atau `1` (lebih dari 4) seperti `family-plan.html`.
- **Tambahan di atas mockup:** Co-Save punya tautan `MENU` di judul ANGGOTA (undang, ubah, arsip, keluar); tiap tab punya tombol buat baru di bawah daftar. Area sentuh tetap 48 dp walau tombol tampak lebih kecil.
- **Family Plan kosong (L20, bagian D-11):** `EmptyState` + "+ Buat plan" (frame L21-0).
- **Pintu masuk Family Plan:** tombol `+` merah = buat plan; header kartu (bertanda `UBAH`) = ubah plan (hapus plan di bawah form); `+ Isi Slot` = sheet isi slot; tautan `UBAH` di baris non-host = sheet ubah/kosongkan. Baris host tidak punya aksi.
- **Pilih langganan:** sheet berisi daftar radio persegi; langganan yang sudah tertaut ke plan lain tampil nonaktif dengan badge `SUDAH TERTAUT`. Saat tertaut, field harga nonaktif dan menampilkan `monthly_equivalent`.
- **Isi slot** tidak memilih nomor slot; server mengisi slot kosong terkecil (FAM-004).
- **Hapus akun dua langkah:** layar dampak (target, langganan, family plan terhapus; setoran brankas tetap sebagai "Anggota terhapus"; owner pindah ke anggota terlama; Stashly tidak memindahkan uang), lalu `showBauDialog(typeToConfirm: "HAPUS")`.
- **Keluar** tanpa dialog konfirmasi (tidak destruktif), dengan state loading.
- **Izin notifikasi OS ditolak:** saklar `notify_enabled` tetap bisa diubah; keterangan kuning + tombol "Buka pengaturan sistem" muncul di bawahnya.
- **State umum:** skeleton statis; offline = banner ink (bukan merah); error tanpa cache dan 404 memakai susunan `EmptyState` dengan ikon peringatan; tulis gagal di dalam sheet = banner di atas tombol, di luar sheet = toast; penanda refresh tiga kotak menggantikan `RefreshIndicator`.
- **Aset merek:** logo = tanda header mockup (tanpa bentuk baru); adaptive icon dengan logo 46 dp di dalam zona aman 66 dp di atas latar krem; wordmark aset dibuat geometris dari persegi panjang supaya bebas font; Android 12+ memakai SplashScreen API (latar `#F4F1EA` + ikon).

### Catatan implementasi
- `showBauDialog` dengan `typeToConfirm`: field memakai `TextCapitalization.sentences`, sehingga keyboard mengetik "Hapus". Usulan: kapitalisasi huruf besar pada field konfirmasi; perbandingan tetap persis `HAPUS`.
- `EmptyState` perlu parameter ikon opsional (atau widget `ErrorState` bersusunan sama) untuk state error dan 404.
- `SlotGrid` perlu arsir diagonal pada sel BELUM (CustomPainter), selain ikon yang sudah ada.

### Pertanyaan terbuka
- [NEEDS CLARIFICATION: saat plan ditautkan ke langganan, apakah nama plan otomatis diisi nama langganan bila masih kosong? Desain tidak mengisi otomatis.]
- [NEEDS CLARIFICATION: apakah form plan boleh menampilkan pratinjau "Rp x / org" sebelum disimpan? Itu menduplikasi rumus FAM-010 di klien. Desain tidak menampilkannya.]
- [NEEDS CLARIFICATION: Q10 mobile-plan. Perlu layar konfirmasi setelah hapus akun? Desain memakai usulan sementara: Login + toast "Akun Anda sudah dihapus."]
- [NEEDS CLARIFICATION: apakah layar dampak hapus akun perlu menyebut brankas mana yang kepemilikannya akan pindah? Desain memakai teks umum.]
- [NEEDS CLARIFICATION: URL final kebijakan privasi untuk tautan di Pengaturan (terkait Q2).]
- [NEEDS CLARIFICATION: apakah banner offline bisa ditutup pengguna? Desain membuatnya tetap tampil selama data dari cache basi.]
- [NEEDS CLARIFICATION: perlu ikon monokrom untuk themed icon Android 13+? Tidak dibuat.]
- [NEEDS CLARIFICATION: wordmark geometris disetujui sebagai logotype resmi, atau aset harus memakai Space Grotesk yang dikonversi ke outline?]
