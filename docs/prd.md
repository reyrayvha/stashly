# PRD — Stashly

| | |
|---|---|
| Versi | 0.1 (draft MVP) |
| Tanggal | 14 Des 2026 |
| Status | Menunggu review tim |
| Platform | Android (Google Play) dulu, iOS dari codebase yang sama setelahnya |

## 1. Masalah
Mahasiswa dan pekerja muda di Indonesia sering **kebobolan saldo** karena lupa tanggal perpanjangan otomatis (Spotify, Netflix, cloud storage, dll.). Mereka juga **sulit konsisten menyisihkan uang** untuk target tertentu. Tabungan bersama (dana liburan, kado teman, kas acara) dan akun patungan (family plan) biasanya dicatat di grup chat atau spreadsheet. Akibatnya tidak transparan, dan sering ada yang lupa bayar.

## 2. Tujuan & metrik
| Tujuan | Metrik MVP (8 minggu setelah rilis) |
|---|---|
| Pengguna tidak kebobolan auto-debit | ≥ 70% pengingat H-3 terkirim tepat hari (log server) |
| Pengguna konsisten menabung | ≥ 40% pengguna aktif mencatat setoran ≥ 1×/minggu |
| Tabungan grup transparan | ≥ 25% pengguna aktif tergabung di ≥ 1 brankas |
| Retensi | D30 ≥ 20% |

## 3. Persona
- **Raka (21, mahasiswa):** punya 4 langganan digital, menabung untuk laptop, dan menjadi host Netflix patungan bersama teman kos.
- **Nadia (25, pekerja muda):** menyiapkan dana darurat, ikut tabungan liburan bersama teman kantor, dan ingin tahu siapa yang sudah setor.

## 4. Scope MVP
| # | Fitur | Spec | Ringkasan |
|---|---|---|---|
| 0 | Fondasi | [000](specs/000-foundation/spec.md) | Login Google/email (Firebase), profil, zona waktu, izin & token notifikasi, hapus akun |
| 1 | Target Tabungan & Simulasi | [001](specs/001-personal-goals/spec.md) | Banyak target, catat setoran, progres, simulasi nominal per hari/minggu |
| 2 | Radar Langganan | [002](specs/002-subscription-radar/spec.md) | Daftar langganan, tanggal tagih, push H-3, total per bulan |
| 3 | Tabungan Bareng | [003](specs/003-co-saving/spec.md) | Brankas bersama, undang via kode, ledger setoran transparan, progres per anggota |
| 4 | Pengelola Family Plan | [004](specs/004-family-plan/spec.md) | Slot patungan, iuran per orang, status LUNAS/BELUM per bulan |
| 5 | Home Dashboard | [005](specs/005-home-dashboard/spec.md) | Ringkasan total tabungan, burn rate, banner H-3, pintasan |

## 5. Non-goals (MVP)
- Integrasi bank, e-wallet, atau auto-debit sungguhan. Tidak ada uang yang berpindah lewat app.
- Membaca SMS/email/notifikasi untuk mendeteksi langganan otomatis.
- Multi-mata uang (hanya IDR), web app, chat grup, dan gamifikasi.
- Pengingat bayar otomatis ke anggota family plan yang bukan pengguna Stashly.
- Mode offline penuh. MVP hanya cache baca, dan semua penulisan butuh koneksi.

## 6. Kebutuhan non-fungsional
- **Kinerja:** p95 API < 300 ms (server Singapura/Jakarta), dan layar pertama < 2 detik di HP kelas menengah.
- **Keamanan:**
  - Token Firebase diverifikasi di setiap request.
  - Data user dipisah per `user_id` atau keanggotaan.
  - HTTPS saja.
  - Secret tidak boleh masuk repo.
- **Privasi:**
  - Data minimal: nama, email, zona waktu, dan token FCM.
  - Tidak ada data rekening/kartu. Kolom "metode bayar" hanya label bebas seperti "Gopay".
- **Keandalan:** pengingat idempoten (tidak pernah terkirim dua kali) dan tahan restart server.
- **Aksesibilitas:** kontras WCAG AA (token `on-*` dari design system), target sentuh ≥ 44 px, dan label untuk screen reader.
- **Biaya operasional:** ≤ Rp 150.000/bulan sampai 1.000 pengguna aktif.

## 7. Tech stack (ringkas — detail di [ADR 0001](adr/0001-tech-stack.md))
| Bagian | Teknologi |
|---|---|
| Backend | Rust, Axum 0.8, SQLx 0.9, PostgreSQL 16+, utoipa 6 (OpenAPI) |
| Auth | Firebase Auth (Google + email), backend memverifikasi ID token |
| Notifikasi | Scheduler Tokio in-process + FCM HTTP v1 |
| Mobile | Flutter 3.50, Riverpod 3, go_router, Dio + swagger_parser, drift, flutter_secure_storage |
| Hosting | Fly.io region `sin` (beta) → VPS Jakarta/Singapura saat rilis publik |

## 8. Rencana rilis
| Fase | Isi | Kriteria keluar |
|---|---|---|
| M0 Fondasi (2 mg) | 000 + skeleton backend & mobile, CI, deploy staging | Login → profil jalan di HP asli |
| M1 Personal (3 mg) | 001 + 002 + 005 (bagian personal) | Semua AC 001/002 hijau, dan push H-3 diterima di HP |
| M2 Kolaborasi (3 mg) | 003 + 004 + 005 lengkap | Semua AC hijau, dan 2 akun bisa berbagi satu brankas |
| M3 Closed test (≥ 14 hari) | 12+ tester terus opt-in, perbaikan bug | Tanpa crash blocker. Data Safety + Financial features declaration selesai |
| M4 Produksi | Rilis Play Store | Lolos review |

**Syarat Google Play yang wajib dipenuhi:**
- Target API 36.
- Closed test minimal 12 tester selama 14 hari (akun developer personal baru).
- Hapus akun dari dalam app dan via URL web.
- Kebijakan privasi berupa URL publik.
- Formulir Data Safety.
- Financial features declaration (jenis: *budgeting/personal finance tracker*, tidak memproses pembayaran).

## 9. Risiko
| Risiko | Mitigasi |
|---|---|
| Host gratis "tidur" sehingga pengingat tidak terkirim | Pakai mesin yang selalu menyala (Fly.io/VPS), plus health check |
| Churn versi crate (jsonwebtoken, utoipa) | Pin major version, dan upgrade terencana |
| Tester closed test tidak cukup | Rekrut 15–20 dari kampus sejak M1 |
| Scope creep fitur kolaborasi | Non-goals di atas + konstitusi #14 |

## 10. Pertanyaan terbuka
- [NEEDS CLARIFICATION] Apakah anggota family plan perlu bisa *melihat* status dirinya lewat app? (MVP: tidak; slot hanya nama yang dicatat host.)
- [NEEDS CLARIFICATION] Apakah brankas boleh punya target tanggal opsional? (MVP: wajib, untuk tampilan "Berangkat 14 Feb".)
