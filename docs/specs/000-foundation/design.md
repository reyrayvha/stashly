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
- Public key diambil dari `https://www.googleapis.com/robot/v1/metadata/x509/securetoken@system.gserviceaccount.com` dan di-cache selama `max-age` (`RwLock<Cache>`).
- Extractor `CurrentUser { id, firebase_uid, tz }`. Upsert user memakai `INSERT … ON CONFLICT (firebase_uid) DO UPDATE SET email = EXCLUDED.email RETURNING …`.
- Untuk test: `AUTH_TEST_MODE` dengan kunci RSA lokal. Fitur ini hanya aktif di `cfg(test)`, tidak pernah di build rilis.

## Hapus akun
Urutan dalam satu transaksi:
1. Pindahkan owner brankas (AUTH-021).
2. `UPDATE vault_deposits SET user_id = NULL`.
3. `DELETE FROM users` (cascade ke tabel lain).

Dalam transaksi yang sama, sisipkan `firebase_uid` ke `pending_firebase_deletions`. Setelah commit, panggil Firebase `accounts:delete`. Bila berhasil, baris tersebut dihapus. Bila gagal, loop job mencoba ulang (maksimal 5 kali, lalu dicatat sebagai error).

## Layar
| Layar | Status desain |
|---|---|
| Splash / Login (Google, email) | **Belum ada** → lihat design/screen-inventory.md |
| Profil & Pengaturan (nama, notifikasi, keluar, hapus akun) | **Belum ada** |

## Edge case
- Token valid tapi user dihapus di DB lalu login lagi: user dibuat baru (data lama sudah hilang). Ini perilaku yang diharapkan.
- Dua HP dengan akun sama: keduanya punya baris `devices` sendiri dan keduanya menerima push.
