-- Data acuan Home (docs/specs/005-home-dashboard/design.md). Semua tanggal relatif terhadap
-- "hari ini" di Asia/Jakarta supaya angkanya stabil kapan pun test dijalankan.
-- Pengguna utama: firebase_uid 'raka'. Angka yang diharapkan:
--   total_savings 14.850.000, monthly_gross 340.900, monthly_net_burn 143.400, daily_target 75.000.

INSERT INTO users (id, firebase_uid, display_name) VALUES
  ('01900000-0000-7000-8000-000000000001', 'raka',  'Raka'),
  ('01900000-0000-7000-8000-000000000002', 'nadia', 'Nadia'),
  ('01900000-0000-7000-8000-000000000003', 'dimas', 'Dimas');

-- Target pribadi (simpanan dari satu setoran masing-masing)
INSERT INTO goals (id, user_id, name, target_amount, target_date, accent, shape) VALUES
  ('01900000-0000-7000-8000-0000000000a1', '01900000-0000-7000-8000-000000000001', 'Laptop Baru',
   12000000, (now() AT TIME ZONE 'Asia/Jakarta')::date + 169, 'blue', 'square'),
  ('01900000-0000-7000-8000-0000000000a2', '01900000-0000-7000-8000-000000000001', 'Dana Darurat',
   12000000, (now() AT TIME ZONE 'Asia/Jakarta')::date + 131, 'red', 'circle');
INSERT INTO goal_deposits (id, goal_id, user_id, kind, amount, occurred_at) VALUES
  ('01900000-0000-7000-8000-0000000000b1', '01900000-0000-7000-8000-0000000000a1', '01900000-0000-7000-8000-000000000001', 'deposit', 7800000, now() - interval '70 days'),
  ('01900000-0000-7000-8000-0000000000b2', '01900000-0000-7000-8000-0000000000a2', '01900000-0000-7000-8000-000000000001', 'deposit', 5400000, now() - interval '70 days');

-- Brankas bareng: kontribusi Raka 1.650.000
INSERT INTO vaults (id, name, target_amount, target_date, invite_code, created_by) VALUES
  ('01900000-0000-7000-8000-0000000000c1', 'Liburan Bareng Bali', 10000000,
   (now() AT TIME ZONE 'Asia/Jakarta')::date + 90, 'BAL2K9', '01900000-0000-7000-8000-000000000001');
INSERT INTO vault_members (vault_id, user_id, role, accent, shape, joined_at) VALUES
  ('01900000-0000-7000-8000-0000000000c1', '01900000-0000-7000-8000-000000000001', 'owner',  'blue',   'square', now() - interval '60 days'),
  ('01900000-0000-7000-8000-0000000000c1', '01900000-0000-7000-8000-000000000002', 'member', 'red',    'circle', now() - interval '59 days'),
  ('01900000-0000-7000-8000-0000000000c1', '01900000-0000-7000-8000-000000000003', 'member', 'yellow', 'triangle', now() - interval '58 days');
INSERT INTO vault_deposits (id, vault_id, user_id, kind, amount, occurred_at) VALUES
  ('01900000-0000-7000-8000-0000000000d1', '01900000-0000-7000-8000-0000000000c1', '01900000-0000-7000-8000-000000000001', 'deposit', 1650000, now() - interval '40 days'),
  ('01900000-0000-7000-8000-0000000000d2', '01900000-0000-7000-8000-0000000000c1', '01900000-0000-7000-8000-000000000002', 'deposit', 1000000, now() - interval '30 days');

-- Langganan Radar (Netflix jatuh tempo 2 hari lagi → banner H-3)
INSERT INTO subscriptions (id, user_id, name, amount, cycle, next_due_date, due_day, accent) VALUES
  ('01900000-0000-7000-8000-0000000000e1', '01900000-0000-7000-8000-000000000001', 'Spotify Family', 86900,  'monthly', (now() AT TIME ZONE 'Asia/Jakarta')::date + 15, EXTRACT(day FROM (now() AT TIME ZONE 'Asia/Jakarta')::date + 15), 'black'),
  ('01900000-0000-7000-8000-0000000000e2', '01900000-0000-7000-8000-000000000001', 'Netflix',        186000, 'monthly', (now() AT TIME ZONE 'Asia/Jakarta')::date + 2,  EXTRACT(day FROM (now() AT TIME ZONE 'Asia/Jakarta')::date + 2),  'red'),
  ('01900000-0000-7000-8000-0000000000e3', '01900000-0000-7000-8000-000000000001', 'Google One',     43000,  'monthly', (now() AT TIME ZONE 'Asia/Jakarta')::date + 20, EXTRACT(day FROM (now() AT TIME ZONE 'Asia/Jakarta')::date + 20), 'blue'),
  ('01900000-0000-7000-8000-0000000000e4', '01900000-0000-7000-8000-000000000001', 'iCloud+',        25000,  'monthly', (now() AT TIME ZONE 'Asia/Jakarta')::date + 25, EXTRACT(day FROM (now() AT TIME ZONE 'Asia/Jakarta')::date + 25), 'yellow');

-- Family plan: Spotify 5/6 (2 belum), Netflix 4/4 (1 belum)
INSERT INTO family_plans (id, host_id, subscription_id, name, price, total_slots) VALUES
  ('01900000-0000-7000-8000-0000000000f1', '01900000-0000-7000-8000-000000000001', '01900000-0000-7000-8000-0000000000e1', 'Spotify Family', 86900,  6),
  ('01900000-0000-7000-8000-0000000000f2', '01900000-0000-7000-8000-000000000001', '01900000-0000-7000-8000-0000000000e2', 'Netflix',        186000, 4);
INSERT INTO family_plan_members (id, plan_id, slot_no, display_name, is_host) VALUES
  ('01900000-0000-7000-8000-000000000101', '01900000-0000-7000-8000-0000000000f1', 1, 'Raka',  true),
  ('01900000-0000-7000-8000-000000000102', '01900000-0000-7000-8000-0000000000f1', 2, 'Dewi',  false),
  ('01900000-0000-7000-8000-000000000103', '01900000-0000-7000-8000-0000000000f1', 3, 'Budi',  false),
  ('01900000-0000-7000-8000-000000000104', '01900000-0000-7000-8000-0000000000f1', 4, 'Sari',  false),
  ('01900000-0000-7000-8000-000000000105', '01900000-0000-7000-8000-0000000000f1', 5, 'Tono',  false),
  ('01900000-0000-7000-8000-000000000111', '01900000-0000-7000-8000-0000000000f2', 1, 'Raka',  true),
  ('01900000-0000-7000-8000-000000000112', '01900000-0000-7000-8000-0000000000f2', 2, 'Dewi',  false),
  ('01900000-0000-7000-8000-000000000113', '01900000-0000-7000-8000-0000000000f2', 3, 'Budi',  false),
  ('01900000-0000-7000-8000-000000000114', '01900000-0000-7000-8000-0000000000f2', 4, 'Sari',  false);
INSERT INTO family_plan_payments (member_id, period, status)
SELECT m, to_char(now() AT TIME ZONE 'Asia/Jakarta', 'YYYY-MM'), 'paid' FROM (VALUES
  ('01900000-0000-7000-8000-000000000102'::uuid), ('01900000-0000-7000-8000-000000000103'::uuid),
  ('01900000-0000-7000-8000-000000000112'::uuid), ('01900000-0000-7000-8000-000000000113'::uuid)
) AS t(m);
