# Konstitusi Stashly

Prinsip yang berlaku untuk semua fitur. Spec, desain, dan kode tidak boleh melanggarnya.
Mengubah dokumen ini butuh ADR baru.

## Produk
1. **Pencatat, bukan dompet.** Stashly tidak menyimpan, mentransfer, atau menarik uang. "Setor" berarti *mencatat* setoran. Ini menjaga app di luar ranah lisensi OJK/BI.
2. **Transparan di grup.** Setiap setoran di brankas bersama terlihat oleh semua anggota, lengkap dengan siapa dan kapan.
3. **Bahasa Indonesia dulu.** Istilah baku ada di [glossary.md](glossary.md).
4. **Data milik pengguna.** Pengguna bisa menghapus akun beserta datanya dari dalam aplikasi (syarat Google Play).

## Teknis
5. **Satu backend monolit** (Rust/Axum), satu database (Postgres), satu aplikasi mobile (Flutter). Tidak boleh ada service tambahan tanpa ADR.
6. **Kontrak dulu.** Perubahan API dimulai dari `api/openapi.yaml`. Client Dart di-generate, bukan ditulis manual.
7. **Uang = integer Rupiah.** `BIGINT`/`i64`/`int64`. Tanpa float.
8. **Waktu = UTC di penyimpanan, zona pengguna di tampilan/perhitungan hari.**
9. **Ledger append-only.** Riwayat setoran tidak pernah di-UPDATE/DELETE. Koreksi dicatat sebagai baris pembalik (reversal).
10. **Otorisasi di setiap query.** Akses data milik orang lain mengembalikan 404.

## Proses
11. **Setiap acceptance criterion punya ID permanen** (`GOAL-001`) dan minimal satu test yang menyebut ID itu.
12. **Test dulu untuk logika domain** (simulasi, H-3, iuran, agregasi), karena di situ bug uang terjadi.
13. **Ukuran proses sebanding dengan ukuran perubahan.** Bug kecil cukup diperbaiki dengan test dan commit, tanpa spec baru.
14. **YAGNI.** Fitur di luar PRD tidak dikerjakan, sekecil apa pun.
15. **Dependensi minimal.** Setiap crate/package baru harus disebut alasannya di PR.
