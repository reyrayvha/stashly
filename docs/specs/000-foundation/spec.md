# 000 — Fondasi: akun, profil, perangkat, hapus akun

**Prefix ID:** `AUTH` · **Status:** Draft · **PRD:** §4 #0

## User stories
- Sebagai pengguna baru, saya ingin masuk dengan akun Google atau email, supaya data saya tersimpan dan bisa dibuka di HP baru.
- Sebagai pengguna, saya ingin menerima notifikasi push, supaya pengingat H-3 dan setoran grup sampai ke saya.
- Sebagai pengguna, saya ingin menghapus akun dan seluruh data saya dari dalam aplikasi.

## Acceptance criteria
### Autentikasi
- **AUTH-001:** WHEN pengguna memilih "Masuk dengan Google" dan Firebase berhasil, the app SHALL membuka Home.
- **AUTH-002:** WHEN pengguna mendaftar atau masuk dengan email + password (≥ 8 karakter) lewat Firebase, the app SHALL membuka Home.
- **AUTH-003:** IF request ke API tidak membawa token, atau tokennya tidak valid (signature, `aud`, `iss`, kedaluwarsa), THEN the API SHALL membalas `401` dengan kode `UNAUTHENTICATED`.
- **AUTH-004:** WHEN request valid pertama datang dari `firebase_uid` yang belum dikenal, the API SHALL membuat user dengan `display_name` = nama di token, atau bagian email sebelum `@` bila nama kosong, dan `tz = 'Asia/Jakarta'`.
- **AUTH-005:** WHILE pengguna masuk, the app SHALL memperbarui ID token secara otomatis tanpa meminta login ulang.

### Profil
- **AUTH-006:** The API SHALL mengizinkan pengguna membaca dan mengubah `display_name` (1–24 karakter), `tz` (nama IANA valid), dan `notify_enabled` miliknya.
- **AUTH-007:** WHEN app dibuka dan zona waktu perangkat berbeda dari `tz` tersimpan, the app SHALL memperbarui `tz` secara diam-diam.

### Perangkat & notifikasi
- **AUTH-010:** WHEN app mendapat token FCM (baru atau berubah), the app SHALL mendaftarkannya. The API SHALL menyimpan token itu secara unik (token yang sama dipindahkan ke user yang sedang login).
- **AUTH-011:** WHEN pengguna keluar (sign out), the app SHALL menghapus token perangkat itu dari server sebelum sign out Firebase.
- **AUTH-012:** WHEN pengguna menambahkan langganan atau bergabung ke brankas untuk pertama kali di Android 13+, the app SHALL meminta izin notifikasi. Izin ini tidak diminta saat app pertama dibuka.
- **AUTH-013:** WHEN FCM membalas `UNREGISTERED` untuk sebuah token, the server SHALL menghapus token tersebut.

### Hapus akun (wajib Google Play)
- **AUTH-020:** WHEN pengguna memilih Hapus Akun dan mengetik `HAPUS` untuk konfirmasi, the API SHALL dalam satu transaksi:
  - menghapus semua target, setoran pribadi, langganan, family plan, perangkat, dan reminder milik pengguna;
  - mengosongkan `user_id` pada setoran brankasnya, sehingga ledger tetap utuh dan tampil sebagai "Anggota terhapus";
  - mengeluarkan pengguna dari semua brankas.
- **AUTH-021:** WHEN pengguna yang dihapus adalah owner sebuah brankas, the API SHALL memindahkan role owner ke anggota yang paling lama bergabung, atau mengarsipkan brankas bila tidak ada anggota lain.
- **AUTH-022:** WHEN data di Postgres sudah terhapus, the API SHALL menghapus user di Firebase. Bila langkah ini gagal, error dicatat dan dicoba ulang oleh job, tanpa membatalkan penghapusan data.
- **AUTH-023:** The system SHALL menyediakan halaman web publik `/hapus-akun` berisi langkah hapus akun dan email kontak permintaan hapus, untuk ditautkan di Play Console.

### Lintas fitur
- **AUTH-030:** The API SHALL mengembalikan setiap error dalam bentuk `{"code": "...", "message": "..."}` dengan `message` berbahasa Indonesia.
- **AUTH-031:** IF pengguna meminta resource milik pengguna lain, THEN the API SHALL membalas `404`.
- **AUTH-032:** The API SHALL menyediakan `GET /healthz` tanpa auth yang membalas `200` bila database bisa dihubungi.

## Di luar scope
Login Apple (wajib saat rilis iOS, ditambahkan nanti), verifikasi email wajib, 2FA, dan multi-device sync realtime.
