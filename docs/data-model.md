# Data model

Ringkasan skema. **Sumber kebenaran adalah `backend/migrations/*.sql`**. Dokumen ini diperbarui di PR yang sama dengan perubahan migrasi.

Konvensi:
- PK `uuid` (v7, dibuat di Rust).
- Nominal `BIGINT` Rupiah.
- Waktu `timestamptz`, tanggal kalender `date`.
- Enum ditulis sebagai `text` + `CHECK`, supaya migrasi mudah.
- Semua FK ke `users` memakai `ON DELETE CASCADE`, supaya hapus akun ikut membersihkan datanya.

```mermaid
erDiagram
  users ||--o{ devices : has
  users ||--o{ goals : owns
  goals ||--o{ goal_deposits : records
  users ||--o{ subscriptions : owns
  users ||--o{ vault_members : joins
  vaults ||--o{ vault_members : has
  vaults ||--o{ vault_deposits : records
  users ||--o{ family_plans : hosts
  subscriptions |o--o| family_plans : "linked (optional)"
  family_plans ||--o{ family_plan_members : slots
  family_plan_members ||--o{ family_plan_payments : "status per period"
  users ||--o{ reminders : receives
```

## Tabel

### users
| Kolom | Tipe | Catatan |
|---|---|---|
| id | uuid PK | |
| firebase_uid | text UNIQUE NOT NULL | `sub` dari ID token |
| display_name | text NOT NULL | Ditampilkan di brankas, mis. "Nadia" |
| email | text | Dari token, boleh null |
| tz | text NOT NULL DEFAULT 'Asia/Jakarta' | Nama zona IANA |
| notify_enabled | boolean NOT NULL DEFAULT true | Saklar global push |
| created_at | timestamptz NOT NULL DEFAULT now() | |

### devices
`id`, `user_id → users`, `fcm_token text UNIQUE`, `platform text CHECK (platform IN ('android','ios'))`, `last_seen_at`.

### goals (Target Pribadi)
| Kolom | Tipe | Catatan |
|---|---|---|
| id, user_id | uuid | |
| name | text NOT NULL | 1–40 karakter |
| target_amount | bigint NOT NULL CHECK (> 0) | |
| target_date | date NOT NULL | Harus > hari ini saat dibuat |
| accent | text NOT NULL | `blue\|red\|yellow\|black` |
| shape | text NOT NULL | `square\|circle\|triangle` (ikon Bauhaus) |
| archived_at | timestamptz | Arsip menggantikan hapus |
| created_at | timestamptz | |

### goal_deposits (append-only)
| Kolom | Tipe | Catatan |
|---|---|---|
| id, goal_id, user_id | uuid | |
| kind | text CHECK IN ('deposit','withdrawal','reversal') | |
| amount | bigint NOT NULL CHECK (> 0) | Selalu positif. Tanda ditentukan oleh `kind` |
| reverses_id | uuid NULL → goal_deposits | Wajib bila `kind = 'reversal'` |
| note | text NULL | ≤ 80 karakter |
| occurred_at | timestamptz NOT NULL DEFAULT now() | |

`saved = Σdeposit − Σwithdrawal − Σreversal(signed sesuai baris yang dibalik)`. Nilainya tidak boleh negatif, dan ini divalidasi di service.

### subscriptions (Radar)
| Kolom | Tipe | Catatan |
|---|---|---|
| id, user_id | uuid | |
| name | text NOT NULL | "Netflix" |
| amount | bigint NOT NULL CHECK (> 0) | Tagihan penuh per siklus |
| cycle | text CHECK IN ('monthly','yearly') | |
| next_due_date | date NOT NULL | Tanggal auto-debit berikutnya |
| due_day | smallint NOT NULL CHECK (1..31) | Hari tagih jangkar (SUB-028). Internal, tidak ada di API |
| payment_label | text NULL | Label bebas: "Gopay Auto", "BCA Debit". **Bukan** nomor kartu/rekening |
| accent | text NOT NULL | |
| auto_renew | boolean NOT NULL DEFAULT true | |
| archived_at | timestamptz NULL | |

### vaults (Brankas Bareng)
`id`, `name`, `target_amount bigint > 0`, `target_date date`, `invite_code char(6) UNIQUE` (A–Z dan 2–9, tanpa O/0/I/1), `created_by → users`, `created_at`, `archived_at`.

### vault_members
`vault_id`, `user_id`, `role CHECK IN ('owner','member')`, `accent`, `shape`, `joined_at`. PK `(vault_id, user_id)`. Maksimal 12 anggota per brankas.

### vault_deposits (append-only)
`id`, `vault_id`, `user_id NULL → users ON DELETE SET NULL` (**satu-satunya pengecualian dari CASCADE**: ledger grup tetap utuh, tampil sebagai "Anggota terhapus"), `kind CHECK IN ('deposit','reversal')`, `amount > 0`, `reverses_id`, `note`, `occurred_at`. Reversal hanya boleh dibuat oleh pemilik setoran yang dibalik.

### family_plans
| Kolom | Tipe | Catatan |
|---|---|---|
| id | uuid | |
| host_id | uuid → users | Pengguna yang mencatat |
| subscription_id | uuid NULL UNIQUE → subscriptions | Bila host juga melacak tagihannya di Radar |
| name | text NOT NULL | "Netflix Premium" |
| price | bigint NOT NULL > 0 | Harga per bulan |
| total_slots | smallint CHECK 2–10 | |

### family_plan_members
`id`, `plan_id`, `slot_no smallint` (1..total_slots), `display_name text`, `is_host boolean`, `UNIQUE(plan_id, slot_no)`. Tepat satu baris `is_host = true` per plan. Anggota **tidak harus** pengguna Stashly.

### family_plan_payments
`member_id`, `period char(7)` (`'2026-12'`), `status CHECK IN ('paid','unpaid')`, `updated_at`. PK `(member_id, period)`. Bila baris tidak ada, statusnya `unpaid`. Host selalu dianggap `paid`.

### reminders (outbox notifikasi)
| Kolom | Tipe | Catatan |
|---|---|---|
| id, user_id | uuid | Penerima |
| kind | text CHECK IN ('subscription_due','vault_deposit','vault_reached') | |
| ref_id | uuid | subscription_id / vault_deposit_id / vault_id |
| due_at | timestamptz NOT NULL | Kapan dikirim |
| sent_at | timestamptz NULL | Terisi saat diproses (terkirim atau dilewati) |
| outcome | text NULL CHECK IN ('sent','skipped','failed') | `skipped` bila notifikasi mati/langganan diarsip (SUB-023) |
| attempts | smallint DEFAULT 0 | Setelah 5 percobaan → `failed` |
| | UNIQUE (user_id, kind, ref_id, due_at) | Idempotensi |

Index: `reminders (due_at) WHERE sent_at IS NULL`. Isi push dirender saat dikirim, supaya selalu memakai data terbaru.

### pending_firebase_deletions
`firebase_uid text PK`, `attempts smallint`, `created_at`. Dipakai untuk retry penghapusan user Firebase setelah baris `users` dihapus (AUTH-022). Tabel ini tidak punya FK, sengaja.

## Nilai turunan (tidak disimpan)
| Nilai | Rumus | Spec |
|---|---|---|
| saved goal / vault | jumlah ledger | GOAL-010, VLT-020 |
| simulasi harian/mingguan | glossary#pembulatan | GOAL-020.. |
| `monthly_gross` | Σ ekuivalen bulanan langganan aktif | SUB-030 |
| `monthly_net_burn` | gross − Σ iuran anggota non-host dari plan yang terhubung | HOME-010 |
| pertumbuhan bulan ini | (total sekarang − total di awal bulan) / total awal bulan | HOME-003 |
