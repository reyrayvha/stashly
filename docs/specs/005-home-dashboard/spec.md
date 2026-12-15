# 005 — Home Dashboard

**Prefix ID:** `HOME` · **Status:** Draft · **PRD:** §4 #5 · **Mockup:** [home.html](../../design/mockups/home.html)

## User story
Sebagai pengguna, saya ingin satu layar ringkas yang menunjukkan total tabungan, beban langganan, tagihan yang paling dekat, dan pintasan ke semua fitur.

## Acceptance criteria
### Ringkasan
- **HOME-001:** The API SHALL menghitung `total_savings` = Σ `saved` target pribadi aktif + Σ kontribusi bersih pengguna sendiri di brankas aktif.
- **HOME-002:** The app SHALL menampilkan keterangan `{n} Target Pribadi + {m} Brankas Bareng` di bawah total.
- **HOME-003:** The API SHALL menghitung `growth_percent_this_month` = `(total_savings − total_awal_bulan) × 100 / total_awal_bulan` (integer, dibulatkan ke bawah), dengan awal bulan dihitung di zona pengguna. IF `total_awal_bulan = 0`, THEN nilainya `null` dan the app SHALL menampilkan badge `BARU`, bukan persen.
- **HOME-004:** The app SHALL menampilkan badge pertumbuhan `+{x}% BLN INI` (biru) atau `{x}% BLN INI` (merah bila negatif).

### Strip beban
- **HOME-010:** The API SHALL menghitung `monthly_net_burn`:
  - langganan yang tidak terhubung ke family plan dihitung dengan ekuivalen bulanannya;
  - langganan yang terhubung dihitung dengan `host_net_cost` plan-nya (FAM-011).
- **HOME-011:** The API SHALL menghitung `daily_target` = Σ `simulation.daily` target pribadi yang statusnya `on_track`.
- **HOME-012:** The app SHALL menampilkan `BURN RATE BERSIH / BLN` dan `TARGET HARIAN` pada strip hitam.

### Banner H-3
- **HOME-020:** WHILE ada langganan dengan `days_until_due` 0–3, the app SHALL menampilkan banner kuning untuk langganan dengan tanggal tagih terdekat (urutan kedua: nominal terbesar). Banner berisi nama, tanggal, label bayar, nominal, dan badge `N HARI LAGI` (atau `HARI INI`).
- **HOME-021:** WHERE lebih dari satu langganan berada dalam rentang H-3, the app SHALL menambahkan teks `+{k} lainnya`.
- **HOME-022:** WHILE tidak ada langganan dalam rentang H-3, the app SHALL menyembunyikan banner.

### Pintasan
- **HOME-030:** The app SHALL menampilkan maksimal 2 tile target pribadi (yang `target_date`-nya paling dekat dan belum tercapai), masing-masing berisi aksen, persen, nama, `saved`, dan bar progres sesuai persen, plus tautan `LIHAT SEMUA`.
- **HOME-031:** The app SHALL menampilkan maksimal 2 kartu brankas, brankas yang belum tercapai dengan `target_date` terdekat lebih dulu (API mengurutkannya). Setiap kartu berisi jumlah anggota, persen, nama, `total / target`, dan maksimal 4 avatar (lebih dari 4 ditulis `+n`).
- **HOME-032:** The app SHALL menampilkan pintasan Family Plan dengan ringkasan `{nama} {terisi}/{total}` per plan dan jumlah BELUM bulan ini, mis. `Netflix 4/4 (1 Belum) • Spotify 5/6 (2 Belum)`.
- **HOME-033:** WHILE pengguna belum punya target, brankas, atau plan, the app SHALL menampilkan empty state dengan tombol aksi pertama, tidak sekadar menyembunyikan bagian itu.

### Kinerja
- **HOME-040:** The API SHALL menyediakan seluruh data Home dalam satu request `GET /dashboard`, dengan p95 < 300 ms untuk pengguna yang punya ≤ 20 target, langganan, brankas, dan plan.

## Di luar scope
Grafik riwayat, insight AI, dan widget home-screen Android.
