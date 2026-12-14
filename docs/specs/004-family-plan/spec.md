# 004 — Pengelola Family Plan (Patungan Akun)

**Prefix ID:** `FAM` · **Status:** Draft · **PRD:** §4 #4 · **Mockup:** [family-plan.html](../../design/mockups/family-plan.html)

## User stories
- Sebagai host akun patungan (Netflix, Spotify Family), saya ingin mencatat siapa saja yang mengisi slot dan berapa iuran tiap orang.
- Sebagai host, saya ingin menandai siapa yang sudah LUNAS dan siapa yang BELUM untuk bulan ini.

## Keputusan desain
- Family plan dicatat **oleh host saja**. Anggota slot cukup berupa nama dan **tidak perlu** punya akun Stashly. Ini menjaga MVP tetap sederhana (lihat PRD §10).
- Iuran dibagi rata ke **semua slot** (bukan hanya yang terisi). Biaya slot kosong ditanggung host.

## Acceptance criteria
### Kelola plan
- **FAM-001:** WHEN host membuat plan dengan nama (1–40 karakter), harga per bulan (Rp 1.000 – Rp 10.000.000), dan jumlah slot (2–10), the API SHALL membuat plan beserta slot 1 berisi host (`is_host = true`, nama = `display_name` host).
- **FAM-002:** WHERE host memilih menghubungkan plan ke salah satu langganan Radar-nya, the API SHALL menyimpan tautan itu dan mengisi harga dari ekuivalen bulanan langganan tersebut. Satu langganan hanya boleh terhubung ke satu plan.
  - Harga tertaut harus tetap di rentang plan (Rp 1.000 – Rp 10.000.000). Ekuivalen di luar rentang → `422` pada `subscription_id` (saat menautkan) atau pada `amount` (saat langganan diubah belakangan, perubahan langganan ditolak sampai tautan dilepas). Langganan yang ditautkan harus milik host (bukan → `404`) dan aktif (diarsipkan → `422`); sudah tertaut ke plan lain → `409 SUBSCRIPTION_ALREADY_LINKED`. Keputusan pemilik produk.
- **FAM-003:** WHEN nominal langganan yang terhubung berubah, the API SHALL memperbarui harga plan dalam transaksi yang sama.
- **FAM-004:** WHEN host mengisi slot kosong dengan nama (1–24 karakter), the API SHALL menambah anggota pada nomor slot terkecil yang masih kosong.
- **FAM-005:** IF semua slot sudah terisi, THEN the API SHALL membalas `409 PLAN_FULL`. IF host mengurangi jumlah slot di bawah jumlah slot terisi, THEN the API SHALL membalas `409 SLOTS_IN_USE` Slot terisi dihitung menurut nomor: anggota di slot bernomor lebih besar dari jumlah slot baru membuat perubahan ditolak (kosongkan slot itu dulu), sebab slot bernomor di luar jumlah slot tidak sah.
- **FAM-006:** WHEN host mengubah nama anggota atau mengosongkan slot non-host, the API SHALL menyimpan perubahan. Riwayat status bayar anggota yang dihapus ikut terhapus.
- **FAM-007:** WHEN host menghapus plan, the API SHALL menghapus plan beserta anggota dan statusnya, tanpa menghapus langganan yang terhubung.

### Iuran
- **FAM-010:** The API SHALL menghitung `share_per_slot = ceil_to(ceil_div(price, total_slots), 100)`.
- **FAM-011:** The API SHALL menghitung `host_net_cost = price − share_per_slot × (filled_slots − 1)`, minimal 0.
- **FAM-012:** The app SHALL menampilkan `Rp {price} / bln → Rp {share} / org` dan `{filled}/{total} SLOTS`.

### Status bayar
- **FAM-020:** The API SHALL mengembalikan status bayar setiap anggota untuk periode berjalan (`YYYY-MM` di zona host). Status default-nya `unpaid`.
- **FAM-021:** WHEN host mengetuk status seorang anggota non-host, the API SHALL membalik status `paid ↔ unpaid` untuk periode berjalan.
- **FAM-022:** The API SHALL selalu mengembalikan status host sebagai `paid`, dan status itu tidak bisa diubah.
- **FAM-023:** WHEN periode berganti bulan, the system SHALL menampilkan semua anggota non-host sebagai `unpaid` tanpa job tambahan (data periode lama tetap tersimpan).
- **FAM-024:** The API SHALL mengembalikan `unpaid_count` per plan untuk periode berjalan.
- **FAM-025:** The app SHALL mewarnai sel slot dan tombol status secara konsisten: LUNAS = biru kobalt, BELUM = merah sinyal, slot kosong = permukaan netral `-`.

## Di luar scope
Pengingat otomatis ke anggota, pembayaran lewat app, anggota sebagai pengguna Stashly, riwayat lebih dari 12 bulan di UI, dan siklus tahunan.
