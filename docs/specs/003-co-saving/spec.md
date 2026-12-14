# 003 — Tabungan Bareng (Co-Saving Vault)

**Prefix ID:** `VLT` · **Status:** Draft · **PRD:** §4 #3 · **Mockup:** [co-save.html](../../design/mockups/co-save.html)

## User stories
- Sebagai pengguna, saya ingin membuat brankas target bersama (dana liburan, kado teman, kas acara) dan mengundang teman.
- Sebagai anggota, saya ingin mencatat setoran saya dan melihat setoran anggota lain secara transparan.
- Sebagai anggota, saya ingin melihat progres bersama dan kontribusi tiap orang.

## Acceptance criteria
### Brankas & keanggotaan
- **VLT-001:** WHEN pengguna membuat brankas dengan nama (1–40 karakter), target (Rp 10.000 – Rp 10.000.000.000), dan tanggal target (> hari ini), the API SHALL membuat brankas, menjadikan pembuatnya `owner`, dan membuat `invite_code` unik 6 karakter (A–Z dan 2–9, tanpa O/0/I/1).
- **VLT-002:** WHEN pengguna memasukkan kode undangan yang valid, the API SHALL menambahkannya sebagai `member`. Bila ia sudah menjadi anggota, the API SHALL mengembalikan brankas tanpa error (idempoten).
- **VLT-003:** IF kode tidak ditemukan atau brankas sudah diarsipkan, THEN the API SHALL membalas `404 INVITE_NOT_FOUND`. IF brankas sudah berisi 12 anggota, THEN the API SHALL membalas `409 VAULT_FULL`.
- **VLT-004:** The app SHALL menyediakan aksi "Bagikan undangan" yang membagikan teks berisi kode dan tautan `https://stashly.id/j/{code}`. Tautan itu membuka app (app link) atau halaman unduh.
- **VLT-005:** WHEN owner membuat ulang kode undangan, the API SHALL mengganti kode, sehingga kode lama tidak berlaku lagi.
- **VLT-006:** WHEN anggota (bukan owner) keluar dari brankas, the API SHALL menghapus keanggotaannya. Setorannya tetap tercatat di ledger dan total.
- **VLT-007:** WHEN owner mengarsipkan brankas, the API SHALL menjadikannya hanya-baca bagi semua anggota.
- **VLT-008:** IF bukan anggota mengakses brankas atau ledger-nya, THEN the API SHALL membalas `404`.

### Setoran transparan
- **VLT-010:** WHEN anggota mencatat setoran (Rp 1 – Rp 1.000.000.000) dengan catatan opsional, the API SHALL menambah baris ledger atas nama anggota itu dengan waktu server.
- **VLT-011:** WHEN anggota membatalkan setoran **miliknya sendiri**, the API SHALL menambah baris `reversal`. IF setoran itu milik anggota lain, THEN the API SHALL membalas `403 NOT_ENTRY_OWNER`.
- **VLT-012:** The API SHALL mengembalikan ledger brankas, terbaru dulu, dengan paginasi cursor. Setiap entri memuat nama tampilan penyetor (atau "Anggota terhapus"), waktu, nominal, catatan, dan status dibatalkan.
- **VLT-013:** Setoran tidak bisa diubah atau dihapus oleh siapa pun, termasuk owner. Satu-satunya koreksi adalah reversal oleh pemilik setoran.

### Progres
- **VLT-020:** The API SHALL menghitung `total` = jumlah bersih ledger dan `percent` = `min(100, total × 100 / target)`.
- **VLT-021:** The API SHALL mengembalikan kontribusi bersih tiap anggota saat ini, ditambah kontribusi gabungan mantan anggota/anggota terhapus sebagai `others`.
- **VLT-022:** The app SHALL menampilkan progress bar bersama yang terbagi per anggota. Lebar segmen tiap anggota sebanding dengan `kontribusi / target`, memakai warna aksen anggota, dan sisa bar kosong.
- **VLT-023:** The API SHALL memberi setiap anggota aksen dan bentuk avatar Bauhaus secara berurutan saat bergabung: biru-lingkaran, merah-persegi, kuning-segitiga, hitam-lingkaran, lalu berulang.
- **VLT-024:** The app SHALL menampilkan kontribusi anggota secara ringkas (`1,65jt`, `850rb`) di kartu anggota, dan nominal penuh di ledger.

### Notifikasi
- **VLT-030:** WHEN anggota mencatat setoran, the system SHALL mengirim push ke anggota lain (yang notifikasinya aktif) dengan isi `{nama} setor Rp {nominal} ke {brankas}`.
- **VLT-031:** WHEN total brankas pertama kali mencapai ≥ 100%, the system SHALL mengirim push "Target {brankas} tercapai!" ke semua anggota, tepat satu kali.

## Di luar scope
Penarikan dana dari brankas, persetujuan setoran oleh owner, iuran wajib per anggota, chat, dan mengeluarkan anggota secara paksa.
