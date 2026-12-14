# 001 — Target Tabungan & Auto-Simulasi

**Prefix ID:** `GOAL` · **Status:** Draft · **PRD:** §4 #1 · **Mockup:** [goals.html](../../design/mockups/goals.html)

## User stories
- Sebagai pengguna, saya ingin membuat beberapa target tabungan (mis. Laptop Baru, Dana Darurat), lengkap dengan nominal dan tanggal target.
- Sebagai pengguna, saya ingin mencatat setoran dan penarikan, supaya progres target saya akurat.
- Sebagai pengguna, saya ingin tahu berapa yang harus saya sisihkan per hari atau per minggu agar target tercapai tepat waktu.

## Acceptance criteria
### Kelola target
- **GOAL-001:** WHEN pengguna menyimpan target baru dengan nama (1–40 karakter), nominal (Rp 1.000 – Rp 10.000.000.000), tanggal target (> hari ini), aksen warna, dan bentuk, the API SHALL membuat target dengan saldo terkumpul 0.
- **GOAL-002:** IF tanggal target ≤ hari ini (zona pengguna) atau nominal di luar rentang, THEN the API SHALL menolak dengan `422` dan kode `VALIDATION_FAILED`, berikut daftar field yang salah.
- **GOAL-003:** The API SHALL mengembalikan daftar target aktif milik pengguna, berisi `saved`, `remaining`, `percent`, `days_left`, dan `simulation`, diurutkan menurut `target_date` terdekat.
- **GOAL-004:** WHEN pengguna mengubah nama, nominal, atau tanggal target, the API SHALL menyimpan perubahan dan menghitung ulang semua nilai turunan. Tanggal baru tetap harus > hari ini.
- **GOAL-005:** WHEN pengguna mengarsipkan target, the API SHALL menyembunyikannya dari daftar aktif dan total Home, tetapi riwayat setorannya tetap disimpan.
- **GOAL-006:** The mobile app SHALL menampilkan jumlah target aktif pada badge judul halaman (contoh: `2 AKTIF`).

### Setoran
- **GOAL-010:** WHEN pengguna mencatat setoran (Rp 1 – Rp 1.000.000.000) dengan catatan opsional, the API SHALL menambah baris ledger `deposit` dan mengembalikan target dengan `saved` yang baru.
- **GOAL-011:** WHEN pengguna mencatat penarikan, the API SHALL menambah baris `withdrawal`. IF penarikan > `saved`, THEN the API SHALL menolak dengan `422` dan kode `INSUFFICIENT_SAVED`.
- **GOAL-012:** WHEN pengguna membatalkan sebuah entri, the API SHALL menambah baris `reversal` yang merujuk entri tersebut. IF entri itu sudah pernah dibatalkan atau sendirinya reversal, THEN the API SHALL menolak dengan `409`.
- **GOAL-013:** The API SHALL mengembalikan riwayat entri target, terbaru dulu, dengan paginasi cursor (20 per halaman). Entri yang dibatalkan ditandai `reversed = true`.

### Auto-simulasi
- **GOAL-020:** WHILE target belum tercapai dan `days_left ≥ 1`, the API SHALL menghitung `simulation.daily = ceil_to(ceil_div(remaining, days_left), 1000)`.
- **GOAL-021:** The API SHALL menghitung `simulation.weekly = simulation.daily × 7`.
- **GOAL-022:** WHEN `saved ≥ target_amount`, the API SHALL memberi `simulation.state = "reached"` dengan nominal 0. The app SHALL menampilkan "Target tercapai!" sebagai ganti nominal.
- **GOAL-023:** WHEN tanggal target sudah lewat dan target belum tercapai, the API SHALL memberi `simulation.state = "overdue"`. The app SHALL menampilkan "Lewat target. Ubah tanggal?" dengan aksi ke form edit.
- **GOAL-024:** WHEN pengguna menekan HARIAN atau MINGGUAN, the app SHALL mengganti tampilan modul simulasi dan seluruh pill nominal di kartu target sekaligus. Pilihan disimpan lokal dan dipakai lagi saat app dibuka.
- **GOAL-025:** WHERE pengguna punya lebih dari satu target aktif, the app SHALL menyediakan pemilih target di modul simulasi. Defaultnya target dengan `days_left` terkecil yang belum tercapai.

### Tampilan progres
- **GOAL-030:** The app SHALL menampilkan progress bar 10 segmen. Segmen penuh = `floor(percent / 10)` dengan warna aksen target, ditambah satu segmen kuning bila `percent % 10 > 0`.
- **GOAL-031:** The app SHALL menampilkan `percent` (dibulatkan ke bawah, maksimal 100), `saved`, "Kurang Rp …", dan "N hari lagi".

## Di luar scope
Bunga atau imbal hasil, target berulang, kategori, dan foto target.
