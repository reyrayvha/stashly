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
| Form Family Plan | ⬜ | P1 | FAM-001/002 | Nama, harga atau pilih langganan Radar, jumlah slot (stepper 2–10) |
| Isi/ubah slot | ⬜ | P1 | FAM-004/006 | Input nama sederhana |
| Quick action sheet (tombol + di Home) | ⬜ | P1 | HOME-033 | 3 aksi: Setor target, Tambah langganan, Setor brankas |
| Profil & Pengaturan | ⬜ | P0 | AUTH-006 | Nama, saklar notifikasi, kebijakan privasi, keluar, hapus akun |
| Hapus akun (konfirmasi ketik HAPUS) | ⬜ | P0 | AUTH-020 | Wajib Google Play. Jelaskan dampak pada brankas bersama |
| State umum: loading, error jaringan, offline | ⬜ | P0 | — | Skeleton blok datar (tanpa shimmer gradien, sesuai design system), banner error merah |
| Halaman web `/hapus-akun`, `/privasi` | ⬜ | P0 | AUTH-023 | HTML statis sederhana dengan gaya yang sama |
| Ikon aplikasi & feature graphic Play Store | ⬜ | P0 (M3) | PRD §8 | Pakai logo geometris (persegi biru, lingkaran merah, segitiga kuning) |
