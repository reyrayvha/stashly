-- Skema awal Stashly MVP. Ringkasan: docs/data-model.md
-- Konvensi: uuid v7 dibuat di Rust, uang BIGINT Rupiah, waktu timestamptz, enum = text + CHECK.

CREATE TABLE users (
    id              uuid PRIMARY KEY,
    firebase_uid    text NOT NULL UNIQUE,
    display_name    text NOT NULL CHECK (char_length(display_name) BETWEEN 1 AND 24),
    email           text,
    tz              text NOT NULL DEFAULT 'Asia/Jakarta',
    notify_enabled  boolean NOT NULL DEFAULT true,
    created_at      timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE devices (
    id            uuid PRIMARY KEY,
    user_id       uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    fcm_token     text NOT NULL UNIQUE,
    platform      text NOT NULL CHECK (platform IN ('android', 'ios')),
    last_seen_at  timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX devices_user_idx ON devices (user_id);

-- ---------- 001 Target pribadi ----------
CREATE TABLE goals (
    id             uuid PRIMARY KEY,
    user_id        uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    name           text NOT NULL CHECK (char_length(name) BETWEEN 1 AND 40),
    target_amount  bigint NOT NULL CHECK (target_amount BETWEEN 1000 AND 10000000000),
    target_date    date NOT NULL,
    accent         text NOT NULL CHECK (accent IN ('blue', 'red', 'yellow', 'black')),
    shape          text NOT NULL CHECK (shape IN ('square', 'circle', 'triangle')),
    archived_at    timestamptz,
    created_at     timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX goals_user_active_idx ON goals (user_id) WHERE archived_at IS NULL;

CREATE TABLE goal_deposits (
    id           uuid PRIMARY KEY,
    goal_id      uuid NOT NULL REFERENCES goals(id) ON DELETE CASCADE,
    user_id      uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    kind         text NOT NULL CHECK (kind IN ('deposit', 'withdrawal', 'reversal')),
    amount       bigint NOT NULL CHECK (amount > 0),
    reverses_id  uuid UNIQUE REFERENCES goal_deposits(id),
    note         text CHECK (char_length(note) <= 80),
    occurred_at  timestamptz NOT NULL DEFAULT now(),
    CHECK ((kind = 'reversal') = (reverses_id IS NOT NULL))
);
CREATE INDEX goal_deposits_goal_idx ON goal_deposits (goal_id, occurred_at DESC);

-- ---------- 002 Radar langganan ----------
CREATE TABLE subscriptions (
    id             uuid PRIMARY KEY,
    user_id        uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    name           text NOT NULL CHECK (char_length(name) BETWEEN 1 AND 40),
    amount         bigint NOT NULL CHECK (amount BETWEEN 1000 AND 100000000),
    cycle          text NOT NULL CHECK (cycle IN ('monthly', 'yearly')),
    next_due_date  date NOT NULL,
    payment_label  text CHECK (char_length(payment_label) <= 24),
    accent         text NOT NULL CHECK (accent IN ('blue', 'red', 'yellow', 'black')),
    auto_renew     boolean NOT NULL DEFAULT true,
    archived_at    timestamptz,
    created_at     timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX subscriptions_due_idx ON subscriptions (next_due_date) WHERE archived_at IS NULL;
CREATE INDEX subscriptions_user_idx ON subscriptions (user_id);

-- ---------- 003 Brankas bareng ----------
CREATE TABLE vaults (
    id             uuid PRIMARY KEY,
    name           text NOT NULL CHECK (char_length(name) BETWEEN 1 AND 40),
    target_amount  bigint NOT NULL CHECK (target_amount BETWEEN 10000 AND 10000000000),
    target_date    date NOT NULL,
    invite_code    char(6) NOT NULL UNIQUE CHECK (invite_code ~ '^[A-HJ-NP-Z2-9]{6}$'),
    created_by     uuid REFERENCES users(id) ON DELETE SET NULL,
    archived_at    timestamptz,
    created_at     timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE vault_members (
    vault_id   uuid NOT NULL REFERENCES vaults(id) ON DELETE CASCADE,
    user_id    uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    role       text NOT NULL CHECK (role IN ('owner', 'member')),
    accent     text NOT NULL CHECK (accent IN ('blue', 'red', 'yellow', 'black')),
    shape      text NOT NULL CHECK (shape IN ('square', 'circle', 'triangle')),
    joined_at  timestamptz NOT NULL DEFAULT now(),
    PRIMARY KEY (vault_id, user_id)
);
CREATE INDEX vault_members_user_idx ON vault_members (user_id);
-- Tepat satu owner per brankas
CREATE UNIQUE INDEX vault_one_owner_idx ON vault_members (vault_id) WHERE role = 'owner';

CREATE TABLE vault_deposits (
    id           uuid PRIMARY KEY,
    vault_id     uuid NOT NULL REFERENCES vaults(id) ON DELETE CASCADE,
    -- Satu-satunya pengecualian CASCADE: ledger grup tetap utuh saat akun dihapus (AUTH-020)
    user_id      uuid REFERENCES users(id) ON DELETE SET NULL,
    kind         text NOT NULL CHECK (kind IN ('deposit', 'reversal')),
    amount       bigint NOT NULL CHECK (amount > 0),
    reverses_id  uuid UNIQUE REFERENCES vault_deposits(id),
    note         text CHECK (char_length(note) <= 80),
    occurred_at  timestamptz NOT NULL DEFAULT now(),
    CHECK ((kind = 'reversal') = (reverses_id IS NOT NULL))
);
CREATE INDEX vault_deposits_vault_idx ON vault_deposits (vault_id, occurred_at DESC);

-- ---------- 004 Family plan ----------
CREATE TABLE family_plans (
    id               uuid PRIMARY KEY,
    host_id          uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    subscription_id  uuid UNIQUE REFERENCES subscriptions(id) ON DELETE SET NULL,
    name             text NOT NULL CHECK (char_length(name) BETWEEN 1 AND 40),
    price            bigint NOT NULL CHECK (price BETWEEN 1000 AND 10000000),
    total_slots      smallint NOT NULL CHECK (total_slots BETWEEN 2 AND 10),
    created_at       timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX family_plans_host_idx ON family_plans (host_id);

CREATE TABLE family_plan_members (
    id            uuid PRIMARY KEY,
    plan_id       uuid NOT NULL REFERENCES family_plans(id) ON DELETE CASCADE,
    slot_no       smallint NOT NULL CHECK (slot_no BETWEEN 1 AND 10),
    display_name  text NOT NULL CHECK (char_length(display_name) BETWEEN 1 AND 24),
    is_host       boolean NOT NULL DEFAULT false,
    UNIQUE (plan_id, slot_no)
);
CREATE UNIQUE INDEX family_plan_one_host_idx ON family_plan_members (plan_id) WHERE is_host;

CREATE TABLE family_plan_payments (
    member_id   uuid NOT NULL REFERENCES family_plan_members(id) ON DELETE CASCADE,
    period      char(7) NOT NULL CHECK (period ~ '^\d{4}-(0[1-9]|1[0-2])$'),
    status      text NOT NULL CHECK (status IN ('paid', 'unpaid')),
    updated_at  timestamptz NOT NULL DEFAULT now(),
    PRIMARY KEY (member_id, period)
);

-- ---------- Outbox notifikasi (ADR-0004) ----------
CREATE TABLE reminders (
    id        uuid PRIMARY KEY,
    user_id   uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    kind      text NOT NULL CHECK (kind IN ('subscription_due', 'vault_deposit', 'vault_reached')),
    ref_id    uuid NOT NULL,
    due_at    timestamptz NOT NULL,
    sent_at   timestamptz,
    outcome   text CHECK (outcome IN ('sent', 'skipped', 'failed')),
    attempts  smallint NOT NULL DEFAULT 0,
    UNIQUE (user_id, kind, ref_id, due_at)
);
CREATE INDEX reminders_pending_idx ON reminders (due_at) WHERE sent_at IS NULL;

-- Retry penghapusan user Firebase setelah baris users terhapus (AUTH-022). Sengaja tanpa FK.
CREATE TABLE pending_firebase_deletions (
    firebase_uid  text PRIMARY KEY,
    attempts      smallint NOT NULL DEFAULT 0,
    created_at    timestamptz NOT NULL DEFAULT now()
);
