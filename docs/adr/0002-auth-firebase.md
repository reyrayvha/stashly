# ADR-0002: Auth dengan Firebase Auth, verifikasi token di Rust

**Status:** Accepted · **Tanggal:** 14 Des 2026

## Context
Pengguna perlu login (Google dan email). Kita butuh proyek Firebase untuk FCM, apa pun keputusan auth-nya. Kalau auth dibangun sendiri, kita juga harus membuat penyimpanan password, reset lewat email, verifikasi email, dan rotasi refresh token.

## Decision
- Login dilakukan di aplikasi dengan **Firebase Auth** (Google Sign-In + email/password).
- Aplikasi mengirim `Authorization: Bearer <Firebase ID token>` di setiap request.
- Backend memverifikasi token sendiri dengan `jsonwebtoken 12` dan public key Google (di-cache sesuai `Cache-Control`). Yang dicek:
  - `alg = RS256`
  - `kid` cocok dengan public key Google
  - `aud = <project_id>`
  - `iss = https://securetoken.google.com/<project_id>`
  - `exp` belum lewat, `iat` tidak di masa depan
  - `sub` tidak kosong
- Request pertama dari sebuah `sub` membuat baris `users` (upsert, dengan `firebase_uid` sebagai kunci).
- Hapus akun: backend menghapus data di Postgres dan memanggil Firebase Admin REST API untuk menghapus user (`accounts:delete`, dengan token dari service account).

## Options considered
| | Firebase Auth | JWT sendiri + argon2 | Supabase Auth |
|---|---|---|---|
| Pekerjaan tambahan | Kecil (~100 baris verifikasi) | Besar (password, reset, email, refresh) | Sedang |
| Vendor lock-in | Sedang | Tidak ada | Sedang + proyek pause bila idle |
| Sudah butuh vendornya? | Ya (FCM) | – | Tidak |

## Consequences
- **Plus:** tidak menyimpan password, dan login Google langsung tersedia.
- **Minus:**
  - Bergantung pada Firebase.
  - Tidak ada Admin SDK resmi untuk Rust, jadi verifikasi ditulis sendiri dan **wajib** diuji dengan token palsu (signature salah, aud salah, kedaluwarsa).
  - Crate `firebase-auth`, `jsonwebtoken-google`, dan `google-jwt-verify` tidak dipakai karena basi.
