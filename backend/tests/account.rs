//! AUTH-020 (hapus akun + data), AUTH-021 (pindah owner brankas), dan pencatatan AUTH-022.

mod common;

use axum::{
    body::Body,
    http::{Method, Request, header},
};
use common::*;
use http_body_util::BodyExt;
use serde_json::{Value, json};
use sqlx::PgPool;
use stashly_api::app;
use tower::ServiceExt;
use uuid::Uuid;

const RAKA: Uuid = Uuid::from_u128(0xA);
const SITI: Uuid = Uuid::from_u128(0xB);
const BIMA: Uuid = Uuid::from_u128(0xC);
const DEWI: Uuid = Uuid::from_u128(0xD);
const VAULT_BALI: Uuid = Uuid::from_u128(0x50); // owner Raka; anggota Siti (lama), Bima (baru)
const VAULT_SOLO: Uuid = Uuid::from_u128(0x51); // owner Raka sendirian
const VAULT_SITI: Uuid = Uuid::from_u128(0x52); // owner Siti; Raka anggota biasa

async fn delete_me(db: &PgPool, uid: &str, body: Option<Value>) -> (u16, Value) {
    let mut req = Request::builder()
        .method(Method::DELETE)
        .uri("/v1/me")
        .header(
            header::AUTHORIZATION,
            format!("Bearer {}", sign(&claims(uid))),
        );
    let body = match body {
        Some(b) => {
            req = req.header(header::CONTENT_TYPE, "application/json");
            Body::from(b.to_string())
        }
        None => Body::empty(),
    };
    let res = app(state(db.clone()))
        .oneshot(req.body(body).unwrap())
        .await
        .unwrap();
    let status = res.status().as_u16();
    let bytes = res.into_body().collect().await.unwrap().to_bytes();
    (
        status,
        serde_json::from_slice(&bytes).unwrap_or(Value::Null),
    )
}

async fn confirm(db: &PgPool, uid: &str) -> u16 {
    delete_me(db, uid, Some(json!({ "confirm": "HAPUS" })))
        .await
        .0
}

async fn count(db: &PgPool, sql: &'static str) -> i64 {
    sqlx::query_scalar(sql).fetch_one(db).await.unwrap()
}

/// Raka punya semua jenis data. Siti punya data sendiri yang tidak boleh tersentuh.
async fn seed(db: &PgPool) {
    // Aman: hanya konstanta UUID milik test ini yang diformat ke SQL.
    sqlx::raw_sql(sqlx::AssertSqlSafe(format!(
        "INSERT INTO users (id, firebase_uid, display_name) VALUES
             ('{RAKA}', 'uid-raka', 'Raka'), ('{SITI}', 'uid-siti', 'Siti'),
             ('{BIMA}', 'uid-bima', 'Bima'), ('{DEWI}', 'uid-dewi', 'Dewi');
         INSERT INTO devices (id, user_id, fcm_token, platform) VALUES
             ('{}', '{RAKA}', 'token-raka-satu', 'android'), ('{}', '{SITI}', 'token-siti-satu', 'android');
         INSERT INTO goals (id, user_id, name, target_amount, target_date, accent, shape) VALUES
             ('{}', '{RAKA}', 'Laptop', 4200000, '2027-06-01', 'blue', 'square'),
             ('{}', '{SITI}', 'Liburan', 3000000, '2027-06-01', 'red', 'circle');
         INSERT INTO goal_deposits (id, goal_id, user_id, kind, amount)
             SELECT gen_random_uuid(), id, user_id, 'deposit', 50000 FROM goals;
         INSERT INTO subscriptions (id, user_id, name, amount, cycle, next_due_date, due_day, accent) VALUES
             ('{}', '{RAKA}', 'Netflix', 186000, 'monthly', '2026-12-16', 16, 'red'),
             ('{}', '{SITI}', 'Spotify', 54990, 'monthly', '2026-12-20', 20, 'blue');
         INSERT INTO reminders (id, user_id, kind, ref_id, due_at) VALUES
             ('{}', '{RAKA}', 'subscription_due', '{}', now()), ('{}', '{SITI}', 'subscription_due', '{}', now());
         INSERT INTO family_plans (id, host_id, name, price, total_slots) VALUES ('{}', '{RAKA}', 'Spotify Family', 86900, 6);
         INSERT INTO family_plan_members (id, plan_id, slot_no, display_name, is_host)
             SELECT gen_random_uuid(), id, 1, 'Raka', true FROM family_plans;
         INSERT INTO family_plan_payments (member_id, period, status)
             SELECT id, '2026-12', 'paid' FROM family_plan_members;

         INSERT INTO vaults (id, name, target_amount, target_date, invite_code, created_by) VALUES
             ('{VAULT_BALI}', 'Bali 2027', 12000000, '2027-08-01', 'K7M2QX', '{RAKA}'),
             ('{VAULT_SOLO}', 'Solo', 1000000, '2027-08-01', 'ABCDEF', '{RAKA}'),
             ('{VAULT_SITI}', 'Kost', 5000000, '2027-08-01', 'GHJKLM', '{SITI}');
         INSERT INTO vault_members (vault_id, user_id, role, accent, shape, joined_at) VALUES
             ('{VAULT_BALI}', '{RAKA}', 'owner',  'blue',   'square', '2026-01-01'),
             ('{VAULT_BALI}', '{BIMA}', 'member', 'yellow', 'circle', '2026-03-01'),
             ('{VAULT_BALI}', '{SITI}', 'member', 'red',    'circle', '2026-02-01'),
             ('{VAULT_SOLO}', '{RAKA}', 'owner',  'blue',   'square', '2026-01-01'),
             ('{VAULT_SITI}', '{SITI}', 'owner',  'red',    'circle', '2026-01-01'),
             ('{VAULT_SITI}', '{RAKA}', 'member', 'blue',   'square', '2026-02-01');
         INSERT INTO vault_deposits (id, vault_id, user_id, kind, amount) VALUES
             (gen_random_uuid(), '{VAULT_BALI}', '{RAKA}', 'deposit', 1000000),
             (gen_random_uuid(), '{VAULT_BALI}', '{SITI}', 'deposit', 500000),
             (gen_random_uuid(), '{VAULT_SOLO}', '{RAKA}', 'deposit', 200000),
             (gen_random_uuid(), '{VAULT_SITI}', '{RAKA}', 'deposit', 300000);",
        Uuid::now_v7(), Uuid::now_v7(), Uuid::now_v7(), Uuid::now_v7(),
        Uuid::now_v7(), Uuid::now_v7(), Uuid::now_v7(), Uuid::now_v7(),
        Uuid::now_v7(), Uuid::now_v7(), Uuid::now_v7(),
    )))
    .execute(db)
    .await
    .unwrap();
}

async fn owner_of(db: &PgPool, vault: Uuid) -> Vec<Uuid> {
    sqlx::query_scalar("SELECT user_id FROM vault_members WHERE vault_id = $1 AND role = 'owner'")
        .bind(vault)
        .fetch_all(db)
        .await
        .unwrap()
}

#[sqlx::test]
async fn auth_020_confirmation_must_be_exactly_hapus(db: PgPool) {
    seed(&db).await;
    for body in [
        None,
        Some(json!({})),
        Some(json!({ "confirm": "hapus" })),
        Some(json!({ "confirm": "YA" })),
    ] {
        let (status, res) = delete_me(&db, "uid-raka", body.clone()).await;
        assert_eq!(status, 422, "{body:?}: {res}");
        assert_eq!(res["code"], "VALIDATION_FAILED");
    }
    let (_, res) = delete_me(&db, "uid-raka", Some(json!({ "confirm": "hapus" }))).await;
    assert!(res["fields"]["confirm"].is_string());
    assert_eq!(
        count(
            &db,
            "SELECT count(*) FROM users WHERE firebase_uid = 'uid-raka'"
        )
        .await,
        1
    );
}

#[tokio::test]
async fn auth_003_delete_requires_login() {
    let req = Request::delete("/v1/me")
        .header(header::CONTENT_TYPE, "application/json")
        .body(Body::from(json!({ "confirm": "HAPUS" }).to_string()))
        .unwrap();
    let res = app(state(no_db())).oneshot(req).await.unwrap();
    assert_eq!(res.status().as_u16(), 401);
}

#[sqlx::test]
async fn auth_020_removes_all_personal_data_and_keeps_other_users(db: PgPool) {
    seed(&db).await;
    assert_eq!(confirm(&db, "uid-raka").await, 204);

    for table in [
        "users WHERE id = 'RAKA'",
        "devices WHERE user_id = 'RAKA'",
        "goals WHERE user_id = 'RAKA'",
        "goal_deposits WHERE user_id = 'RAKA'",
        "subscriptions WHERE user_id = 'RAKA'",
        "reminders WHERE user_id = 'RAKA'",
        "family_plans WHERE host_id = 'RAKA'",
        "vault_members WHERE user_id = 'RAKA'",
    ] {
        let sql = format!(
            "SELECT count(*) FROM {}",
            table.replace("RAKA", &RAKA.to_string())
        );
        let n: i64 = sqlx::query_scalar(sqlx::AssertSqlSafe(sql))
            .fetch_one(&db)
            .await
            .unwrap();
        assert_eq!(n, 0, "{table}");
    }
    assert_eq!(
        count(&db, "SELECT count(*) FROM family_plan_members").await,
        0
    );
    assert_eq!(
        count(&db, "SELECT count(*) FROM family_plan_payments").await,
        0
    );

    // Data Siti utuh.
    for (sql, want) in [
        ("SELECT count(*) FROM users", 3),
        ("SELECT count(*) FROM devices", 1),
        ("SELECT count(*) FROM goals", 1),
        ("SELECT count(*) FROM goal_deposits", 1),
        ("SELECT count(*) FROM subscriptions", 1),
        ("SELECT count(*) FROM reminders", 1),
    ] {
        assert_eq!(count(&db, sql).await, want, "{sql}");
    }
}

#[sqlx::test]
async fn auth_020_vault_ledger_stays_intact_with_anonymous_entries(db: PgPool) {
    seed(&db).await;
    let total_before = count(&db, "SELECT sum(amount)::bigint FROM vault_deposits").await;
    let rows_before = count(&db, "SELECT count(*) FROM vault_deposits").await;
    assert_eq!(confirm(&db, "uid-raka").await, 204);

    assert_eq!(
        count(&db, "SELECT count(*) FROM vault_deposits").await,
        rows_before
    );
    assert_eq!(
        count(&db, "SELECT sum(amount)::bigint FROM vault_deposits").await,
        total_before
    );
    let anon = count(
        &db,
        "SELECT count(*) FROM vault_deposits WHERE user_id IS NULL",
    )
    .await;
    assert_eq!(anon, 3, "tiga setoran Raka jadi anonim");
    // Total Bali tetap 1.500.000 walau Raka pergi.
    let bali: i64 =
        sqlx::query_scalar("SELECT sum(amount)::bigint FROM vault_deposits WHERE vault_id = $1")
            .bind(VAULT_BALI)
            .fetch_one(&db)
            .await
            .unwrap();
    assert_eq!(bali, 1_500_000);
}

#[sqlx::test]
async fn auth_021_owner_moves_to_longest_member_not_newest(db: PgPool) {
    seed(&db).await;
    assert_eq!(confirm(&db, "uid-raka").await, 204);

    // Siti bergabung Feb, Bima Mar → Siti.
    assert_eq!(owner_of(&db, VAULT_BALI).await, [SITI]);
    let archived: Option<bool> =
        sqlx::query_scalar("SELECT archived_at IS NOT NULL FROM vaults WHERE id = $1")
            .bind(VAULT_BALI)
            .fetch_one(&db)
            .await
            .unwrap();
    assert_eq!(
        archived,
        Some(false),
        "brankas yang masih punya anggota tidak diarsipkan"
    );
    assert_eq!(count(&db, "SELECT count(*) FROM vault_members WHERE vault_id = '00000000-0000-0000-0000-000000000050'").await, 2);
}

#[sqlx::test]
async fn auth_021_sole_owner_archives_vault_and_keeps_ledger(db: PgPool) {
    seed(&db).await;
    assert_eq!(confirm(&db, "uid-raka").await, 204);

    let (archived, deposits): (bool, i64) = sqlx::query_as(
        "SELECT v.archived_at IS NOT NULL, (SELECT count(*) FROM vault_deposits d WHERE d.vault_id = v.id)
         FROM vaults v WHERE v.id = $1",
    )
    .bind(VAULT_SOLO)
    .fetch_one(&db)
    .await
    .unwrap();
    assert!(archived);
    assert_eq!(deposits, 1);
    assert!(owner_of(&db, VAULT_SOLO).await.is_empty());
}

#[sqlx::test]
async fn auth_020_plain_member_leaving_does_not_change_vault(db: PgPool) {
    seed(&db).await;
    assert_eq!(confirm(&db, "uid-bima").await, 204);
    assert_eq!(owner_of(&db, VAULT_BALI).await, [RAKA]);
    assert_eq!(
        count(&db, "SELECT count(*) FROM vault_members WHERE vault_id = '00000000-0000-0000-0000-000000000050'").await,
        2
    );
    assert_eq!(
        count(
            &db,
            "SELECT count(*) FROM vaults WHERE archived_at IS NOT NULL"
        )
        .await,
        0
    );
}

#[sqlx::test]
async fn auth_022_firebase_uid_recorded_for_later_deletion(db: PgPool) {
    seed(&db).await;
    assert_eq!(confirm(&db, "uid-raka").await, 204);
    let rows: Vec<(String, i16)> =
        sqlx::query_as("SELECT firebase_uid, attempts FROM pending_firebase_deletions")
            .fetch_all(&db)
            .await
            .unwrap();
    assert_eq!(rows, [("uid-raka".to_string(), 0)]);
}

#[sqlx::test]
async fn auth_020_repeating_the_request_is_safe(db: PgPool) {
    seed(&db).await;
    assert_eq!(confirm(&db, "uid-raka").await, 204);
    // Token Firebase masih berlaku sampai user Firebase terhapus: user dibuat ulang lalu dihapus lagi.
    assert_eq!(confirm(&db, "uid-raka").await, 204);
    assert_eq!(
        count(
            &db,
            "SELECT count(*) FROM users WHERE firebase_uid = 'uid-raka'"
        )
        .await,
        0
    );
    assert_eq!(
        count(&db, "SELECT count(*) FROM pending_firebase_deletions").await,
        1
    );
}

#[sqlx::test]
async fn auth_021_owner_and_last_member_deleting_together_leave_no_ownerless_vault(db: PgPool) {
    sqlx::raw_sql(sqlx::AssertSqlSafe(format!(
        "INSERT INTO users (id, firebase_uid, display_name) VALUES
             ('{RAKA}', 'uid-raka', 'Raka'), ('{SITI}', 'uid-siti', 'Siti');
         INSERT INTO vaults (id, name, target_amount, target_date, invite_code, created_by)
             VALUES ('{VAULT_BALI}', 'Bali', 12000000, '2027-08-01', 'K7M2QX', '{RAKA}');
         INSERT INTO vault_members (vault_id, user_id, role, accent, shape, joined_at) VALUES
             ('{VAULT_BALI}', '{RAKA}', 'owner', 'blue', 'square', '2026-01-01'),
             ('{VAULT_BALI}', '{SITI}', 'member', 'red', 'circle', '2026-02-01');"
    )))
    .execute(&db)
    .await
    .unwrap();

    let (a, b) = tokio::join!(confirm(&db, "uid-raka"), confirm(&db, "uid-siti"));
    assert_eq!((a, b), (204, 204));

    assert_eq!(count(&db, "SELECT count(*) FROM vault_members").await, 0);
    let archived: bool =
        sqlx::query_scalar("SELECT archived_at IS NOT NULL FROM vaults WHERE id = $1")
            .bind(VAULT_BALI)
            .fetch_one(&db)
            .await
            .unwrap();
    assert!(archived, "brankas kosong harus diarsipkan");
}
