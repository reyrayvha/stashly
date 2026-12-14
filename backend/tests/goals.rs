//! GOAL-001..005 (kelola target), nilai turunan GOAL-003/020..023/031, dan AUTH-031 (404 milik orang lain).
//! Setoran lewat endpoint ada di T001-04; di sini saldo diisi langsung ke ledger.

mod common;

use axum::{
    body::Body,
    http::{Method, Request, header},
};
use chrono::{Duration, Utc};
use common::*;
use http_body_util::BodyExt;
use serde_json::{Value, json};
use sqlx::PgPool;
use stashly_api::{app, time::today_in};
use tower::ServiceExt;
use uuid::Uuid;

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

/// "Hari ini" di Asia/Jakarta (zona default pengguna baru), digeser `days` hari.
fn date_in(days: i64) -> String {
    let today = today_in(stashly_api::time::DEFAULT_TZ, Utc::now());
    (today + Duration::days(days)).to_string()
}

fn input(name: &str, amount: i64, days: i64) -> Value {
    json!({
        "name": name, "target_amount": amount, "target_date": date_in(days),
        "accent": "blue", "shape": "square",
    })
}

async fn create(db: &PgPool, uid: &str, body: Value) -> Value {
    let (status, goal) = send(db, Method::POST, "/v1/goals", Some(uid), Some(body)).await;
    assert_eq!(status, 201, "{goal}");
    goal
}

async fn user_id(db: &PgPool, uid: &str) -> Uuid {
    sqlx::query_scalar("SELECT id FROM users WHERE firebase_uid = $1")
        .bind(uid)
        .fetch_one(db)
        .await
        .unwrap()
}

/// Tambah baris ledger langsung (endpoint entri ada di T001-04).
async fn ledger(
    db: &PgPool,
    uid: &str,
    goal: &Value,
    kind: &str,
    amount: i64,
    reverses: Option<Uuid>,
) -> Uuid {
    let id = Uuid::now_v7();
    sqlx::query(
        "INSERT INTO goal_deposits (id, goal_id, user_id, kind, amount, reverses_id)
         VALUES ($1, $2, $3, $4, $5, $6)",
    )
    .bind(id)
    .bind(goal["id"].as_str().unwrap().parse::<Uuid>().unwrap())
    .bind(user_id(db, uid).await)
    .bind(kind)
    .bind(amount)
    .bind(reverses)
    .execute(db)
    .await
    .unwrap();
    id
}

#[sqlx::test]
async fn goal_001_creates_goal_with_zero_saved(db: PgPool) {
    let goal = create(&db, "u1", input("Laptop Baru", 4_200_000, 170)).await;
    assert_eq!(goal["name"], "Laptop Baru");
    assert_eq!(goal["target_amount"], 4_200_000);
    assert_eq!(goal["accent"], "blue");
    assert_eq!(goal["shape"], "square");
    assert_eq!(goal["saved"], 0);
    assert_eq!(goal["remaining"], 4_200_000);
    assert_eq!(goal["percent"], 0);
    assert!(Uuid::parse_str(goal["id"].as_str().unwrap()).is_ok());
}

#[sqlx::test]
async fn goal_001_name_is_trimmed(db: PgPool) {
    let goal = create(&db, "u1", input("  Dana Darurat  ", 1_000_000, 30)).await;
    assert_eq!(goal["name"], "Dana Darurat");
}

#[sqlx::test]
async fn goal_002_rejects_bad_amount_and_date_listing_fields(db: PgPool) {
    let mut body = input("Laptop", 999, 0); // nominal < 1.000, tanggal = hari ini
    body["accent"] = json!("ungu");
    let (status, err) = send(&db, Method::POST, "/v1/goals", Some("u1"), Some(body)).await;
    assert_eq!(status, 422);
    assert_eq!(err["code"], "VALIDATION_FAILED");
    let fields = err["fields"].as_object().unwrap();
    let mut keys: Vec<_> = fields.keys().cloned().collect();
    keys.sort();
    assert_eq!(keys, ["accent", "target_amount", "target_date"]);
    // tidak ada yang tersimpan
    let (_, list) = send(&db, Method::GET, "/v1/goals", Some("u1"), None).await;
    assert_eq!(list, json!([]));
}

#[sqlx::test]
async fn goal_002_rejects_past_date_and_amount_above_max(db: PgPool) {
    for body in [input("A", 1_000_000, -1), input("A", 10_000_000_001, 10)] {
        let (status, err) = send(&db, Method::POST, "/v1/goals", Some("u1"), Some(body)).await;
        assert_eq!(
            (status, err["code"].as_str()),
            (422, Some("VALIDATION_FAILED"))
        );
    }
    // batas atas dan bawah diterima, tanggal besok diterima
    create(&db, "u1", input("Min", 1_000, 1)).await;
    create(&db, "u1", input("Max", 10_000_000_000, 1)).await;
}

#[sqlx::test]
async fn goal_002_missing_and_malformed_fields_are_422(db: PgPool) {
    let (status, err) = send(&db, Method::POST, "/v1/goals", Some("u1"), Some(json!({}))).await;
    assert_eq!(status, 422);
    let mut keys: Vec<_> = err["fields"].as_object().unwrap().keys().cloned().collect();
    keys.sort();
    assert_eq!(
        keys,
        ["accent", "name", "shape", "target_amount", "target_date"]
    );

    let mut bad = input("A", 1_000_000, 10);
    bad["target_date"] = json!("besok");
    let (status, err) = send(&db, Method::POST, "/v1/goals", Some("u1"), Some(bad)).await;
    assert_eq!(
        (status, err["code"].as_str()),
        (422, Some("VALIDATION_FAILED"))
    );
}

#[sqlx::test]
async fn goal_003_list_is_active_only_sorted_by_nearest_target_date(db: PgPool) {
    create(&db, "u1", input("Jauh", 5_000_000, 300)).await;
    let near = create(&db, "u1", input("Dekat", 5_000_000, 10)).await;
    create(&db, "u1", input("Tengah", 5_000_000, 100)).await;
    let gone = create(&db, "u1", input("Diarsip", 5_000_000, 1)).await;
    create(&db, "u2", input("Milik Lain", 5_000_000, 2)).await;

    let uri = format!("/v1/goals/{}/archive", gone["id"].as_str().unwrap());
    assert_eq!(send(&db, Method::POST, &uri, Some("u1"), None).await.0, 204);

    let (status, list) = send(&db, Method::GET, "/v1/goals", Some("u1"), None).await;
    assert_eq!(status, 200);
    let names: Vec<_> = list
        .as_array()
        .unwrap()
        .iter()
        .map(|g| g["name"].as_str().unwrap())
        .collect();
    assert_eq!(names, ["Dekat", "Tengah", "Jauh"]);
    assert_eq!(list[0]["id"], near["id"]);
}

#[sqlx::test]
async fn goal_003_020_021_derived_values_and_simulation(db: PgPool) {
    // Hari ini + 169 hari → 170 hari tersisa (inklusif).
    let goal = create(&db, "u1", input("Laptop Baru", 4_200_000, 169)).await;
    assert_eq!(goal["days_left"], 170);
    assert_eq!(
        goal["simulation"],
        json!({ "state": "on_track", "daily": 25_000, "weekly": 175_000 })
    );

    ledger(&db, "u1", &goal, "deposit", 1_500_000, None).await;
    let (_, got) = send(
        &db,
        Method::GET,
        &format!("/v1/goals/{}", goal["id"].as_str().unwrap()),
        Some("u1"),
        None,
    )
    .await;
    assert_eq!(got["saved"], 1_500_000);
    assert_eq!(got["remaining"], 2_700_000);
    assert_eq!(got["percent"], 35); // 1.500.000 × 100 / 4.200.000 = 35,7
    // sisa 2.700.000 / 170 = 15.883 → 16.000/hari
    assert_eq!(
        got["simulation"],
        json!({ "state": "on_track", "daily": 16_000, "weekly": 112_000 })
    );
}

#[sqlx::test]
async fn goal_022_reached_when_saved_covers_target(db: PgPool) {
    let goal = create(&db, "u1", input("Kecil", 100_000, 30)).await;
    ledger(&db, "u1", &goal, "deposit", 100_000, None).await;
    let (_, got) = send(
        &db,
        Method::GET,
        &format!("/v1/goals/{}", goal["id"].as_str().unwrap()),
        Some("u1"),
        None,
    )
    .await;
    assert_eq!(got["percent"], 100);
    assert_eq!(got["remaining"], 0);
    assert_eq!(
        got["simulation"],
        json!({ "state": "reached", "daily": 0, "weekly": 0 })
    );
}

#[sqlx::test]
async fn goal_023_overdue_when_date_passed_and_not_reached(db: PgPool) {
    let goal = create(&db, "u1", input("Lewat", 500_000, 5)).await;
    let id = goal["id"].as_str().unwrap().parse::<Uuid>().unwrap();
    // Geser tanggal target ke kemarin lewat DB (API menolak tanggal lampau).
    let yesterday =
        (today_in(stashly_api::time::DEFAULT_TZ, Utc::now()) - Duration::days(1)).to_string();
    sqlx::query("UPDATE goals SET target_date = $2::date WHERE id = $1")
        .bind(id)
        .bind(&yesterday)
        .execute(&db)
        .await
        .unwrap();
    let (_, got) = send(
        &db,
        Method::GET,
        &format!("/v1/goals/{id}"),
        Some("u1"),
        None,
    )
    .await;
    assert_eq!(
        got["simulation"],
        json!({ "state": "overdue", "daily": 0, "weekly": 0 })
    );
    assert!(got["days_left"].as_i64().unwrap() <= 0);
}

#[sqlx::test]
async fn goal_003_saved_accounts_for_withdrawal_and_reversals(db: PgPool) {
    let goal = create(&db, "u1", input("Ledger", 10_000_000, 90)).await;
    let d1 = ledger(&db, "u1", &goal, "deposit", 1_000_000, None).await;
    let d2 = ledger(&db, "u1", &goal, "deposit", 500_000, None).await;
    let w1 = ledger(&db, "u1", &goal, "withdrawal", 200_000, None).await;
    // 1.000.000 + 500.000 − 200.000 = 1.300.000
    let uri = format!("/v1/goals/{}", goal["id"].as_str().unwrap());
    assert_eq!(
        send(&db, Method::GET, &uri, Some("u1"), None).await.1["saved"],
        1_300_000
    );
    // batalkan setoran 500.000 → 800.000
    ledger(&db, "u1", &goal, "reversal", 500_000, Some(d2)).await;
    assert_eq!(
        send(&db, Method::GET, &uri, Some("u1"), None).await.1["saved"],
        800_000
    );
    // batalkan penarikan 200.000 → uangnya kembali: 1.000.000
    ledger(&db, "u1", &goal, "reversal", 200_000, Some(w1)).await;
    assert_eq!(
        send(&db, Method::GET, &uri, Some("u1"), None).await.1["saved"],
        1_000_000
    );
    let _ = d1;
}

#[sqlx::test]
async fn goal_003_list_saved_is_per_goal_not_mixed(db: PgPool) {
    let a = create(&db, "u1", input("A", 1_000_000, 10)).await;
    let b = create(&db, "u1", input("B", 1_000_000, 20)).await;
    ledger(&db, "u1", &a, "deposit", 300_000, None).await;
    ledger(&db, "u1", &b, "deposit", 100_000, None).await;
    ledger(&db, "u1", &b, "deposit", 50_000, None).await;
    let (_, list) = send(&db, Method::GET, "/v1/goals", Some("u1"), None).await;
    assert_eq!(
        (list[0]["saved"].clone(), list[1]["saved"].clone()),
        (json!(300_000), json!(150_000))
    );
}

#[sqlx::test]
async fn goal_004_patch_updates_fields_and_recomputes(db: PgPool) {
    let goal = create(&db, "u1", input("Laptop", 4_200_000, 169)).await;
    let uri = format!("/v1/goals/{}", goal["id"].as_str().unwrap());
    let (status, got) = send(
        &db,
        Method::PATCH,
        &uri,
        Some("u1"),
        Some(json!({ "name": "Laptop Gaming", "target_amount": 8_500_000, "target_date": date_in(84) })),
    )
    .await;
    assert_eq!(status, 200, "{got}");
    assert_eq!(got["name"], "Laptop Gaming");
    assert_eq!(got["target_amount"], 8_500_000);
    assert_eq!(got["days_left"], 85);
    // 8.500.000 / 85 = 100.000/hari
    assert_eq!(
        got["simulation"],
        json!({ "state": "on_track", "daily": 100_000, "weekly": 700_000 })
    );
    // field yang tidak dikirim tidak berubah
    assert_eq!(
        (got["accent"].clone(), got["shape"].clone()),
        (json!("blue"), json!("square"))
    );
}

#[sqlx::test]
async fn goal_004_patch_validates_and_keeps_old_values(db: PgPool) {
    let goal = create(&db, "u1", input("Laptop", 4_200_000, 50)).await;
    let uri = format!("/v1/goals/{}", goal["id"].as_str().unwrap());
    let (status, err) = send(
        &db,
        Method::PATCH,
        &uri,
        Some("u1"),
        Some(json!({ "name": "Baru", "target_date": date_in(0) })),
    )
    .await;
    assert_eq!(status, 422);
    assert_eq!(err["code"], "VALIDATION_FAILED");
    assert!(err["fields"]["target_date"].is_string());
    let (_, got) = send(&db, Method::GET, &uri, Some("u1"), None).await;
    assert_eq!(got["name"], "Laptop", "tidak ada perubahan parsial");
}

#[sqlx::test]
async fn goal_004_amount_at_or_below_saved_makes_goal_reached(db: PgPool) {
    let goal = create(&db, "u1", input("Laptop", 4_200_000, 50)).await;
    ledger(&db, "u1", &goal, "deposit", 2_000_000, None).await;
    let uri = format!("/v1/goals/{}", goal["id"].as_str().unwrap());
    let (status, got) = send(
        &db,
        Method::PATCH,
        &uri,
        Some("u1"),
        Some(json!({ "target_amount": 1_500_000 })),
    )
    .await;
    assert_eq!(status, 200);
    assert_eq!(got["simulation"]["state"], "reached");
    assert_eq!(
        (got["percent"].clone(), got["remaining"].clone()),
        (json!(100), json!(0))
    );
}

#[sqlx::test]
async fn goal_004_empty_patch_is_a_noop(db: PgPool) {
    let goal = create(&db, "u1", input("Laptop", 4_200_000, 50)).await;
    let uri = format!("/v1/goals/{}", goal["id"].as_str().unwrap());
    let (status, got) = send(&db, Method::PATCH, &uri, Some("u1"), Some(json!({}))).await;
    assert_eq!(status, 200);
    assert_eq!(got, goal);
}

#[sqlx::test]
async fn goal_005_archive_hides_from_list_but_keeps_history(db: PgPool) {
    let goal = create(&db, "u1", input("Laptop", 4_200_000, 50)).await;
    ledger(&db, "u1", &goal, "deposit", 700_000, None).await;
    let id = goal["id"].as_str().unwrap();
    let uri = format!("/v1/goals/{id}/archive");
    assert_eq!(send(&db, Method::POST, &uri, Some("u1"), None).await.0, 204);
    // idempoten
    assert_eq!(send(&db, Method::POST, &uri, Some("u1"), None).await.0, 204);

    let (_, list) = send(&db, Method::GET, "/v1/goals", Some("u1"), None).await;
    assert_eq!(list, json!([]));
    // baris dan riwayat setoran tetap ada
    let rows: i64 = sqlx::query_scalar("SELECT count(*) FROM goal_deposits WHERE goal_id = $1")
        .bind(id.parse::<Uuid>().unwrap())
        .fetch_one(&db)
        .await
        .unwrap();
    assert_eq!(rows, 1);
    // masih bisa dibaca langsung, saldo utuh
    let (status, got) = send(
        &db,
        Method::GET,
        &format!("/v1/goals/{id}"),
        Some("u1"),
        None,
    )
    .await;
    assert_eq!((status, got["saved"].clone()), (200, json!(700_000)));
}

#[sqlx::test]
async fn goal_005_archived_goal_cannot_be_edited(db: PgPool) {
    let goal = create(&db, "u1", input("Laptop", 4_200_000, 50)).await;
    let id = goal["id"].as_str().unwrap();
    send(
        &db,
        Method::POST,
        &format!("/v1/goals/{id}/archive"),
        Some("u1"),
        None,
    )
    .await;
    let (status, err) = send(
        &db,
        Method::PATCH,
        &format!("/v1/goals/{id}"),
        Some("u1"),
        Some(json!({ "name": "X" })),
    )
    .await;
    assert_eq!((status, err["code"].as_str()), (409, Some("GOAL_ARCHIVED")));
}

#[sqlx::test]
async fn auth_031_other_users_goal_is_404_on_every_endpoint(db: PgPool) {
    let mine = create(&db, "owner", input("Rahasia", 4_200_000, 50)).await;
    let id = mine["id"].as_str().unwrap();
    // pastikan pengguna kedua ada
    send(&db, Method::GET, "/v1/goals", Some("intruder"), None).await;

    let uri = format!("/v1/goals/{id}");
    let cases = [
        (Method::GET, uri.clone(), None),
        (
            Method::PATCH,
            uri.clone(),
            Some(json!({ "name": "Dibajak" })),
        ),
        (Method::POST, format!("{uri}/archive"), None),
    ];
    for (method, path, body) in cases {
        let (status, err) = send(&db, method.clone(), &path, Some("intruder"), body).await;
        assert_eq!(
            (status, err["code"].as_str()),
            (404, Some("NOT_FOUND")),
            "{method} {path}"
        );
    }
    // tidak berubah dan tidak diarsipkan
    let (_, got) = send(&db, Method::GET, &uri, Some("owner"), None).await;
    assert_eq!(got, mine);
    let (_, list) = send(&db, Method::GET, "/v1/goals", Some("owner"), None).await;
    assert_eq!(list.as_array().unwrap().len(), 1);
    // tidak muncul di daftar orang lain
    let (_, theirs) = send(&db, Method::GET, "/v1/goals", Some("intruder"), None).await;
    assert_eq!(theirs, json!([]));
}

#[sqlx::test]
async fn auth_031_unknown_and_malformed_ids_are_404(db: PgPool) {
    send(&db, Method::GET, "/v1/goals", Some("u1"), None).await;
    for path in [
        format!("/v1/goals/{}", Uuid::now_v7()),
        "/v1/goals/bukan-uuid".to_string(),
    ] {
        let (status, err) = send(&db, Method::GET, &path, Some("u1"), None).await;
        assert_eq!(
            (status, err["code"].as_str()),
            (404, Some("NOT_FOUND")),
            "{path}"
        );
    }
}

#[sqlx::test]
async fn auth_003_goals_require_login(db: PgPool) {
    for (method, path) in [
        (Method::GET, "/v1/goals"),
        (Method::POST, "/v1/goals"),
        (
            Method::GET,
            "/v1/goals/00000000-0000-0000-0000-000000000000",
        ),
        (
            Method::PATCH,
            "/v1/goals/00000000-0000-0000-0000-000000000000",
        ),
        (
            Method::POST,
            "/v1/goals/00000000-0000-0000-0000-000000000000/archive",
        ),
    ] {
        let (status, err) = send(&db, method.clone(), path, None, None).await;
        assert_eq!(
            (status, err["code"].as_str()),
            (401, Some("UNAUTHENTICATED")),
            "{method} {path}"
        );
    }
}
