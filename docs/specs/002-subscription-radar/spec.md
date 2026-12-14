# 002 — Radar Langganan & Auto-Debit

**Prefix ID:** `SUB` · **Status:** Draft · **PRD:** §4 #2 · **Mockup:** [radar.html](../../design/mockups/radar.html)

## User stories
- Sebagai pengguna, saya ingin mencatat semua langganan digital saya beserta tanggal auto-debitnya.
- Sebagai pengguna, saya ingin diingatkan 3 hari sebelum tagihan terpotong, supaya saya sempat mengisi saldo atau membatalkan langganan.
- Sebagai pengguna, saya ingin tahu total pengeluaran langganan saya per bulan.

## Acceptance criteria
### Kelola langganan
- **SUB-001:** WHEN pengguna menyimpan langganan dengan nama (1–40 karakter), nominal (Rp 1.000 – Rp 100.000.000), siklus (`monthly`/`yearly`), tanggal tagih berikutnya (≥ hari ini), label metode bayar opsional (≤ 24 karakter), dan aksen, the API SHALL membuat langganan aktif.
- **SUB-002:** IF label metode bayar memuat 8 digit atau lebih secara berurutan (spasi, tanda hubung, dan titik di antara angka tidak memutus deret, mis. `4111 1111 1111 1111`), THEN the API SHALL menolak dengan `422 PAYMENT_LABEL_LOOKS_SENSITIVE`. Tujuannya mencegah nomor kartu/rekening tersimpan.
- **SUB-003:** The API SHALL mengembalikan daftar langganan aktif, diurutkan menurut `next_due_date` naik, masing-masing dengan `days_until_due` (dihitung di zona pengguna).
- **SUB-004:** WHEN pengguna mengubah langganan, the API SHALL menyimpan perubahan dan menjadwalkan ulang pengingatnya.
- **SUB-005:** WHEN pengguna mengarsipkan langganan, the API SHALL menghapus pengingat yang belum terkirim dan mengeluarkan langganan itu dari total.

### Tampilan radar
- **SUB-010:** The app SHALL menampilkan badge countdown `H-{days_until_due}`, atau `HARI INI` bila 0. Warnanya merah untuk 0–3, kuning untuk 4–7, dan netral untuk > 7.
- **SUB-011:** WHILE `days_until_due ≤ 3`, the app SHALL menyorot baris langganan dengan latar `tertiary-container`.
- **SUB-012:** The app SHALL menampilkan tanggal (`16 Des`) dan label metode bayar di bawah nama layanan.

### Pengingat H-3
- **SUB-020:** WHEN langganan dibuat atau diubah, the system SHALL menjadwalkan satu pengingat pada `next_due_date − 3 hari` pukul 09:00 zona pengguna.
- **SUB-021:** IF waktu pengingat itu sudah lewat tetapi tanggal tagih belum, THEN the system SHALL mengirim pengingat pada siklus job berikutnya (≤ 2 menit).
- **SUB-022:** The system SHALL tidak pernah mengirim pengingat yang sama dua kali, juga bila server restart atau berjalan dengan 2 instance.
- **SUB-023:** IF `notify_enabled = false` atau langganan sudah diarsipkan, THEN the system SHALL tidak mengirim push. Pengingatnya ditandai terkirim dengan status `skipped`.
- **SUB-024:** The push SHALL berjudul `H-3: {nama} akan terpotong` dan berisi `{tanggal} dari {label} • Rp {nominal}`. Mengetuk push membuka layar Radar.
- **SUB-025:** WHEN tanggal tagih sudah lewat dan `auto_renew = true`, the system SHALL memajukan `next_due_date` satu siklus (bulan atau tahun yang sama; tanggal 29–31 menyesuaikan akhir bulan) dan menjadwalkan pengingat berikutnya, paling lambat pukul 01:00 zona pengguna.
- **SUB-026:** WHEN tanggal tagih sudah lewat dan `auto_renew = false`, the system SHALL mengarsipkan langganan tersebut.
- **SUB-027:** WHEN `tz` pengguna berubah (AUTH-006/007), the system SHALL menghitung ulang pengingat langganan aktif yang belum terkirim ke pukul 09:00 zona baru, dalam transaksi yang sama dengan perubahan `tz`. Pengingat yang sudah terkirim tidak disentuh, dan langganan tanpa pengingat tertunda tidak dibuatkan yang baru.
- **SUB-028:** WHEN the system memajukan `next_due_date` (SUB-025), the system SHALL memakai hari tagih jangkar langganan (hari dalam bulan yang dipilih pengguna) yang dibatasi hari terakhir bulan tujuan, sehingga tanggal yang pernah disesuaikan ke akhir bulan kembali ke jangkarnya (31 Jan → 28 Feb → 31 Mar → 30 Apr; tahunan 29 Feb → 28 Feb → … → 29 Feb tahun kabisat berikutnya). Jangkar diambil dari `next_due_date` saat langganan dibuat dan saat pengguna mengubah `next_due_date` ke tanggal yang berbeda; perpanjangan otomatis dan perubahan field lain tidak mengubahnya.

### Total
- **SUB-030:** The API SHALL menghitung `monthly_gross` = Σ ekuivalen bulanan semua langganan aktif. Tahunan dihitung `ceil_div(amount, 12)`.
- **SUB-031:** The app SHALL menampilkan `monthly_gross`, jumlah langganan aktif (`N AKTIF`), dan bulan berjalan (`DESEMBER 2026`) di header Radar.
- **SUB-032:** WHERE sebuah langganan terhubung ke family plan, the app SHALL menampilkan pintasan ke plan tersebut di barisnya.

## Di luar scope
Deteksi langganan otomatis dari email/SMS, pembatalan langganan dari app, siklus mingguan/kuartalan, dan riwayat tagihan.
