# Rencana frontend mobile (Flutter)

| | |
|---|---|
| Status | Draft, menunggu review pemilik produk dan desainer |
| Tanggal | 15 Des 2026 |
| Cakupan | `mobile/` (Android dulu), task `## Mobile` di semua `docs/specs/*/tasks.md` |
| Acuan | [constitution](constitution.md), [prd](prd.md), [architecture](architecture.md#mobile-struktur), [ADR-0001](adr/0001-tech-stack.md), [ADR-0002](adr/0002-auth-firebase.md), [ADR-0003](adr/0003-money-as-bigint-rupiah.md), [ADR-0004](adr/0004-reminders-server-push.md), [design-system](design/design-system.md), [design-review](design/design-review.md), [screen-inventory](design/screen-inventory.md), [openapi.yaml](../api/openapi.yaml), [testing-strategy](testing-strategy.md), [glossary](glossary.md) |

Dokumen ini adalah rencana, bukan spec. Perilaku tetap ditentukan oleh `spec.md` (ID AC) dan kontrak `api/openapi.yaml`. Bila dokumen ini bertentangan dengan spec atau kontrak, spec dan kontrak yang menang. Selisih yang ditemukan dicatat di [§7](#7-pertanyaan-terbuka-asumsi-dan-selisih-dokumen).

---

## 1. Tujuan, ruang lingkup, prinsip

**Tujuan:** aplikasi Android yang memenuhi semua AC berlabel "the app" di spec 000–005, memakai backend yang sudah ada (task backend di `tasks.md` hampir semua tercentang), dengan tampilan Bauhaus sesuai mockup.

**Dalam lingkup:** task `T000-40..45`, `T001-10..14`, `T002-10..13`, `T003-10..14`, `T004-10..13`, `T005-10..13`, ditambah job CI mobile.
**Di luar lingkup:** iOS (setelah rilis Android, PRD §0), login Apple, mode offline penuh (PRD §5), local notification (ADR-0004), halaman web `/hapus-akun` dan `/privasi` (sudah disajikan backend, T000-32), dan T000-46 deploy staging (tugas backend/ops, tetapi menjadi prasyarat Fase 1).

**Prinsip (tidak bisa ditawar):**
| # | Prinsip | Sumber |
|---|---|---|
| P1 | Stashly hanya **mencatat**. Copy memakai "catat/tercatat", tidak pernah "kirim/transfer/bayar" untuk aksi app. Tombol "Setor" = mencatat setoran. | constitution #1 |
| P2 | Android dulu: minSdk 24, target API 36, package `id.stashly.app`. | T000-40, PRD §8 |
| P3 | Bauhaus, bukan Material default: border 2px `#111111`, bayangan keras tanpa blur, radius 0 (maks 2px), tanpa gradien/blur/shimmer, ikon geometris sendiri (bukan Material Icons). | design-system.md, AGENTS.md |
| P4 | Uang = `int` Dart (int64 dari API). Tidak ada `double` untuk nominal. Format hanya di klien: `Rp 1.250.000`, ringkas `1,65jt`. | ADR-0003, glossary |
| P5 | Teks UI bahasa Indonesia. Label struktural English (HOME, GOALS, RADAR, CO-SAVE) dipertahankan. | constitution #3, design-review |
| P6 | Logika uang ada di server (simulasi, iuran, total, persen). Klien **tidak menghitung ulang** angka turunan, kecuali tampilan (segmen bar, format). | 001 design "Simulasi dihitung di server" |
| P7 | Kontrak dulu. Klien API di-generate dari `api/openapi.yaml`, tidak ditulis tangan. | constitution #6 |
| P8 | Dependensi minimal. Paket di luar ADR-0001 harus punya alasan tertulis (lihat [§2.10](#210-paket)). | constitution #15 |

---

## 2. Arsitektur yang diputuskan

### 2.1 Ringkasan keputusan
| Area | Keputusan | Alasan singkat |
|---|---|---|
| Framework | Flutter 3.50 (pin 3.50.3 di CI) | ADR-0001: UI kustom penuh, satu codebase. |
| State | Riverpod 3 (`flutter_riverpod`), provider ditulis manual **tanpa** `riverpod_generator` | ADR-0001. Tanpa codegen Riverpod = satu generator lebih sedikit; jumlah provider kecil (± 15). Ditinjau ulang bila provider > 40. |
| Navigasi | go_router, `StatefulShellRoute.indexedStack` untuk 4 tab | ADR-0001. Tab menyimpan state scroll sendiri; redirect terpusat untuk guard auth; deep link push dan app link memakai path yang sama. |
| HTTP + klien | Dio + swagger_parser (output retrofit + json_serializable) dari `../api/openapi.yaml` | ADR-0001, constitution #6. |
| Cache | drift, hanya cache baca: respons terakhir per layar + preferensi lokal | ADR-0001, architecture.md, PRD §5 (tanpa offline penuh). |
| Auth | Firebase Auth (Google + email), ID token di header `Authorization: Bearer` | ADR-0002, AUTH-001/002/005. |
| Push | firebase_messaging, data `route` dari server | ADR-0004; backend mengirim `data.route` (lihat `backend/src/notify.rs`, `Push.route`). |
| Penyimpanan rahasia | flutter_secure_storage **ditunda** sampai ada rahasia yang harus dipersist app | Di MVP app tidak menyimpan token sendiri (sesi dikelola Firebase SDK). Lihat [§5.6](#56-keputusan-yang-butuh-persetujuan). |
| App shell | `MaterialApp.router` dengan `ThemeData` Bauhaus, semua komponen terlihat dari `lib/ui/` | Material dipakai sebagai infrastruktur (Navigator, localizations `id`, seleksi teks, date picker), bukan sebagai tampilan. |
| Tema | Terang saja, abaikan mode gelap sistem | testing-strategy "Checklist manual": app tetap tema terang. |

### 2.2 Struktur folder `mobile/lib/`
Selaras [architecture.md](architecture.md#mobile-struktur); tambahan hanya subfolder `core/`.
```
mobile/
├─ lib/
│  ├─ main.dart              # init Firebase, ProviderScope, runApp
│  ├─ app.dart               # MaterialApp.router + tema Bauhaus + localizations id
│  ├─ api/                   # HASIL GENERATE swagger_parser — jangan diedit (di-commit, dicek CI)
│  ├─ ui/                    # design system: token + widget Bau* (lihat §3)
│  │  ├─ tokens.dart  theme.dart  icons/ (CustomPainter geometris)
│  ├─ core/
│  │  ├─ env.dart            # API_BASE_URL dari --dart-define
│  │  ├─ router.dart         # GoRouter, daftar route, redirect auth, whitelist route push
│  │  ├─ http.dart           # Dio + interceptor token/401/log
│  │  ├─ failure.dart        # ApiFailure (sealed) + pemetaan kode error → UX
│  │  ├─ cache/              # drift: tabel cached_responses, prefs
│  │  ├─ format/             # rupiah, tanggal, zona waktu, countdown
│  │  ├─ clock.dart          # nowProvider (bisa di-override di test)
│  │  └─ push.dart           # FCM: token, izin kontekstual, ketuk notifikasi
│  └─ features/
│     ├─ auth/  home/  goals/  radar/  co_save/  family_plan/  settings/
│     │  └─ <fitur>_screen.dart, <fitur>_providers.dart, widgets/
├─ assets/fonts/             # Space Grotesk, Instrument Sans, Space Mono (OFL, dibundel)
├─ test/                     # unit + widget + golden (nama memuat ID AC)
│  ├─ fixtures/              # JSON respons API (dari reference.sql + varian)
│  └─ goldens/
├─ integration_test/         # 1 alur inti
└─ env/                      # dev.json, staging.json, prod.json (hanya URL, tanpa rahasia)
```

### 2.3 Pola provider
| Jenis | Provider | Isi / tanggung jawab |
|---|---|---|
| Infrastruktur | `envProvider`, `dioProvider`, `apiProvider` (klien hasil generate), `cacheDbProvider`, `nowProvider` | Singleton; di-override di test. |
| Sesi | `authStateProvider` (StreamProvider `User?` dari Firebase), `meProvider` (AsyncNotifier, `getMe`/`updateMe`) | Sumber guard router dan tz. |
| Data layar | `dashboardProvider`, `goalsProvider`, `goalProvider(id)`, `goalEntriesProvider(id)`, `subscriptionsProvider`, `vaultsProvider`, `vaultProvider(id)`, `vaultEntriesProvider(id)`, `familyPlansProvider` | AsyncNotifier: cache dulu lalu jaringan ([§2.5](#25-strategi-cache-drift)). Entri ber-cursor memakai notifier halaman (`loadMore`). |
| Preferensi | `simulationModeProvider` (HARIAN/MINGGUAN) | Dipersist di drift (GOAL-024). |
| Aksi (tulis) | method di notifier fitur, mis. `GoalsController.deposit(...)` | Panggil API, lalu `ref.invalidate` provider terkait. **Tanpa optimistic update** (architecture.md). |

**State lokal widget (bukan provider):** isi form dan `TextEditingController`, toggle Setor/Tarik di sheet, target terpilih di pemilih simulasi (GOAL-025; default dihitung ulang dari data, tidak dipersist), status tekan tombol, posisi scroll.

**Peta invalidasi setelah tulis** (satu tempat, `features/*/..._providers.dart`):
| Aksi | Invalidate |
|---|---|
| target: buat/ubah/arsip/setor/tarik/batalkan | `goalsProvider`, `goalProvider(id)`, `goalEntriesProvider(id)`, `dashboardProvider` |
| langganan: buat/ubah/arsip | `subscriptionsProvider`, `dashboardProvider`, `familyPlansProvider` (harga plan tertaut ikut berubah, FAM-003) |
| brankas: buat/gabung/setor/batalkan/keluar/arsip/kode baru | `vaultsProvider`, `vaultProvider(id)`, `vaultEntriesProvider(id)`, `dashboardProvider` |
| family plan: semua aksi | `familyPlansProvider`, `dashboardProvider`, `subscriptionsProvider` (tautan `family_plan_id`, SUB-032) |
| profil: ubah nama/tz | `meProvider`, lalu semua provider data (nilai turunan tergantung tz) |

**Riverpod 3:** retry otomatis bawaan dibatasi hanya untuk kegagalan jaringan/timeout/`UNAVAILABLE`; error 4xx tidak di-retry (diatur di `ProviderScope(retry: ...)`).

### 2.4 Navigasi dan guard auth
| Route | Layar | Catatan |
|---|---|---|
| `/splash` | Splash | Selama `authStateProvider` belum memancarkan nilai. |
| `/login`, `/login/email` | Login | Satu-satunya route tanpa sesi. |
| `/home` · `/goals` · `/radar` · `/co-save` | 4 tab (shell) | Sesuai bottom nav mockup (HOME/GOALS/RADAR/CO-SAVE). |
| `/goals/new`, `/goals/:goalId`, `/goals/:goalId/edit` | Form, detail + riwayat | Sheet Setor/Tarik dibuka sebagai modal dari layar mana pun. |
| `/radar/new`, `/radar/:subscriptionId/edit` | Form langganan | Edit memakai item dari `listSubscriptions` (tidak ada `GET /subscriptions/{id}` di kontrak). |
| `/radar/family-plan` (+ `/new`, `/:planId/edit`) | Family Plan | Di bawah tab Radar karena mockup memberi tombol "Kembali ke Radar" (`aria-label`) dan `FAMILY PLAN →` di Radar. Home dan Co-Save menautkan ke sini. |
| `/co-save/new`, `/co-save/join?code=`, `/co-save/:vaultId`, `/co-save/:vaultId/invite` | Brankas | `/co-save` menampilkan empty state (0), langsung detail (1), atau daftar (> 1). |
| `/j/:code` | App link VLT-004 | Redirect ke `/co-save/join?code=:code`. |
| `/settings`, `/settings/delete-account` | Profil & Pengaturan | Dibuka dari avatar profil di header (mockup `aria-label="Profil …"`). |

**Redirect (satu fungsi di `core/router.dart`, `refreshListenable` = stream auth):**
1. Auth belum diketahui → `/splash`.
2. Tidak ada sesi dan route bukan `/login*` → `/login?from=<route asal>` (deep link `/j/:code` dan route push tidak hilang).
3. Ada sesi dan route `/login*` → `from` bila ada, selain itu `/home` (AUTH-001, AUTH-002).
4. Setelah login: panggil `getMe` (memicu upsert user, AUTH-004), sinkron tz (AUTH-007), daftar token FCM (AUTH-010). Kegagalan langkah ini tidak memblokir Home.

### 2.5 Strategi cache drift
Pola: **tampilkan cache, lalu refresh di latar** (architecture.md). Tidak ada antrean tulis offline: PRD §5 menyatakan semua penulisan butuh koneksi, dan tidak ada spec yang menuntut sebaliknya.

| Layar | Kunci cache | Dicache? | Catatan |
|---|---|---|---|
| Home | `dashboard` | Ya | Layar pertama < 2 dtk (PRD §6) tercapai dari cache. |
| Goals | `goals` | Ya | |
| Detail target | `goal:{id}`, halaman 1 `goal:{id}:entries` | Ya (halaman 1 saja) | Halaman berikutnya hanya dari jaringan. |
| Radar | `subscriptions` | Ya | Juga sumber data form edit. |
| Co-Save daftar/detail | `vaults`, `vault:{id}`, halaman 1 `vault:{id}:entries` | Ya | |
| Family Plan | `family_plans` | Ya | Tombol LUNAS/BELUM nonaktif selama data berasal dari cache yang belum tersegarkan (periode bisa sudah berganti, FAM-023). |
| Profil | `me` | Ya | |
| Form, sheet, kode undangan baru | — | Tidak | Selalu jaringan. |

- Tabel `cached_responses(key, user_id, json, fetched_at)` dan `prefs(key, value)`. JSON disimpan mentah lalu di-parse dengan model hasil generate, jadi skema cache tidak perlu dimigrasi saat kontrak berubah. Cache yang gagal di-parse dibuang diam-diam.
- Kunci selalu disaring `user_id` aktif. Cache **dihapus seluruhnya** saat keluar, saat hapus akun, dan saat UID berganti.
- Bila refresh gagal dan cache ada: data tetap tampil + banner offline dengan waktu `fetched_at` ([§4.3](#43-copy-indonesia-untuk-pesan-umum)). Bila cache kosong: state error penuh dengan tombol muat ulang.
- Aksi tulis saat offline: tombol tetap aktif, permintaan gagal, tampil pesan "belum tersimpan". Tidak ada percobaan ulang otomatis untuk tulis (mencegah setoran tercatat dua kali).

### 2.6 Penanganan error API
`core/failure.dart` mengubah setiap kegagalan Dio menjadi `ApiFailure` (sealed): `Network`, `Timeout`, `Unauthenticated`, `NotFound`, `Validation(fields)`, `Conflict(code)`, `Forbidden(code)`, `Unavailable`, `Unknown`.

| Kondisi | Perilaku klien |
|---|---|
| Body `{code, message, fields?}` (AUTH-030) | Tampilkan `message` dari server apa adanya (sudah Indonesia). Klien tidak menyimpan salinan pesan per kode, kecuali untuk kasus di bawah. |
| `422 VALIDATION_FAILED` | Peta `fields` → pesan error di bawah field terkait; field yang tidak ada di form (`body`, dll.) → banner di atas form. |
| `422 INSUFFICIENT_SAVED`, `PAYMENT_LABEL_LOOKS_SENSITIVE` | Ditempel ke field `amount` / `payment_label` (bukan banner). |
| `401 UNAUTHENTICATED` | Interceptor memanggil `getIdToken(true)` lalu mengulang request **sekali**. Gagal lagi → keluar (hapus cache, abaikan unregister device yang gagal), ke `/login` dengan pesan sesi berakhir. AUTH-005. |
| `404` di layar detail | Layar "tidak ditemukan" + tombol Kembali, invalidasi daftar terkait (AUTH-031, VLT-008). |
| `409 VAULT_ARCHIVED`, `GOAL_ARCHIVED` | Tampilkan pesan, lalu refresh supaya layar menjadi hanya-baca. |
| `409` lain (`ALREADY_REVERSED`, `PLAN_FULL`, `SLOTS_IN_USE`, `SUBSCRIPTION_ALREADY_LINKED`, `HOST_SLOT`, `HOST_ALWAYS_PAID`, `OWNER_CANNOT_LEAVE`, `VAULT_FULL`, `ENTRY_IS_REVERSAL`) | Pesan server di dialog/snack, lalu refresh data. |
| `403 NOT_ENTRY_OWNER`, `NOT_VAULT_OWNER` | Pesan server. UI seharusnya tidak menawarkan aksi ini (tombol hanya untuk `is_mine` / `my_role = owner`). |
| `422 PERIOD_NOT_CURRENT` | Periode sudah berganti: refresh Family Plan, lalu tampilkan pesan. |
| `503 UNAVAILABLE` | Bukan logout. Banner "layanan gangguan" + retry (backend mengembalikannya saat kunci Google tak terjangkau, 000 design). |
| Tanpa respons (offline, DNS, timeout) | `Network`/`Timeout`, copy klien. |

### 2.7 Uang, tanggal, zona waktu
| Hal | Aturan | Sumber |
|---|---|---|
| Rupiah penuh | `Rp 1.250.000`: spasi setelah `Rp`, titik ribuan, tanpa desimal, `tabular-nums`. Formatter ditulis sendiri (± 20 baris), diuji unit. | glossary §Format |
| Rupiah ringkas | `1,65jt`, `850rb` (kartu anggota VLT-024, ruang sempit). Aturan pembulatan belum ada → [§7](#7-pertanyaan-terbuka-asumsi-dan-selisih-dokumen). | glossary, VLT-024 |
| Input nominal | Keypad angka, format `Rp` langsung saat mengetik, nilai disimpan `int`. Validasi klien = rentang di kontrak (mis. `GoalInput.target_amount` 1.000–10.000.000.000), server tetap penentu. | GOAL-001, T001-12 |
| Persen | Dari server (`percent`), tidak dihitung klien. | P6 |
| Tanggal | `16 Des`, `16 Des 2026`; bulan header `DESEMBER 2026` (SUB-031). Nama bulan Indonesia ditulis di formatter sendiri. Kirim ke API sebagai `YYYY-MM-DD`. | glossary |
| Waktu ledger | `19:40 WIB` dari `occurred_at` (UTC). | glossary, VLT-012 |
| Zona tampilan | `users.tz` (`Me.tz`). Zona Indonesia memakai offset tetap tanpa DST: `Asia/Jakarta`, `Asia/Pontianak` = WIB (+7), `Asia/Makassar` = WITA (+8), `Asia/Jayapura` = WIT (+9). Zona lain memakai zona perangkat (sama dengan `tz` setelah AUTH-007). Dengan begitu tidak perlu basis data tz di app, dan golden test deterministik. | constitution #8 |
| "Hari ini" di klien | Hanya untuk validasi awal tanggal (> hari ini) dan label bulan. Angka hari (`days_left`, `days_until_due`, `period`) selalu dari server. | GOAL-002, SUB-003, FAM-020 |
| Sinkron tz (AUTH-007) | Saat app dibuka/kembali ke depan: ambil nama IANA zona perangkat; bila beda dari `Me.tz` → `updateMe {tz}` diam-diam, lalu invalidasi semua data (backend menjadwal ulang pengingat, SUB-027). Gagal → diam, coba lagi di pembukaan berikutnya. | AUTH-007 |

### 2.8 Push FCM
| Langkah | Perilaku | AC |
|---|---|---|
| Daftar token | Setelah login dan pada `onTokenRefresh`: `registerDevice {fcm_token, platform: android}`. Di Android token tersedia tanpa izin notifikasi, jadi pendaftaran tidak menunggu izin. | AUTH-010 |
| Izin (Android 13+) | **Tidak** diminta saat app dibuka. Setelah `createSubscription` atau `joinVault` pertama yang sukses, bila izin belum diputuskan dan pra-prompt belum pernah tampil: tampilkan kartu pra-izin Bauhaus → "Izinkan" memicu dialog sistem, "Nanti saja" menutup. Status "pernah ditanya" disimpan di `prefs`. | AUTH-012 |
| Saklar notifikasi | Pengaturan → `updateMe {notify_enabled}`. Bila izin OS ditolak, saklar menampilkan keterangan dan tautan ke pengaturan sistem. | AUTH-006, SUB-023 |
| Ketuk push | `getInitialMessage` (app mati) dan `onMessageOpenedApp` (latar) → baca `data.route` → navigasi **hanya** bila cocok dengan whitelist route (`/radar`, `/co-save/:id`, `/home`); selain itu `/home`. | SUB-024 (`/radar`, sudah dikirim backend) |
| Push saat app di depan | Android tidak menampilkan notifikasi FCM di foreground. Tampilkan banner in-app Bauhaus (tanpa paket local notification, ADR-0004); ketuk banner = navigasi yang sama. | ADR-0004 |
| Keluar | `unregisterDevice(token)` **sebelum** `FirebaseAuth.signOut()`; gagal jaringan tidak memblokir keluar. | AUTH-011 |

### 2.9 Lingkungan, konfigurasi, keamanan
**Lingkungan.** Dua product flavor Android, karena proyek Firebase berbeda butuh `google-services.json` berbeda:
| Flavor | applicationId | Firebase | `--dart-define-from-file` | Base URL |
|---|---|---|---|---|
| `dev` | `id.stashly.app.dev` | proyek dev | `env/dev.json` | `http://10.0.2.2:8080/v1` (emulator ke backend lokal; cleartext hanya di flavor ini) |
| `dev` | sama | proyek dev | `env/staging.json` | URL Fly.io staging (diisi setelah T000-46) |
| `prod` | `id.stashly.app` | proyek prod | `env/prod.json` | `https://api.stashly.id/v1` (kontrak `servers`) |

`google-services.json` sudah di-`.gitignore`; diletakkan per flavor di `android/app/src/<flavor>/` secara lokal. `flutter test` tidak membutuhkannya, jadi CI tidak butuh secret Firebase.

**Keamanan:**
- ID token Firebase hanya ada di memori dan diambil dari SDK per request (SDK menyegarkannya). Kode app tidak menulis token ke drift, prefs, atau log. Bila kelak ada rahasia yang harus dipersist, wajib lewat flutter_secure_storage.
- Tidak menyimpan kredensial: password email hanya dikirim ke Firebase SDK, tidak pernah ke backend atau penyimpanan lokal.
- Log: `LogInterceptor` hanya di flavor dev, header `Authorization` disamarkan, body tidak dicatat. Prod: tanpa log request. Tidak ada PII (email, nama, nominal) di log atau pesan error yang dikirim ke mana pun. Tidak ada SDK analytics/crash di MVP (tidak ada di ADR).
- `android:allowBackup="false"`: cache berisi data keuangan pengguna, dan data bisa diambil ulang dari server.
- Rute push dan app link divalidasi dengan whitelist (tidak menavigasi ke path sembarang).
- Field "metode bayar": hint "Contoh: Gopay Auto. Jangan isi nomor kartu atau rekening." + validasi klien pola ≥ 8 digit sebagai umpan balik dini (server tetap penentu, SUB-002).
- HTTPS saja di prod (PRD §6); `network_security_config` mengizinkan cleartext hanya untuk flavor dev.

### 2.10 Paket
**Dari ADR-0001 dan dokumen yang sudah disetujui:**
| Paket | Alasan |
|---|---|
| `flutter_riverpod` 3.x | State (ADR-0001) |
| `go_router` | Navigasi (ADR-0001) |
| `dio`, `retrofit`, `json_annotation`; dev: `swagger_parser`, `retrofit_generator`, `json_serializable`, `build_runner` | Klien API hasil generate (ADR-0001, constitution #6). retrofit/json_serializable adalah keluaran swagger_parser. |
| `drift`, `drift_flutter`; dev: `drift_dev` | Cache baca (ADR-0001) |
| `firebase_core`, `firebase_auth`, `firebase_messaging` | ADR-0002, ADR-0004, diagram architecture.md |
| SDK: `flutter_localizations`, `flutter_test`, `integration_test`; dev: `flutter_lints` (bawaan `flutter create`) | Locale `id`, test |
| `flutter_secure_storage` | Ada di ADR-0001, **ditunda** (lihat §2.1) |

**Usulan paket (butuh persetujuan, alasan wajib di PR):**
| Paket | Untuk | Alternatif tanpa paket |
|---|---|---|
| `flutter_timezone` | Membaca nama IANA zona perangkat untuk AUTH-007. Flutter tidak menyediakannya. | Method channel Kotlin `TimeZone.getDefault().id` (± 15 baris). **Rekomendasi: alternatif ini**, karena Android-only. |
| `share_plus` | Lembar bagikan undangan (VLT-004). | Method channel `Intent.ACTION_SEND` (± 20 baris). Pilih paket bila iOS segera menyusul. |
| `google_sign_in` | Pemilih akun Google native (Credential Manager). | `FirebaseAuth.signInWithProvider(GoogleAuthProvider())` tanpa paket tambahan, alurnya lewat Custom Tab. Keputusan UX → §5.6. |

**Sengaja tidak dipakai:** `google_fonts` (unduh saat runtime, golden tidak deterministik; font dibundel), `flutter_svg` (ikon geometris digambar `CustomPainter`), `intl` langsung (formatter sendiri cukup), `freezed`, `riverpod_generator`, `shared_preferences`/Hive/Isar (preferensi di drift; Isar/Hive ditolak ADR-0001), paket mock (provider di-override dengan fixture).

---

## 3. Design system sebagai komponen (`mobile/lib/ui/`)

### 3.1 Token
Diambil dari [design-system.md](design/design-system.md) (YAML adalah sumber nilai). Tidak ada hex atau angka spacing di luar `tokens.dart` (dicek saat review).
| Kelompok | Token |
|---|---|
| Warna inti | `cobalt #1D4ED8`/on `#FFFFFF`, `signalRed #E63946`/on `#111111`, `cadmium #F4D356`/on `#111111`, `ink #111111`/on `#F4F1EA`, `paper #F4F1EA` (kanvas), `card #FEFCF9` (surface-container-low), `success #157F3D` (cadangan, tidak untuk status bayar) |
| Warna pendukung | `primaryContainer #DCE1FF`, `secondaryContainer #FFDAD8`, `tertiaryContainer #FFF0C5` (sorot H-3, SUB-011), `surfaceContainer #E5E2DB`, `surfaceContainerHigh #D8D4CB`, `onSurfaceVariant #474742`, `outlineVariant #C9C6C0`, `error #BB152C`/on `#FFFFFF` |
| Tipografi | Space Grotesk: `displayLgMobile` 32/36, `headlineLg` 28/32, `headlineMd` 22/26, `titleMd` 16/22, `labelLg` 13/16, `labelSm` 12/16 (Space Grotesk, koreksi design-review). Instrument Sans: `bodyMd` 14/20, `bodySm` 12/16. Space Mono per elemen: countdown `H-3`, kode undangan. Semua angka `FontFeature.tabularFigures()`. |
| Spacing | 4, 8, 12, 16, 24 (`gutterXs..gutterXl`), margin halaman 16, jeda antar modul 12–16 |
| Garis & bentuk | border 2px `ink`; radius 0 (default) atau 2; `full` hanya untuk avatar/aksen geometris |
| Bayangan | keras, blur 0: `shadowLg` offset (4,4), `shadowSm` (2,2), tombol `+` (3,3) |
| Gerak | `stateChange` 100 ms ease-out, `surfaceEnter` 200 ms `cubic(0.2,0,0,1)`, `surfaceExit` 120 ms `cubic(0.3,0,1,1)`. Bila `MediaQuery.disableAnimations` → instan. |
| Aksen data | `Accent` (blue/red/yellow/black) → warna; `Shape` (square/circle/triangle) → bentuk ikon/avatar (kontrak `Accent`, `Shape`; VLT-023) |

### 3.2 Widget
State umum yang berlaku bila relevan: **default**, **pressed** (geser sejauh offset bayangan, bayangan hilang, 100 ms), **disabled** (latar `surfaceContainerHigh`, teks `onSurfaceVariant`, tanpa bayangan, border tetap ink), **loading** (lebar tetap, label diganti 3 kotak berkedip bergantian tanpa gradien, input diblokir), **error** (border dan teks bantu `error #BB152C` + ikon segitiga, bukan hanya warna).

| Widget | Varian | State | Dipakai untuk / AC |
|---|---|---|---|
| `BauButton` | `primary` (cobalt), `danger` (signal red, teks ink), `neutral` (card), `ink` (hitam), ukuran `md` (tinggi 48) / `sm` (visual 32, area sentuh 48) | default, pressed, disabled, loading | CTA, "Setor", "Simpan" |
| `BauIconButton` | `quickAdd` (merah 48×48, bayangan 3px), `plain` | default, pressed, disabled | Tombol `+` di bottom nav (fungsi per tab, design-review) |
| `BauCard` | `flat`, `elevated` (shadowLg), `action` (bisa ditekan), `feature` (blok warna cobalt/kuning/ink) | default, pressed (action), disabled | Semua modul |
| `BauBadge` | warna: netral/cobalt/merah/kuning/ink; bentuk: persegi/lingkaran; font: Grotesk/Mono | — | `2 AKTIF` (GOAL-006, SUB-031), `H-3`/`HARI INI` (SUB-010), `+12% BLN INI`/`BARU` (HOME-003/004), persen |
| `CountdownBadge` | turunan `BauBadge`: merah 0–3, kuning 4–7, netral > 7 | — | SUB-010, HOME-020 |
| `SegmentBar` | `fixed(n: 10)` (GOAL-030), `fixed(n: 5)` (HOME-030), `proportional(members)` (VLT-022) | 0%, sebagian, 100% | Segmen kuning parsial sesuai GOAL-030 |
| `RupiahText` | `full`, `compact`, `signed` (`+Rp 300.000` di ledger) | — | Semua nominal (P4) |
| `StatusToggle` | `paid` (cobalt, "LUNAS"), `unpaid` (signal red, "BELUM"), `host` (label HOST, tidak bisa ditekan) | default, pressed, loading, disabled (cache basi) | FAM-021, FAM-022, FAM-025 |
| `SlotGrid` | sel `paid` / `unpaid` / `empty` (`-`, permukaan netral) | — | FAM-025 |
| `BauTextField` | `text`, `money` (keypad + format Rp), `date` (date picker bertema), `code6` (6 kotak Space Mono, VLT-002) | default, focus (border cobalt + shadowSm), error, disabled | Semua form, `fields` dari 422 |
| `BauSegmented` | 2–3 opsi | selected, unselected, disabled | HARIAN/MINGGUAN (GOAL-024), Setor/Tarik (GOAL-010/011), siklus bulanan/tahunan |
| `BauStepper` | angka 2–10 | min/max disabled | Jumlah slot (FAM-001) |
| `BauSwitch` | on/off kotak | default, disabled | Notifikasi, auto-renew |
| `BauAvatar` | bentuk × aksen + inisial, ukuran 32/40 | — | Anggota brankas (VLT-023), profil |
| `AvatarStack` | maks 4 + `+n` | — | HOME-031 |
| `AccentShape` | ikon target/langganan dari `Accent` + `Shape` | — | Kartu target, baris radar |
| `BauBottomNav` | 4 tab + tombol `+` tengah | aktif (latar kuning, mockup), tidak aktif | Shell |
| `BauAppBar` | wordmark STASHLY + avatar profil, atau judul + kembali | — | Semua layar |
| `BauSheet` | bottom sheet dengan pegangan persegi | enter/exit sesuai token gerak | Setor/Tarik, quick action, pra-izin |
| `BauDialog` | `confirm`, `destructive` (tombol aksi merah), `typeToConfirm` (ketik `HAPUS`) | — | §4.2 |
| `BauBanner` | `info` (kuning), `error` (merah, teks ink), `offline` (ink), `success` (cobalt) | dapat ditutup | Banner H-3 (HOME-020), offline, error |
| `BauToast` | `success`, `error` | auto hilang 4 dtk, live region | Umpan balik setelah aksi |
| `SkeletonBlock` | blok datar `surfaceContainer` | statis (tanpa shimmer) | State loading (screen-inventory) |
| `EmptyState` | ilustrasi geometris + judul + isi + CTA | — | HOME-033 dan layar daftar |
| `LedgerRow` | `deposit`, `withdrawal`, `reversal`, `reversed` (dicoret + label "DIBATALKAN") | — | GOAL-013, VLT-012 |

### 3.3 Aturan status yang konsisten
| Status | Tampilan | Teks wajib | Sumber |
|---|---|---|---|
| LUNAS | latar cobalt, teks putih | "LUNAS" | FAM-025, design-system "Components" |
| BELUM | latar signal red, teks ink | "BELUM" | FAM-025 |
| Slot kosong | latar netral `surfaceContainer`, `-` | "-" (screen reader: "Slot kosong") | FAM-025 |
| HOST | latar ink, teks paper, tanpa toggle | "HOST" | FAM-022, design-review #10 |
| H-0..3 / H-4..7 / > 7 | merah / kuning / netral | `HARI INI` atau `H-n` | SUB-010 |
| Hijau `success` | tidak dipakai untuk status bayar | — | design-review §Token |

### 3.4 Koreksi dari design-review yang wajib diikuti
Mockup di `docs/design/mockups/` sudah dikoreksi; implementasi mengikuti mockup terkoreksi, bukan file asli. Yang paling mudah terlewat saat membangun widget: LUNAS/BELUM biru/merah di sel dan tombol (#9), host tanpa toggle (#10), `+ Isi Slot` bukan `+ Undang` (#11), bar brankas proporsional (#12), satu sumber nama `display_name` (#13), pemilih target simulasi (#14), `label-sm` = Space Grotesk, hex `success` = `#157F3D`, efek tekan `Transform.translate` + bayangan hilang, tinggi layar mengikuti `SafeArea` + padding bawah 72 + inset (bukan `min-h-[884px]`).

### 3.5 Aksesibilitas (WCAG 2.1 AA)
**Kontras (dihitung dengan rumus luminans relatif WCAG):**
| Pasangan | Rasio | Teks normal (4,5) | Teks besar / non-teks (3,0) | Keputusan |
|---|---|---|---|---|
| ink di paper `#111`/`#F4F1EA` | 16,7 | lolos | lolos | Teks utama |
| ink di card `#FEFCF9` | 18,4 | lolos | lolos | |
| `onSurfaceVariant #474742` di paper / card / tertiaryContainer | 8,3 / 9,1 / 8,2 | lolos | lolos | Teks sekunder |
| ink di kuning `#F4D356` | 12,9 | lolos | lolos | Banner H-3, nav aktif |
| kuning di ink | 12,9 | lolos | lolos | Label strip hitam Home |
| putih di cobalt | 6,7 | lolos | lolos | LUNAS, tombol primary |
| paper di cobalt | 5,9 | lolos | lolos | |
| ink di signal red | **4,53** | lolos tipis | lolos | BELUM, badge H-3 merah. **Koreksi:** design-review menulis ± 5,4:1; nilai sebenarnya 4,53:1. Jangan menurunkan ukuran/tebal teks di atas merah di bawah `labelSm` 12/700. |
| putih di cobalt `success` | 5,1 | lolos | lolos | Cadangan |
| putih di `error #BB152C` | 6,5 | lolos | lolos | |
| `error #BB152C` di paper / card | 5,7 / 6,3 | lolos | lolos | **Warna untuk teks error dan nilai negatif**, bukan signal red |
| cobalt di paper | 5,9 | lolos | lolos | Tautan (`LIHAT SEMUA`, `KELOLA`) |
| putih di signal red | 4,2 | **gagal** | lolos | Dilarang untuk teks; pakai `on-signal-red` ink |
| signal red di paper / card | 3,7 / 4,1 | **gagal** | lolos | Jangan untuk teks; boleh untuk blok berbingkai |
| ink di cobalt | 2,8 | **gagal** | **gagal** | Dilarang; di atas cobalt selalu putih/paper |
| putih di kuning | 1,5 | **gagal** | **gagal** | Dilarang |
| kuning di paper / card | 1,3 / 1,4 | **gagal** | **gagal** | Segmen kuning (GOAL-030) dan aksen kuning **wajib** berbingkai ink 2px supaya batasnya terlihat (1.4.11) |
| `outlineVariant #C9C6C0` di paper | 1,5 | **gagal** | **gagal** | Hanya pemisah dekoratif; batas input selalu ink 2px |

**Target sentuh.** Minimal 48×48 dp (pedoman Android; lebih ketat dari PRD §6 yang menyebut ≥ 44 px), jarak antar target ≥ 8 dp. Elemen mockup yang visualnya lebih kecil tetap ukurannya, tetapi area sentuhnya diperluas: tombol LUNAS/BELUM (± 28 dp tinggi di mockup), avatar profil (40 dp), aksi "Batalkan" di baris ledger, `+ Setor` di kartu target, tautan `LIHAT SEMUA`/`KELOLA`. Diuji dengan `meetsGuideline(androidTapTargetGuideline)` di widget test.

**Screen reader (TalkBack).**
- Kartu digabung menjadi satu node (`MergeSemantics`) dengan label lengkap, mis. "Laptop Baru, 65 persen, terkumpul Rp 7.800.000 dari Rp 12.000.000, kurang Rp 4.200.000, 170 hari lagi".
- Tombol ikon wajib label, mengikuti `aria-label` mockup: "Tambah Target Baru", "Tambah Langganan Baru", "Tambah Transaksi Cepat", "Profil {nama}", "Kembali ke Radar".
- `H-3` dibacakan "3 hari lagi"; `HARI INI` "jatuh tempo hari ini". Kode undangan dibacakan per karakter. `1,65jt` dibacakan nominal penuh.
- Judul bagian `Semantics(header: true)`; toggle dan segmented mengumumkan `selected`/`toggled`; `StatusToggle` mengumumkan "Nadia, iuran Rp 46.500, LUNAS. Ketuk dua kali untuk ubah ke BELUM".
- Toast dan error form memakai live region supaya diumumkan.

**Ukuran font sistem.** Tidak ada tinggi tetap pada wadah teks; teks boleh membungkus. Golden dibuat pada skala 1,0 dan 1,3 (checklist rilis menguji 130%), dan widget test smoke pada 2,0 memastikan tidak ada overflow. Label bottom nav dibatasi maksimal 1,3× supaya nav tetap 72 dp; konten lain tidak dibatasi. Nominal hero tidak dikecilkan dengan `FittedBox`, tetapi boleh pindah baris.

**Jangan hanya mengandalkan warna.** LUNAS/BELUM selalu bertuliskan teks; countdown selalu angka; sel `SlotGrid` membutuhkan penanda non-warna (lihat blocker desain D-11); segmen per anggota (VLT-022) dipasangkan dengan kartu anggota yang memuat nama dan nominal; error form memakai ikon + teks, bukan hanya border merah.

**Lain-lain.** Fokus terlihat (outline cobalt 2px) untuk navigasi keyboard/switch access; urutan fokus mengikuti urutan visual; `disableAnimations` dihormati.

---

## 4. Inventaris layar dan status desain

### 4.1 Tabel layar
Desain: **ADA** = mockup ada; **VARIAN** = mockup ada, varian state belum; **BELUM ADA** = belum didesain ([screen-inventory](design/screen-inventory.md)). Prioritas mengikuti screen-inventory (P0 = M0/M1, P1 = M2).

| # | Layar | Fitur / AC | Desain | Endpoint (`operationId`) | State wajib | Prio |
|---|---|---|---|---|---|---|
| L1 | Splash | AUTH-005 | BELUM ADA | — | loading | P0 |
| L2 | Login (Google, email) | AUTH-001, AUTH-002 | BELUM ADA | Firebase; lalu `getMe` | loading, error Firebase | P0 |
| L3 | Form email masuk/daftar/lupa password | AUTH-002 | BELUM ADA | Firebase | error per field, sukses kirim email reset | P0 |
| L4 | Home | HOME-001..004, 010..012, 020..022, 030..033 | VARIAN [home.html](design/mockups/home.html) | `getDashboard` | skeleton, empty per bagian (HOME-033), error, offline, tanpa banner (HOME-022), `BARU` vs `+x%` | P0 |
| L5 | Quick action sheet (tombol `+` Home) | HOME-033 (screen-inventory) | BELUM ADA | — (navigasi) | 3 aksi; aksi brankas disembunyikan bila 0 brankas | P1 |
| L6 | Goals + modul simulasi | GOAL-003, 006, 020..025, 030, 031 | VARIAN [goals.html](design/mockups/goals.html) | `listGoals` | skeleton, empty (0 target), error, `reached`, `overdue` | P0 |
| L7 | Form target baru/edit | GOAL-001, 002, 004 | BELUM ADA | `createGoal`, `updateGoal` | validasi 422 `fields`, menyimpan | P0 |
| L8 | Sheet Setor/Tarik target | GOAL-010, 011 | BELUM ADA | `createGoalEntry` | `INSUFFICIENT_SAVED`, `GOAL_ARCHIVED`, sukses | P0 |
| L9 | Detail target + riwayat | GOAL-005, 012, 013 | BELUM ADA | `getGoal`, `listGoalEntries`, `reverseGoalEntry`, `archiveGoal` | riwayat kosong, muat halaman berikut, `ALREADY_REVERSED`, 404 | P1 |
| L10 | Radar | SUB-003, 010..012, 030..032 | VARIAN [radar.html](design/mockups/radar.html) | `listSubscriptions` | skeleton, empty, error, `HARI INI` | P0 |
| L11 | Form langganan baru/edit + arsip | SUB-001, 002, 004, 005; FAM-002 | BELUM ADA | `createSubscription`, `updateSubscription`, `archiveSubscription` | `PAYMENT_LABEL_LOOKS_SENSITIVE`, 422 `amount` saat tertaut plan | P0 |
| L12 | Pra-izin notifikasi | AUTH-012 | BELUM ADA | (`registerDevice` sudah di login) | izinkan, nanti, ditolak permanen | P0 |
| L13 | Co-Save: empty / daftar (> 1) | VLT-001..003, HOME-031 | BELUM ADA | `listVaults` | 0, 1 (langsung detail), > 1 | P1 |
| L14 | Detail brankas | VLT-007, 012, 020..024 | VARIAN [co-save.html](design/mockups/co-save.html) | `getVault`, `listVaultEntries` | 1 anggota, diarsipkan (hanya-baca), tercapai 100%, 404 | P1 |
| L15 | Buat brankas | VLT-001 | BELUM ADA | `createVault` | 422 | P1 |
| L16 | Gabung via kode | VLT-002, 003 | BELUM ADA | `joinVault` | `INVITE_NOT_FOUND`, `VAULT_FULL`, sudah anggota (sukses) | P1 |
| L17 | Bagikan undangan | VLT-004, 005 | BELUM ADA | `getVault` (`invite_code`), `regenerateInviteCode` | owner vs anggota, `VAULT_ARCHIVED` | P1 |
| L18 | Sheet setor brankas + batalkan | VLT-010, 011, 013 | BELUM ADA | `createVaultEntry`, `reverseVaultEntry` | `VAULT_ARCHIVED`, `NOT_ENTRY_OWNER`, `ALREADY_REVERSED` | P1 |
| L19 | Menu brankas (kode baru, arsip, keluar) | VLT-005..007 | BELUM ADA | `regenerateInviteCode`, `archiveVault`, `leaveVault` | `OWNER_CANNOT_LEAVE`, `NOT_VAULT_OWNER` | P1 |
| L20 | Family Plan | FAM-012, 020..025 | VARIAN [family-plan.html](design/mockups/family-plan.html) | `listFamilyPlans`, `setPaymentStatus` | empty (belum ada plan), `HOST_ALWAYS_PAID`, `PERIOD_NOT_CURRENT` | P1 |
| L21 | Form family plan + hapus | FAM-001, 002, 005, 007 | ADA [family-plan-forms.html](design/mockups/family-plan-forms.html) | `createFamilyPlan`, `updateFamilyPlan`, `deleteFamilyPlan`, `listSubscriptions` (pilihan) | `SUBSCRIPTION_ALREADY_LINKED`, `SLOTS_IN_USE`, 404 | P1 |
| L22 | Isi/ubah/kosongkan slot | FAM-004, 006 | ADA [family-plan-forms.html](design/mockups/family-plan-forms.html) | `addFamilyPlanMember`, `renameFamilyPlanMember`, `removeFamilyPlanMember` | `PLAN_FULL`, `HOST_SLOT` | P1 |
| L23 | Profil & Pengaturan | AUTH-006, 007, 011 | ADA [profile.html](design/mockups/profile.html) | `getMe`, `updateMe`, `unregisterDevice` | 422 nama, izin OS ditolak | P0 |
| L24 | Hapus akun (ketik HAPUS) | AUTH-020, 021 | ADA [profile.html](design/mockups/profile.html) | `deleteMe` | menghapus, gagal, sukses → login | P0 |
| L25 | State umum (loading, error jaringan, offline, 404) | — | ADA [states.html](design/mockups/states.html) | — | — | P0 |
| L26 | Ikon aplikasi, splash, feature graphic | PRD §8 | ADA [brand.html](design/mockups/brand.html), [brand/](design/brand/) | — | — | P0 (M3) |

### 4.2 Blocker desain (harus siap sebelum layar dikerjakan)
| ID | Kebutuhan dari desainer | Memblokir | Fase |
|---|---|---|---|
| D-01 | Komponen dasar yang belum ada di mockup: input teks (default/fokus/error/disabled), tombol disabled & loading, dialog, bottom sheet, toast, skeleton, empty state | widget `lib/ui/` | 0 |
| D-02 | **Terpenuhi:** [states.html](design/mockups/states.html). State umum: loading, error jaringan, offline + cache, 404 | L25, semua layar | 0 |
| D-03 | Splash + Login + form email (masuk/daftar/lupa password) | L1–L3 | 1 |
| D-04 | **Terpenuhi:** [profile.html](design/mockups/profile.html). Profil & Pengaturan + Hapus akun (dampak ke brankas bersama, ketik `HAPUS`) | L23–L24 | 1 |
| D-05 | Pra-izin notifikasi | L12 | 1 (dipakai Fase 3) |
| D-06 | Form target (keypad, Rp live, tanggal, aksen + bentuk, pratinjau simulasi) + sheet Setor/Tarik + detail target & riwayat (aksi Batalkan, arsip) | L7–L9 | 2 |
| D-07 | Varian Goals: 0 target, tercapai, lewat tanggal | L6 | 2 |
| D-08 | Form langganan (siklus, auto-renew, hint metode bayar) + varian Radar 0 langganan & `HARI INI` | L10–L11 | 3 |
| D-09 | Varian Home: pengguna baru (empty per bagian), tanpa banner, `BARU` + quick action sheet | L4–L5 | 4 / 7 |
| D-10 | Co-Save: empty/daftar, buat, gabung (6 kotak), bagikan, menu owner/anggota, sheet setor, varian 1 anggota / arsip / 100% | L13–L19 | 5 |
| D-11 | **Terpenuhi:** [family-plan-forms.html](design/mockups/family-plan-forms.html). Family Plan: empty, form plan (pilih langganan, stepper), isi/ubah slot, konfirmasi hapus plan/kosongkan slot; **penanda non-warna pada sel `SlotGrid`** (mis. sel BELUM bergaris diagonal) | L20–L22 | 6 |
| D-12 | Target sentuh: konfirmasi bahwa area sentuh 48 dp untuk tombol LUNAS/BELUM, avatar, dan "Batalkan" tidak mengubah tata letak mockup | L14, L20 | 0 |
| D-13 | **Terpenuhi:** [brand.html](design/mockups/brand.html) + SVG di [design/brand/](design/brand/). Ikon aplikasi dan feature graphic | L26 | 7 |

Layar boleh mulai dibangun **logikanya** (provider, test unit) sebelum desain siap, tetapi tidak di-merge sebagai layar final tanpa desain. Golden test baru dibuat setelah desain disetujui.

### 4.3 Pola UX umum
| Pola | Aturan |
|---|---|
| Empty state (HOME-033) | Struktur: apa ini + kenapa kosong + aksi pertama. Bagian tidak disembunyikan. Satu CTA utama per empty state. |
| Konfirmasi destruktif | `BauDialog.destructive`: judul menyebut objek, isi menyebut akibat, tombol berlabel aksi ("Hapus plan", bukan "OK"), tombol batal "Batal". Hapus akun memakai `typeToConfirm` (`HAPUS`, kontrak `Confirm`). Berlaku untuk: hapus akun, hapus plan, kosongkan slot, arsip target/langganan/brankas, keluar brankas, buat kode undangan baru (kode lama tidak berlaku, VLT-005), batalkan setoran. |
| Umpan balik setelah aksi | Toast singkat yang menyebut hasil ("Setoran Rp 50.000 tercatat."). Tombol masuk state loading selama request; tidak bisa ditekan dua kali. Layar asal ter-refresh lewat invalidasi. |
| Form | Validasi klien sama dengan kontrak (panjang, rentang) saat submit dan setelah field ditinggalkan; error server 422 dipetakan dari `fields` ke field; fokus pindah ke field error pertama; tombol simpan aktif kecuali sedang menyimpan. |
| Hanya-baca | Brankas diarsipkan: semua aksi tulis disembunyikan, banner "Brankas ini sudah diarsipkan" (VLT-007). |
| Pull to refresh | Semua layar daftar; indikator Bauhaus (bukan `RefreshIndicator` Material bawaan). |

**Copy Indonesia untuk pesan umum.** Sapaan **"Anda"**, mengikuti pesan server (mis. "Periksa kembali isian Anda." di backend). Pola error: apa yang terjadi + cara memperbaiki.
| Situasi | Copy | Aksi |
|---|---|---|
| Offline, ada cache | "Offline. Menampilkan data terakhir ({16 Des, 19:40})." | — |
| Offline, tanpa cache | "Data belum bisa dimuat. Periksa koneksi internet, lalu coba lagi." | "Muat ulang" |
| Tulis gagal karena offline | "Tidak ada koneksi. Perubahan belum tersimpan. Coba lagi setelah tersambung." | "Coba lagi" |
| Timeout | "Server terlalu lama merespons. Coba lagi sebentar lagi." | "Coba lagi" |
| `503 UNAVAILABLE` | pesan server; cadangan: "Layanan sedang gangguan. Data Anda aman. Coba lagi beberapa menit lagi." | "Coba lagi" |
| Sesi berakhir | "Sesi Anda berakhir. Masuk lagi untuk melanjutkan." | "Masuk" |
| 404 di detail | "Data ini tidak ditemukan. Mungkin sudah dihapus atau Anda bukan anggotanya." | "Kembali" |
| Form 422 (ringkasan) | pesan server ("Periksa kembali isian Anda.") + pesan per field | — |
| Login gagal | "Email atau password salah." / "Email ini sudah terdaftar. Coba masuk." / "Password minimal 8 karakter." (AUTH-002) | — |
| Sukses setor/tarik | "Setoran Rp {n} tercatat." / "Penarikan Rp {n} tercatat." | — |
| Sukses batalkan | "Setoran dibatalkan. Saldo sudah diperbarui." | — |
| Empty Goals | "Belum ada target. Buat target pertama, dan Stashly menghitung berapa yang perlu Anda sisihkan per hari." | "+ Buat target" |
| Empty Radar | "Belum ada langganan. Catat langganan Anda supaya diingatkan 3 hari sebelum terpotong." | "+ Tambah langganan" |
| Empty Co-Save | "Belum ada brankas bareng. Buat brankas dan undang teman, atau gabung dengan kode undangan." | "Buat brankas" / "Gabung pakai kode" |
| Empty Family Plan | "Belum ada family plan. Catat siapa saja yang patungan dan siapa yang sudah lunas bulan ini." | "+ Buat plan" |
| Pra-izin notifikasi | Judul "Nyalakan pengingat?" Isi "Stashly mengirim notifikasi 3 hari sebelum langganan terpotong dan saat teman setor ke brankas." | "Izinkan" / "Nanti saja" |
| Hapus akun | Judul "Hapus akun dan semua data?" Isi menyebut: target, langganan, family plan terhapus; setoran di brankas bersama tetap tercatat sebagai "Anggota terhapus" (AUTH-020); kepemilikan brankas pindah ke anggota terlama (AUTH-021). "Tindakan ini tidak bisa dibatalkan. Ketik HAPUS untuk melanjutkan." | "Hapus akun" / "Batal" |

---

## 5. Rencana pengerjaan bertahap

### 5.1 Urutan dan alasan
```
Fase 0 Rangka ─► Fase 1 Fondasi ─► Fase 2 Goals ─► Fase 3 Radar ─► Fase 4 Home (personal)
                                                                         │
                                  Fase 7 Home lengkap + rilis ◄─ Fase 6 Family Plan ◄─ Fase 5 Co-Save
```
| Urutan | Alasan dari dependensi |
|---|---|
| Goals sebelum Radar | Murni personal, tanpa push; membangun pola yang dipakai ulang semua fitur (form + 422 `fields`, sheet setoran, ledger ber-cursor, cache). Dibutuhkan integration test alur inti. |
| Radar setelah Goals | Menambah push (izin kontekstual AUTH-012, ketuk push SUB-024). SUB-032 (pintasan plan) ditunda ke Fase 6 karena tautan plan baru bisa dibuat di sana. |
| Home setelah Goals + Radar | `getDashboard` hanya agregasi; tile dan CTA Home menautkan ke layar yang harus sudah ada. Sesuai PRD M1 "005 (bagian personal)". |
| Co-Save sebelum Family Plan | Lebih berisiko (multi-pengguna, app link `/j/{code}`, push setoran, AUTH-012 kedua), jadi dikerjakan lebih awal di M2. Family Plan hanya host, tanpa jaringan sosial. |
| Home lengkap terakhir | HOME-031/032 dan quick action butuh Co-Save dan Family Plan. |

Pemetaan ke PRD §8: Fase 0–1 = M0, Fase 2–4 = M1, Fase 5–7 = M2 + persiapan M3.

### 5.2 Rincian fase
**Definisi selesai umum (berlaku di setiap fase):** `flutter analyze` tanpa isu; `flutter test` hijau di CI; setiap AC "the app" yang dicakup punya ≥ 1 test yang namanya memuat ID AC; golden layar baru disetujui desainer; target sentuh dan label semantik dicek di widget test; commit memakai trailer `Refs: <ID>`; task dicentang di `tasks.md`.

| Fase | Task | Isi | Selesai bila (tambahan) | Risiko |
|---|---|---|---|---|
| **0 Rangka** | T000-40, T000-41 | `flutter create` di `mobile/` (`id.stashly.app`, minSdk 24, target 36), flavor dev/prod, `analysis_options.yaml` (flutter_lints + `strict-casts`, `strict-raw-types`), struktur folder §2.2, font dibundel, `tokens.dart`, tema, widget §3.2, ikon `CustomPainter`. CI: job `mobile` di [ci.yml](../.github/workflows/ci.yml) (Flutter 3.50.3 dipin, `pub get`, `build_runner build -d`, cek `git diff --exit-code` untuk kode hasil generate, `analyze`, `test`). | Widget + golden tiap komponen (SegmentBar 0/45/65/100%, testing-strategy); test kontras token; CI mobile hijau. | Golden beda antara Windows (dev) dan Linux (CI); lisensi font (OFL, cek). Mitigasi golden di §6. |
| **1 Fondasi** | T000-42, T000-43, T000-44, T000-45 (+ T000-46 sebagai prasyarat dari backend) | Klien API generate (`lib/api/`), Dio + interceptor token/401, `ApiFailure`, formatter (Rp, tanggal, tz, countdown), drift cache + prefs, router + guard + shell 4 tab (layar tab masih kerangka), login Google/email, `getMe` + sinkron tz, token FCM + whitelist route push, Profil & Pengaturan, keluar, hapus akun. | Kriteria keluar PRD M0: login → profil tampil di HP asli terhadap staging. Test: AUTH-001/002 (guard), AUTH-005 (401 → refresh → retry sekali), AUTH-007, AUTH-010, AUTH-011 (urutan unregister → signOut), AUTH-020 (dialog `HAPUS`). | swagger_parser vs OpenAPI 3.1 (`type: [string, 'null']`, `allOf` pada `Goal`/`Subscription`/`VaultDetail`): spike di awal fase. Bila generator gagal, perbaikan dilakukan lewat opsi generator, **bukan** mengubah kontrak tanpa spec (AGENTS.md). Desain D-03/D-04 belum ada. |
| **2 Goals** | T001-10..14 | Layar Goals, modul simulasi (toggle tersimpan, pemilih target), form, sheet Setor/Tarik, detail + riwayat + batalkan + arsip. | Test GOAL-006, 022..025, 030, 031, 001/002/004 (validasi klien + 422), 010..013; golden T001-14 (2 target, 0 target, tercapai). | D-06/D-07. Input nominal Rp live (kursor, hapus) rawan bug: test unit tersendiri. |
| **3 Radar** | T002-10, T002-11, T002-12, T002-13 | Layar Radar, form + arsip, pra-izin notifikasi pertama kali, ketuk push → `/radar`. | Test SUB-010..012, 031, 001/002/004/005, 024, AUTH-012; golden T002-13 (4 baris, empty). Push H-3 diterima di HP asli (PRD M1). | D-05/D-08. Perilaku izin berbeda antar versi Android (13 vs 15/16): checklist manual. |
| **4 Home (personal)** | T005-10 (bagian personal), T005-11, T005-12 (empty state personal) | Hero total, strip beban, banner H-3, tile target, empty state target/langganan. | Test HOME-002, 004, 012, 020..022, 030, 033 (bagian personal). Golden acuan + pengguna baru. | Kartu brankas/plan di Home tampil empty state dengan CTA yang menunjuk fitur yang belum ada → sembunyikan CTA itu sampai Fase 5/6 (feature flag sederhana di kode, dihapus di Fase 7). |
| **5 Co-Save** | T003-10..14 | Daftar/detail, bar proporsional, kartu anggota, ledger, buat, gabung, bagikan, app link `/j/{code}`, sheet setor + batalkan, menu owner/anggota. | Test VLT-004 (teks bagikan), 022, 024, 010/011 (tombol batalkan hanya `is_mine`), 005..007; golden T003-14 (4 anggota, 1 anggota, tercapai). | App link butuh `assetlinks.json` di domain `stashly.id` (belum ada). Push setoran butuh backend T003-05 (belum selesai) dan `route` untuk brankas. Lihat §7. |
| **6 Family Plan** | T004-10..13, T002-10 (SUB-032) | Layar plan, `StatusToggle` + `SlotGrid`, form plan (pilih langganan), isi/ubah/kosongkan slot, hapus plan, pintasan `PATUNGAN n/m` di Radar. | Test FAM-012, 020..022, 025, 001/002/005, 004/006, SUB-032; golden T004-13. | Status dikirim sebagai `PUT` status tujuan dengan `period` dari respons, bukan toggle (004 design). Backend T004-05 (test otorisasi) belum tercentang. |
| **7 Home lengkap + rilis** | T005-10 (HOME-031, 032), T005-12 (quick action), T005-13 | Kartu brankas, pintasan family plan, quick action sheet, integration test alur inti, audit aksesibilitas (TalkBack, font 130%), checklist manual testing-strategy, ikon aplikasi. | Golden T005-13 lengkap; integration test hijau terhadap staging; `ac-coverage` tanpa ID app yang tertinggal (wajib sebelum M3). | Skrip `scripts/ac-coverage` belum ada di repo (dirujuk testing-strategy dan architecture). |

### 5.3 Pembagian kerja dan bagian yang perlu review lebih dalam
| Bagian | Kenapa perlu dirancang/di-review lebih dalam |
|---|---|
| Spike generator klien (awal Fase 1) | Kompatibilitas OpenAPI 3.1 menentukan semua kode data. |
| Interceptor auth + guard + hapus akun | Salah urutan = sesi bocor antar akun atau token device tertinggal (AUTH-005, AUTH-011, AUTH-020). |
| Lapisan cache + pemisahan per `user_id` | Risiko privasi: data akun A tampil untuk akun B. |
| Push: whitelist route, pra-izin, foreground | Inti nilai produk (H-3), sulit diuji otomatis. |
| Input nominal Rupiah + formatter | Bug uang tampil (P4). |
| Widget `StatusToggle`/`SlotGrid` + aksesibilitas | Aturan warna FAM-025 + non-warna. |
| Layar statis (Radar, Family Plan, Home) | Cukup review biasa setelah widget dasar stabil; cocok untuk dikerjakan paralel. |

### 5.4 Prasyarat dari luar mobile
| Prasyarat | Dibutuhkan oleh |
|---|---|
| T000-46 staging Fly.io + proyek Firebase dev (Auth Google/email + FCM) | Fase 1 (uji di HP asli), integration test |
| T003-05 notifikasi brankas + `route` brankas | Fase 5 (ketuk push brankas) |
| `assetlinks.json` di `https://stashly.id/.well-known/` + halaman unduh `/j/{code}` | Fase 5 (VLT-004) |
| T004-05 test otorisasi family plan | Fase 6 (bukan blocker UI, tapi blocker M2) |
| `scripts/ac-coverage` | Fase 7 |

### 5.5 Risiko lintas fase
| Risiko | Mitigasi |
|---|---|
| Desain belum siap (21 dari 26 layar BELUM ADA) | Blocker D-01..D-13 dikirim ke desainer sekarang, berurutan sesuai fase. |
| Kontrak berubah setelah klien di-generate | CI regenerate + `git diff --exit-code`; perubahan kontrak tetap lewat spec. |
| Firebase Google Sign-In butuh SHA-1/SHA-256 tiap keystore | Catat langkah di `mobile/README.md` saat Fase 1. |
| Golden rapuh | §6: font dibundel, jam dan tz di-override, Linux CI sebagai acuan. |

### 5.6 Keputusan yang butuh persetujuan
| # | Keputusan | Usulan |
|---|---|---|
| K1 | Google Sign-In: `google_sign_in` (pemilih akun native) atau `signInWithProvider` (tanpa paket) | `signInWithProvider` dulu; ganti bila tester mengeluhkan alur Custom Tab. |
| K2 | `flutter_timezone` atau method channel untuk AUTH-007 | Method channel (Android-only). |
| K3 | `share_plus` atau method channel untuk VLT-004 | Method channel; paket bila iOS segera. |
| K4 | flutter_secure_storage ditunda (tidak ada rahasia yang dipersist app) | Tunda, catat di ADR-0001 bila disetujui. |
| K5 | Date picker: Material bertema Bauhaus vs kalender kustom | Material bertema untuk MVP (fungsi aksesibilitas bawaan). |
| K6 | Sapaan "Anda" (konsisten dengan pesan server) | "Anda". |
| K7 | Target sentuh 48 dp (lebih ketat dari PRD 44 px) | 48 dp; ubah PRD §6. |
| K8 | Kode hasil generate (`lib/api/`, `*.g.dart`) di-commit | Ya, dengan cek drift di CI. |
| K9 | Lupa password (screen-inventory) padahal tidak tertulis di AUTH-002 | Masukkan (fitur bawaan Firebase, tanpa backend), tambahkan ke spec bila disetujui. |
| K10 | Fixture golden 4 anggota: tambah anggota ke `reference.sql` atau JSON tulisan tangan | Lihat §7 Q4. |

---

## 6. Strategi test mobile
Selaras [testing-strategy.md](testing-strategy.md). Tidak menguji kode hasil generate (`lib/api/`).

| Jenis | Cakupan | Contoh nama (memuat ID AC) |
|---|---|---|
| Unit Dart | Formatter: `Rp 1.250.000`, `1,65jt`, `16 Des`, `DESEMBER 2026`, `19:40 WIB`, `H-3`/`HARI INI`; pemetaan `ApiFailure`; pemetaan `fields` 422; whitelist route push; aturan pemilih target default | `test('SUB-010 H-0 tampil HARI INI')`, `test('GOAL-025 default target days_left terkecil yang on_track')` |
| Widget komponen `lib/ui/` | Border 2px, bayangan, state tekan (translate + bayangan hilang), disabled, loading; SegmentBar 0/45/65/100%; target sentuh; semantik | `testWidgets('GOAL-030 bar 10 segmen 65% = 6 penuh + 1 kuning')`, `testWidgets('FAM-025 LUNAS cobalt BELUM merah')` |
| Widget layar | Provider di-override dengan fixture JSON; navigasi, empty state, error, invalidasi setelah aksi (API palsu di level provider) | `testWidgets('HOME-033 empty state menampilkan tombol buat target')`, `testWidgets('AUTH-011 unregister device sebelum signOut')` |
| Golden | 5 layar × (data acuan + empty), ditambah varian di `tasks.md`: T001-14, T002-13, T003-14, T004-13, T005-13 | `goldens/home_home_001_reference.png` |
| Integration (`integration_test/`) | Satu alur: daftar email → buat target → setor → Home berubah → hapus akun (pembersihan). Emulator, backend staging, email acak per run, dijalankan sebelum rilis (bukan per PR). | `AUTH-002 GOAL-001 GOAL-010 HOME-001 alur inti` |

**Data golden dari `reference.sql`.** [`backend/tests/fixtures/reference.sql`](../backend/tests/fixtures/reference.sql) adalah SQL dengan tanggal relatif `now()`. Usulan: satu test backend (diabaikan secara default, dijalankan manual) yang memuat seed, memanggil `getDashboard`, `listGoals`, `listSubscriptions`, `getVault`, `listVaultEntries`, `listFamilyPlans` sebagai Raka, lalu menulis JSON ke `mobile/test/fixtures/reference/`. JSON di-commit dan hanya diperbarui dengan sengaja. Angka yang wajib muncul di golden Home: `total_savings` **Rp 14.850.000**, `monthly_net_burn` **Rp 143.400**, `daily_target` **Rp 75.000**; di Radar `monthly_gross` **Rp 340.900** dan `4 AKTIF`; di Goals Laptop Baru **65%**, Rp 25.000/hari, Dana Darurat **45%**, Rp 50.000/hari; Family Plan Netflix `4/4` 1 BELUM, Spotify `5/6` 2 BELUM, iuran Rp 46.500 dan Rp 14.500. Golden test juga meng-assert angka ini sebagai teks (bukan hanya piksel).

**Determinisme golden:**
- Font Space Grotesk, Instrument Sans, Space Mono dibundel di `assets/fonts/` dan dimuat di `test/flutter_test_config.dart` (tanpa font Ahem, tanpa `google_fonts`).
- Jam tidak pernah dibaca langsung: `nowProvider` di-override ke tanggal tetap yang sesuai fixture. Zona tampilan tetap `Asia/Jakarta` (offset tetap +7, §2.7), jadi tidak tergantung TZ mesin CI.
- Ukuran permukaan tetap 390×844 logis (grid design-system), `devicePixelRatio` 1, locale `id`, `textScaler` 1,0 (dan 1,3 untuk varian font besar), animasi dimatikan.
- Golden diberi tag `golden`. Acuan piksel dibuat dan diverifikasi di Linux (CI). Di Windows lokal, jalankan `flutter test --exclude-tags golden`; pembaruan acuan lewat job CI manual yang mengunggah PNG sebagai artifact.

---

## 7. Pertanyaan terbuka, asumsi, dan selisih dokumen

### 7.1 [NEEDS CLARIFICATION]
| # | Pertanyaan | Usulan sementara |
|---|---|---|
| Q1 | [NEEDS CLARIFICATION: push setoran brankas (VLT-030) dan target tercapai (VLT-031) membuka layar mana? Renderer belum ada (T003-05).] | `route = /co-save/{vault_id}`, ditambahkan ke whitelist. |
| Q2 | [NEEDS CLARIFICATION: siapa yang meng-host `https://stashly.id/j/{code}` dan `/.well-known/assetlinks.json` (VLT-004)? Backend hanya menyajikan `/hapus-akun` dan `/privasi`; kontrak memakai `api.stashly.id`.] | Halaman statis di domain `stashly.id`; sampai siap, bagikan teks berisi kode saja dan alur "Gabung pakai kode". |
| Q3 | [NEEDS CLARIFICATION: bagaimana anggota membuka brankas yang sudah diarsipkan (VLT-007 hanya-baca)? `listVaults` hanya mengembalikan brankas aktif.] | MVP: brankas arsip tidak bisa dibuka lagi dari daftar; hanya-baca berlaku untuk layar yang sedang terbuka atau cache. |
| Q4 | [NEEDS CLARIFICATION: golden "4 anggota" (T003-14) tidak bisa dari `reference.sql`, yang hanya punya 3 anggota (Raka, Nadia, Dimas) dengan total Rp 2.650.000, sedangkan mockup 4 anggota Rp 6.600.000 (66%).] | Tambah anggota ke-4 dan setoran di `reference.sql` supaya cocok mockup (tidak mengubah angka Home Raka), atau JSON varian tulisan tangan. |
| Q5 | [NEEDS CLARIFICATION: aturan pembulatan format ringkas `1,65jt`/`850rb` (VLT-024, glossary): dibulatkan ke bawah atau terdekat, berapa desimal, kapan `rb` vs `jt`?] | Ke bawah, maksimal 2 desimal, tanpa nol di belakang (`1,5jt`); `< 1.000.000` → `rb`; `≥ 1.000.000.000` → `M`. |
| Q6 | [NEEDS CLARIFICATION: singkatan zona untuk `tz` di luar Indonesia (glossary hanya menyebut "sesuai users.tz").] | Tampilkan `GMT+n`. |
| Q7 | [NEEDS CLARIFICATION: staging memakai proyek Firebase dev atau proyek tersendiri?] | Proyek dev (flavor dev + `env/staging.json`). |
| Q8 | [NEEDS CLARIFICATION: tombol `Patungan` di Co-Save membuka Family Plan (003 design), padahal keduanya tidak berhubungan secara data. Tetap dipertahankan?] | Pertahankan sesuai design.md; tinjau setelah closed test. |
| Q9 | [NEEDS CLARIFICATION: target tombol `KELOLA` di bagian Brankas Bareng Home.] | `/co-save`. |
| Q10 | [NEEDS CLARIFICATION: setelah hapus akun berhasil, apakah perlu layar konfirmasi sebelum kembali ke Login?] | Toast "Akun Anda sudah dihapus." lalu `/login`. |

### 7.2 Asumsi
- Pesan `message` dan `fields` dari server selalu berbahasa Indonesia dan layak ditampilkan langsung (AUTH-030; dicek pada contoh di `backend/src/goals/service.rs` dan modul brankas).
- `getIdToken()` Firebase cukup untuk AUTH-005; tidak ada refresh token yang dikelola app.
- Pengguna mengubah `display_name` hanya lewat Profil; nama slot host di Family Plan mengikuti otomatis (004 design).
- Tidak ada layar web; halaman `/hapus-akun` dan `/privasi` hanya ditautkan dari Pengaturan.

### 7.3 Selisih antar dokumen (spec dan kontrak menang)
| # | Selisih | Sikap |
|---|---|---|
| S1 | design-review: kontras ink di signal red ± 5,4:1; hitungan WCAG: 4,53:1 | Tetap lolos AA; koreksi angka di design-review saat dokumen itu disentuh berikutnya. |
| S2 | PRD §6: target sentuh ≥ 44 px; rencana ini 48 dp | K7. |
| S3 | `reference.sql` vs mockup: brankas 3 anggota/26% vs 4/66%; nama anggota family plan Dewi/Budi/Sari/Tono vs Nadia/Bima/Siti/Bagas; banner H-3 Netflix H-2 vs Spotify H-3; `payment_label` kosong vs "Gopay Auto"; pertumbuhan ± 0% vs `+12%`; nama plan "Netflix" vs "Netflix Premium" | Golden mengikuti fixture (angka uang acuan sama: 14.850.000, 143.400, 75.000, 340.900). Mockup tetap acuan tampilan, bukan data. |
| S4 | Tidak ada `GET /subscriptions/{id}` di kontrak | Form edit memakai item dari `listSubscriptions`; tidak perlu endpoint baru. |
| S5 | architecture.md menyebut `ui/` berisi "ikon SVG" | Ikon geometris digambar `CustomPainter` (tanpa `flutter_svg`); bentuknya tetap sama. |
| S6 | testing-strategy dan architecture menyebut `scripts/ac-coverage` | Selesai: dijalankan di CI dengan `--strict`. |
