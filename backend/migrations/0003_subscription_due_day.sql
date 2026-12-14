-- SUB-028: hari tagih jangkar (hari dalam bulan yang dipilih pengguna). Perpanjangan otomatis
-- menghitung tanggal berikutnya dari jangkar ini, dibatasi akhir bulan, supaya 31 Jan → 28 Feb
-- → 31 Mar (bukan terjebak di 28). Diset dari next_due_date saat dibuat dan saat pengguna
-- mengubah tanggal tagih; rollover tidak mengubahnya.
ALTER TABLE subscriptions ADD COLUMN due_day smallint;
-- Data lama: jangkar terbaik yang diketahui adalah hari dari tanggal tagih saat ini.
UPDATE subscriptions SET due_day = EXTRACT(day FROM next_due_date)::smallint;
ALTER TABLE subscriptions
    ALTER COLUMN due_day SET NOT NULL,
    ADD CONSTRAINT subscriptions_due_day_check CHECK (due_day BETWEEN 1 AND 31);
