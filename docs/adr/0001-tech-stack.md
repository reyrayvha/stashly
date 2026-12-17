# ADR-0001: Tech stack Stashly

**Status:** Accepted
**Tanggal:** 14 Des 2026
**Pengambil keputusan:** Tim Stashly

## Context
- **Tim:** tim kecil (mahasiswa) yang dibantu AI coding agent.
- **Target rilis:** Google Play dulu, iOS menyusul.
- **Keinginan tim:** Rust di backend, satu codebase mobile untuk Android dan iOS.
- **Desain UI:** Bauhaus yang sangat kustom (border 2px, shadow offset keras, bar bersegmen, ikon SVG geometris).
- **Beban:** rendah, kira-kira < 10 ribu pengguna di tahun pertama.
- **Biaya:** harus murah.
- **Kebutuhan teknis yang paling menentukan:** pengingat terjadwal yang andal.

Detail riset (dengan sumber): [reports/Rekomendasi tech stack Stashly.md](../../reports/Rekomendasi%20tech%20stack%20Stashly.md).

## Decision
| Lapisan | Pilihan |
|---|---|
| Bentuk backend | **Satu monolit modular Rust** (satu binary, satu `PgPool`, satu router) |
| Web framework | **Axum 0.8** (pin `axum = "0.8"`) |
| DB & akses data | **PostgreSQL 16+ + SQLx 0.9** (SQL biasa yang dicek saat compile, migrasi `.sql`) |
| Kontrak API | **utoipa 6** → `api/openapi.yaml` di-commit, dicek dengan **oasdiff** di CI |
| Auth | **Firebase Auth** (lihat ADR-0002) |
| Pengingat & push | **Loop Tokio + Postgres `SKIP LOCKED` + FCM HTTP v1** (lihat ADR-0004) |
| Mobile | **Flutter 3.50** + Riverpod 3, go_router, Dio + swagger_parser, drift, flutter_secure_storage |
| Hosting | **Fly.io `sin`** (app + Postgres) untuk beta, lalu VPS Jakarta/Singapura saat rilis publik |

## Options considered

### Backend framework
| | Axum 0.8 | Actix-web 4 | Loco.rs 1.4 |
|---|---|---|---|
| Kompleksitas | Rendah | Rendah–Sedang | Sedang (konvensi Rails + SeaORM) |
| Ekosistem | Terbesar (~14× unduhan Actix) | Besar | Kecil |
| Kecocokan dengan AI agent | Contoh paling banyak | Baik | Lebih sering berhalusinasi |
| **Keputusan** | ✅ | – | – |

### Mobile
| | Flutter | React Native + Expo | Kotlin/Compose Multiplatform |
|---|---|---|---|
| Fidelitas UI kustom | Sangat tinggi (menggambar sendiri) | Sedang (shadow keras di Android perlu trik) | Tinggi |
| iOS dari codebase sama | Ya | Ya | Ya, tapi lebih baru |
| Kurva belajar | Dart (mudah) | TS/React | Kotlin + Gradle |
| **Keputusan** | ✅ | Runner-up kalau tim jago React | – |

### Data access
Untuk data access, SQLx dipilih. SeaORM 2.0 baru stabil Juli 2026 sehingga banyak tutorial lama yang menyesatkan, sedangkan Diesel punya kurva belajar paling curam.

## Trade-off analysis
- **Axum dan SQLx:** Keduanya ditulis lebih "manual" (tanpa generator ala Rails), tetapi transparan dan paling dikenali AI agent. Data Stashly relasional dan ukurannya sedang, jadi SQL biasa sudah cukup.
- **Flutter:** Flutter tidak memakai widget native, dan itu memang yang kita mau karena desainnya kustom penuh.
- **Monolit:** Monolit tidak bisa di-scale per fitur, tetapi bebannya kecil. Batas modulnya tetap dijaga supaya bisa dipecah kalau perlu.

## Consequences
- **Lebih mudah:** satu bahasa per sisi, satu deploy, dan client Dart yang di-generate dari OpenAPI.
- **Lebih sulit:** belajar Rust async (Tokio, lifetimes di handler), dan semua UI dibangun sendiri tanpa Material.
- **Perlu ditinjau ulang:**
  - Upgrade Axum 0.9 saat rilis.
  - Upgrade apalis bila job makin kompleks.
  - Pindah host bila biaya Fly.io > Rp 150 rb/bln.
  - Staging memakai Render + Neon gratis (2026-12-17) karena belum ada anggaran. Servernya tidur saat sepi sehingga pengingat bisa terlambat, jadi beta dan rilis publik tetap butuh mesin yang selalu menyala.

## Yang sengaja ditolak (over-engineering)
- Microservices dan message queue (Kafka/RabbitMQ/Redis).
- GraphQL.
- flutter_rust_bridge, Isar, dan Hive original.
- Spec Kit/BMAD versi penuh.
- Kubernetes.

## Action items
1. [ ] Scaffold `backend/` (lihat `specs/000-foundation/tasks.md`).
2. [ ] Scaffold `mobile/` (perlu instal Flutter 3.50).
3. [ ] Buat proyek Firebase (Auth + FCM) dan simpan service account sebagai secret.
4. [ ] CI: fmt, clippy, test, oasdiff, flutter analyze/test.
