# ADR-0004: Pengingat lewat push dari server (scheduler in-process)

**Status:** Accepted · **Tanggal:** 14 Des 2026

## Context
Pengingat H-3 adalah inti dari value Stashly. Ada dua pilihan:
- **Local notification di HP:** di Android 14+ izin exact alarm mati secara default, dan Play hanya mengizinkan `USE_EXACT_ALARM` untuk aplikasi jam/kalender.
- **Push dari server:** bisa juga dipakai untuk notifikasi lintas pengguna (setoran baru di brankas).

## Decision
- **MVP hanya memakai push dari server** (FCM HTTP v1). Local notification tidak dipakai, supaya tidak ada notifikasi ganda.
- Tabel `reminders` (outbox notifikasi) menyimpan `user_id` penerima, `due_at` (UTC), `kind`, `ref_id`, `sent_at`, `outcome`, dan `UNIQUE(user_id, kind, ref_id, due_at)`.
- Setiap kali langganan dibuat, diubah, atau diperpanjang, backend menghitung ulang `due_at = (next_due_date − 3 hari) jam 09:00` di zona pengguna, lalu dikonversi ke UTC.
- Loop `tokio::time::interval(60 dtk)` di binary yang sama menjalankan:
  ```sql
  SELECT … FROM reminders WHERE sent_at IS NULL AND due_at <= now()
  ORDER BY due_at LIMIT 100 FOR UPDATE SKIP LOCKED
  ```
  Lalu loop itu mengirim FCM, mengisi `sent_at`, dan menghapus token perangkat yang dibalas `UNREGISTERED`.
- Token OAuth FCM diambil dengan `gcp_auth` dan dikirim lewat `reqwest`. Crate FCM khusus tidak dipakai karena basi.
- Setelah tanggal tagih lewat, langganan dengan `auto_renew = true` otomatis bergeser ke siklus berikutnya. Proses ini dijalankan job yang sama sekali sehari.

## Consequences
- **Plus:**
  - Tanpa queue atau service tambahan.
  - Idempoten, dan tetap aman saat restart atau bila ada 2 instance.
  - Bisa dipakai untuk notifikasi grup.
- **Minus:**
  - Butuh server yang **selalu menyala**, jadi Render free atau host serupa yang tidur tidak boleh dipakai.
  - Butuh koneksi internet di HP.
- **Ditinjau ulang:**
  - Tambah local notification hanya bila tester melaporkan pengingat terlewat.
  - Pindah ke apalis bila butuh retry/backoff kompleks.
