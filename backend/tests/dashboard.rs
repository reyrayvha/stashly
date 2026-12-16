//! HOME-001/003/010/011/020/021/030/031/032/040: `GET /v1/dashboard`.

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

async fn send(
    db: &PgPool,
    method: Method,
    uri: &str,
    uid: Option<&str>,
    body: Option<Value>,
) -> (u16, Value) {
    let mut req = Request::builder().method(method).uri(uri);
    if let Some(uid) = uid {
        req = req.header(
            header::AUTHORIZATION,
            format!("Bearer {}", sign(&claims(uid))),
        );
    }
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

const JKT_TODAY: &str = "(now() AT TIME ZONE 'Asia/Jakarta')::date";

async fn seed(db: &PgPool) {
    sqlx::raw_sql(include_str!("fixtures/reference.sql"))
        .execute(db)
        .await
        .unwrap();
}

async fn sql(db: &PgPool, q: &str) {
    sqlx::raw_sql(sqlx::AssertSqlSafe(q.replace("{TODAY}", JKT_TODAY)))
        .execute(db)
        .await
        .unwrap();
}

async fn dash(db: &PgPool, uid: &str) -> Value {
    let (st, d) = send(db, Method::GET, "/v1/dashboard", Some(uid), None).await;
    assert_eq!(st, 200, "{d}");
    d
}

const RAKA: &str = "01900000-0000-7000-8000-000000000001";

#[sqlx::test]
async fn home_040_reference_dataset(db: PgPool) {
    seed(&db).await;
    let d = dash(&db, "raka").await;
    assert_eq!(d["total_savings"], 14_850_000);
    assert_eq!(
        (d["goal_count"].clone(), d["vault_count"].clone()),
        (json!(2), json!(1))
    );
    assert_eq!(d["monthly_gross"], 340_900);
    assert_eq!(d["monthly_net_burn"], 143_400, "28.900 + 46.500 + 68.000");
    assert_eq!(d["daily_target"], 75_000, "25.000 + 50.000");
    let names: Vec<_> = d["goals"]
        .as_array()
        .unwrap()
        .iter()
        .map(|g| g["name"].as_str().unwrap())
        .collect();
    assert_eq!(
        names,
        ["Dana Darurat", "Laptop Baru"],
        "target_date terdekat dulu"
    );
    assert_eq!(d["vaults"].as_array().unwrap().len(), 1);
    assert_eq!(
        (
            d["vaults"][0]["member_count"].clone(),
            d["vaults"][0]["my_contribution"].clone()
        ),
        (json!(3), json!(1_650_000))
    );
    let plans: Vec<_> = d["family_plans"]
        .as_array()
        .unwrap()
        .iter()
        .map(|p| {
            (
                p["name"].as_str().unwrap(),
                p["filled_slots"].as_i64().unwrap(),
                p["total_slots"].as_i64().unwrap(),
                p["unpaid_count"].as_i64().unwrap(),
            )
        })
        .collect();
    assert_eq!(plans, [("Spotify Family", 5, 6, 2), ("Netflix", 4, 4, 1)]);
}

#[sqlx::test]
async fn home_020_021_due_soon_lists_zero_to_three_days_nearest_first(db: PgPool) {
    seed(&db).await;
    let d = dash(&db, "raka").await;
    let due = d["due_soon"].as_array().unwrap();
    assert_eq!(due.len(), 1);
    assert_eq!(
        (due[0]["name"].clone(), due[0]["days_until_due"].clone()),
        (json!("Netflix"), json!(2))
    );
    sql(
        &db,
        "UPDATE subscriptions SET next_due_date = {TODAY} WHERE name IN ('iCloud+', 'Google One');
              UPDATE subscriptions SET next_due_date = {TODAY} + 4 WHERE name = 'Spotify Family'",
    )
    .await;
    let d = dash(&db, "raka").await;
    let order: Vec<_> = d["due_soon"]
        .as_array()
        .unwrap()
        .iter()
        .map(|s| s["name"].as_str().unwrap().to_string())
        .collect();
    assert_eq!(
        order,
        ["Google One", "iCloud+", "Netflix"],
        "H-0 nominal besar, H-0 nominal kecil, lalu H-2; H-4 tidak ikut"
    );
}

#[sqlx::test]
async fn home_030_goals_are_two_unreached_ones_with_the_nearest_target_date(db: PgPool) {
    seed(&db).await;
    sql(&db, "INSERT INTO goal_deposits (id, goal_id, user_id, kind, amount) VALUES ('01900000-0000-7000-8000-0000000000b9', '01900000-0000-7000-8000-0000000000a2', '01900000-0000-7000-8000-000000000001', 'deposit', 6600000);
              INSERT INTO goals (id, user_id, name, target_amount, target_date, accent, shape) VALUES
               ('01900000-0000-7000-8000-000000001003', '01900000-0000-7000-8000-000000000001', 'G3', 5000000, {TODAY} + 400, 'black', 'triangle'),
               ('01900000-0000-7000-8000-000000001004', '01900000-0000-7000-8000-000000000001', 'G4', 5000000, {TODAY} + 10, 'black', 'triangle')").await;
    let d = dash(&db, "raka").await;
    let names: Vec<_> = d["goals"]
        .as_array()
        .unwrap()
        .iter()
        .map(|g| g["name"].as_str().unwrap())
        .collect();
    assert_eq!(names, ["G4", "Laptop Baru"], "Dana Darurat sudah tercapai");
    assert_eq!(d["goal_count"], 4, "hitungan tetap semua target aktif");
}

#[sqlx::test]
async fn home_001_archived_goals_and_vaults_do_not_count(db: PgPool) {
    seed(&db).await;
    sql(&db, "UPDATE goals SET archived_at = now() WHERE name = 'Laptop Baru'; UPDATE vaults SET archived_at = now()").await;
    let d = dash(&db, "raka").await;
    assert_eq!(d["total_savings"], 5_400_000);
    assert_eq!(
        (d["goal_count"].clone(), d["vault_count"].clone()),
        (json!(1), json!(0))
    );
    assert_eq!(d["daily_target"], 50_000);
}

#[sqlx::test]
async fn home_011_daily_target_only_sums_goals_that_are_on_track(db: PgPool) {
    seed(&db).await;
    sql(
        &db,
        "UPDATE goals SET target_date = {TODAY} - 1 WHERE name = 'Dana Darurat'",
    )
    .await;
    assert_eq!(
        dash(&db, "raka").await["daily_target"],
        25_000,
        "target yang lewat tanggal tidak ikut dijumlahkan"
    );
}

#[sqlx::test]
async fn home_010_unlinked_subscriptions_use_the_monthly_equivalent_and_yearly_rounds_up(
    db: PgPool,
) {
    seed(&db).await;
    sql(
        &db,
        "UPDATE family_plans SET subscription_id = NULL WHERE name = 'Netflix'",
    )
    .await;
    assert_eq!(
        dash(&db, "raka").await["monthly_net_burn"],
        28_900 + 186_000 + 68_000,
        "Netflix lepas dari plan: dihitung penuh"
    );
    sql(
        &db,
        "UPDATE subscriptions SET cycle = 'yearly', amount = 300001 WHERE name = 'iCloud+'",
    )
    .await;
    assert_eq!(
        dash(&db, "raka").await["monthly_gross"],
        86_900 + 186_000 + 43_000 + 25_001
    );
}

#[sqlx::test]
async fn home_003_growth_is_measured_against_the_start_of_the_month(db: PgPool) {
    seed(&db).await;
    sql(&db, "UPDATE goal_deposits SET occurred_at = now() - interval '90 days'; UPDATE vault_deposits SET occurred_at = now() - interval '90 days'").await;
    let add = |amount: i64, kind: &str| {
        format!(
            "INSERT INTO goal_deposits (id, goal_id, user_id, kind, amount, occurred_at) VALUES ('01900000-0000-7000-8000-0000000000b8', '01900000-0000-7000-8000-0000000000a1', '{RAKA}', '{kind}', {amount}, now())"
        )
    };
    // total awal bulan 14.850.000; setoran bulan ini 1.485.000 → +10%
    sql(&db, &add(1_485_000, "deposit")).await;
    let d = dash(&db, "raka").await;
    assert_eq!(
        (
            d["total_savings"].clone(),
            d["growth_percent_this_month"].clone()
        ),
        (json!(16_335_000), json!(10))
    );
    // +1 rupiah → 0% (dibulatkan ke bawah)
    sql(
        &db,
        "UPDATE goal_deposits SET amount = 1 WHERE id = '01900000-0000-7000-8000-0000000000b8'",
    )
    .await;
    assert_eq!(dash(&db, "raka").await["growth_percent_this_month"], 0);
    // penarikan 1 rupiah → −0,0000067% dibulatkan ke bawah = −1
    sql(
        &db,
        "DELETE FROM goal_deposits WHERE id = '01900000-0000-7000-8000-0000000000b8'",
    )
    .await;
    sql(&db, &add(1, "withdrawal")).await;
    assert_eq!(dash(&db, "raka").await["growth_percent_this_month"], -1);
}

#[sqlx::test]
async fn home_003_no_savings_at_month_start_gives_null(db: PgPool) {
    seed(&db).await;
    sql(&db, "UPDATE goal_deposits SET occurred_at = now(); UPDATE vault_deposits SET occurred_at = now()").await;
    let d = dash(&db, "raka").await;
    assert_eq!(d["total_savings"], 14_850_000);
    assert!(
        d["growth_percent_this_month"].is_null(),
        "awal bulan 0 → BARU, bukan persen"
    );
}

#[sqlx::test]
async fn home_033_a_new_user_gets_empty_lists_and_zero_totals(db: PgPool) {
    assert_eq!(
        dash(&db, "baru").await,
        json!({
            "total_savings": 0, "growth_percent_this_month": null, "goal_count": 0, "vault_count": 0,
            "monthly_net_burn": 0, "monthly_gross": 0, "daily_target": 0,
            "due_soon": [], "goals": [], "vaults": [], "family_plans": []
        })
    );
}

#[sqlx::test]
async fn home_040_other_users_data_never_leaks_in(db: PgPool) {
    seed(&db).await;
    let d = dash(&db, "nadia").await;
    assert_eq!(
        d["total_savings"], 1_000_000,
        "hanya kontribusi sendiri di brankas Bali"
    );
    assert_eq!(
        (
            d["goal_count"].clone(),
            d["monthly_gross"].clone(),
            d["family_plans"].clone(),
            d["due_soon"].clone()
        ),
        (json!(0), json!(0), json!([]), json!([]))
    );
    assert_eq!(d["vaults"][0]["my_contribution"], 1_000_000);
    let (st, _) = send(&db, Method::GET, "/v1/dashboard", None, None).await;
    assert_eq!(st, 401);
}

#[sqlx::test]
async fn home_003_archived_goals_are_left_out_of_the_month_start_total_too(db: PgPool) {
    seed(&db).await;
    sql(&db, "UPDATE goal_deposits SET occurred_at = now() - interval '90 days'; UPDATE vault_deposits SET occurred_at = now() - interval '90 days';
              UPDATE goals SET archived_at = now() WHERE name = 'Laptop Baru';
              INSERT INTO goal_deposits (id, goal_id, user_id, kind, amount, occurred_at) VALUES ('01900000-0000-7000-8000-0000000000b8', '01900000-0000-7000-8000-0000000000a2', '01900000-0000-7000-8000-000000000001', 'deposit', 705000, now())").await;
    // aktif: Dana 5.4M + Bali 1.65M = 7.05M di awal bulan; +705.000 bulan ini → +10%
    let d = dash(&db, "raka").await;
    assert_eq!(
        (
            d["total_savings"].clone(),
            d["growth_percent_this_month"].clone()
        ),
        (json!(7_755_000), json!(10))
    );
}

#[sqlx::test]
async fn home_031_vaults_are_unreached_first_then_nearest_target_date(db: PgPool) {
    seed(&db).await;
    sql(&db, "INSERT INTO vaults (id, name, target_amount, target_date, invite_code, created_by) VALUES
                ('01900000-0000-7000-8000-0000000000c2', 'Dekat', 50000, {TODAY} + 5, 'DEK2K9', '01900000-0000-7000-8000-000000000001'),
                ('01900000-0000-7000-8000-0000000000c3', 'Tercapai', 10000, {TODAY} + 1, 'TCP2K9', '01900000-0000-7000-8000-000000000001');
              INSERT INTO vault_members (vault_id, user_id, role, accent, shape) VALUES
                ('01900000-0000-7000-8000-0000000000c2', '01900000-0000-7000-8000-000000000001', 'owner', 'blue', 'square'),
                ('01900000-0000-7000-8000-0000000000c3', '01900000-0000-7000-8000-000000000001', 'owner', 'blue', 'square');
              INSERT INTO vault_deposits (id, vault_id, user_id, kind, amount) VALUES
                ('01900000-0000-7000-8000-0000000000d9', '01900000-0000-7000-8000-0000000000c3', '01900000-0000-7000-8000-000000000001', 'deposit', 10000)").await;
    let d = dash(&db, "raka").await;
    let names: Vec<_> = d["vaults"]
        .as_array()
        .unwrap()
        .iter()
        .map(|v| v["name"].as_str().unwrap())
        .collect();
    assert_eq!(
        names,
        ["Dekat", "Liburan Bareng Bali"],
        "yang tercapai ke belakang, walau tanggalnya paling dekat"
    );
    assert_eq!(d["vault_count"], 3);
}
