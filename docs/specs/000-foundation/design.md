# 000 — Design

## Endpoint (detail di `api/openapi.yaml`, tag `me`, `system`)
| Method | Path | AC |
|---|---|---|
| GET | `/healthz` | AUTH-032 |
| GET | `/me` | AUTH-004, AUTH-006 |
| PATCH | `/me` | AUTH-006, AUTH-007 |
| DELETE | `/me` | AUTH-020..022 |
| POST | `/me/devices` | AUTH-010 |
| DELETE | `/me/devices/{fcm_token}` | AUTH-011 |

## Tabel
`users`, `devices`. Hapus akun juga menyentuh `vault_deposits` (SET NULL) dan `vault_members`.
Migrasi `0001_init.sql` membuat **semua** tabel di [data-model.md](../../data-model.md) sekaligus, supaya fitur berikutnya tidak perlu migrasi untuk MVP.

## Verifikasi token (src/auth.rs)
- Public key diambil dalam format JWK dari `https://www.googleapis.com/service_accounts/v1/jwk/securetoken@system.gserviceaccount.com` (kunci sama dengan endpoint x509) dan di-cache selama `max-age` (`RwLock<Cache>`). `kid` baru memicu ambil ulang, paling cepat sekali per 60 detik. Bila Google tak terjangkau → `503 UNAVAILABLE`, bukan 401.
- Extractor `CurrentUser { id, firebase_uid, tz }`. Upsert user memakai `INSERT … ON CONFLICT (firebase_uid) DO UPDATE SET email = EXCLUDED.email RETURNING …`.
- Untuk test: `KeyStore::fixed(...)` dengan kunci RSA khusus test di `backend/tests/fixtures/`. Tidak ada env var atau konfigurasi yang bisa memilihnya; `main.rs` selalu memakai `KeyStore::google()`.

## Hapus akun
Urutan dalam satu transaksi:
1. Pindahkan owner brankas (AUTH-021).
2. `UPDATE vault_deposits SET user_id = NULL`.
3. `DELETE FROM users` (cascade ke tabel lain).

Dalam transaksi yang sama, sisipkan `firebase_uid` ke `pending_firebase_deletions`. Setelah commit, panggil Firebase `accounts:delete`. Bila berhasil, baris tersebut dihapus. Bila gagal, loop job mencoba ulang dengan jeda `attempts²` menit (0, 1, 4, 9, 16; maksimal 5 kali), lalu dicatat sebagai error dan barisnya dibiarkan untuk ditangani manual. `USER_NOT_FOUND` dari Firebase dianggap sukses. Berjalan di proses yang sama dengan loop notifikasi dan butuh `GOOGLE_APPLICATION_CREDENTIALS` yang sama (service account perlu izin hapus user Firebase Auth).

## Layar
| Layar | Status desain |
|---|---|
| Splash / Login (Google, email) | **Belum ada** → lihat design/screen-inventory.md |
| Profil & Pengaturan (nama, notifikasi, keluar, hapus akun) | **Belum ada** |

## Edge case
- Token valid tapi user dihapus di DB lalu login lagi: user dibuat baru (data lama sudah hilang). Ini perilaku yang diharapkan.
- Dua HP dengan akun sama: keduanya punya baris `devices` sendiri dan keduanya menerima push.

## Profil (src/me.rs)
- `PATCH /me` semua field opsional; field yang tidak dikirim atau `null` tidak diubah. `display_name` di-trim dulu, lalu dicek 1–24 karakter (dihitung per karakter, bukan byte).
- Semua error validasi dikumpulkan dalam satu respons `422` (`fields`), dan tidak ada perubahan sebagian.
- Body JSON rusak / tipe salah / tanpa `Content-Type: application/json` → `422 VALIDATION_FAILED` dengan `fields.body` (extractor `ApiJson`, AUTH-030).
