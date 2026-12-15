# 002 — Tasks

## Backend
- [x] T002-01 Fungsi murni: `days_until_due`, `monthly_equivalent`, `advance_due_date`, `reminder_due_at`, dan validasi label — SUB-002, SUB-025, SUB-030
- [x] T002-02 CRUD + archive + list dengan total — SUB-001, SUB-003, SUB-004, SUB-005, SUB-030
- [x] T002-03 Penjadwalan reminder di create/update/archive — SUB-020, SUB-021
- [x] T002-04 Pengiriman `subscription_due` lewat loop job: payload, skip bila notif mati — SUB-022, SUB-023, SUB-024
- [x] T002-05 Rollover harian `auto_renew` dan arsip otomatis — SUB-025, SUB-026
- [x] T002-06 Test integrasi idempotensi: dua worker paralel → tepat satu push (FCM di-mock) — SUB-022
- [x] T002-07 Jadwal ulang pengingat saat `tz` pengguna berubah — SUB-027
- [x] T002-08 Hari tagih jangkar `due_day`: migrasi + isi data lama, `advance_due_date`/`roll_forward` dari jangkar, set saat create/PATCH tanggal — SUB-028

## Mobile
- [x] T002-10 Layar Radar sesuai mockup — SUB-010, SUB-011, SUB-012, SUB-031, SUB-032
- [ ] T002-11 Form Tambah/Edit Langganan + arsip — SUB-001, SUB-002, SUB-004, SUB-005
- [ ] T002-12 Ketuk push → buka Radar (deep link `/radar`) — SUB-024
- [ ] T002-13 Golden test Radar (4 baris, empty state)
