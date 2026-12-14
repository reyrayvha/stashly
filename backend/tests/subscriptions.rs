//! SUB-001..005 (kelola langganan), SUB-030 (total), dan AUTH-031 (404 milik orang lain).
//! Pengingat H-3 (SUB-020..) dikerjakan di T002-03 dan seterusnya.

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

fn date_in(days: i64) -> String {
    let today = today_in(stashly_api::time::DEFAULT_TZ, Utc::now());
    (today + Duration::days(days)).to_string()
}

fn input(name: &str, amount: i64, cycle: &str, days: i64) -> Value {
    json!({
        "name": name, "amount": amount, "cycle": cycle, "next_due_date": date_in(days),
        "payment_label": "Gopay Auto", "accent": "red",
    })
}

async fn create(db: &PgPool, uid: &str, body: Value) -> Value {
    let (status, s) = send(db, Method::POST, "/v1/subscriptions", Some(uid), Some(body)).await;
    assert_eq!(status, 201, "{s}");
    s
}

async fn list(db: &PgPool, uid: &str) -> Value {
    let (status, l) = send(db, Method::GET, "/v1/subscriptions", Some(uid), None).await;
    assert_eq!(status, 200);
    l
}

#[sqlx::test]
async fn sub_001_creates_active_subscription(db: PgPool) {
    let s = create(&db, "u1", input("  Netflix ", 186_000, "monthly", 6)).await;
    assert_eq!(s["name"], "Netflix");
    assert_eq!(s["amount"], 186_000);
    assert_eq!(s["cycle"], "monthly");
    assert_eq!(s["payment_label"], "Gopay Auto");
    assert_eq!(s["accent"], "red");
    assert_eq!(s["auto_renew"], true, "default true");
    assert_eq!(s["days_until_due"], 6);
    assert_eq!(s["monthly_equivalent"], 186_000);
    assert_eq!(s["family_plan_id"], Value::Null);
    assert_eq!(list(&db, "u1").await["active_count"], 1);
}

#[sqlx::test]
async fn sub_001_optional_label_and_auto_renew_false(db: PgPool) {
    let mut body = input("Spotify", 54_990, "monthly", 3);
    body.as_object_mut().unwrap().remove("payment_label");
    body["auto_renew"] = json!(false);
    let s = create(&db, "u1", body).await;
    assert_eq!(
        (s["payment_label"].clone(), s["auto_renew"].clone()),
        (Value::Null, json!(false))
    );
    // null eksplisit sama dengan tidak ada
    let mut body = input("iCloud", 15_000, "monthly", 3);
    body["payment_label"] = Value::Null;
    assert_eq!(create(&db, "u1", body).await["payment_label"], Value::Null);
}

#[sqlx::test]
async fn sub_001_due_today_is_allowed_and_yesterday_is_not(db: PgPool) {
    let s = create(&db, "u1", input("Hari Ini", 10_000, "monthly", 0)).await;
    assert_eq!(s["days_until_due"], 0);
    let (status, err) = send(
        &db,
        Method::POST,
        "/v1/subscriptions",
        Some("u1"),
        Some(input("Kemarin", 10_000, "monthly", -1)),
    )
    .await;
    assert_eq!(status, 422);
    assert!(err["fields"]["next_due_date"].is_string());
}

#[sqlx::test]
async fn sub_001_validation_lists_every_wrong_field(db: PgPool) {
    let body = json!({ "name": "", "amount": 999, "cycle": "weekly", "next_due_date": date_in(-5), "accent": "ungu" });
    let (status, err) = send(
        &db,
        Method::POST,
        "/v1/subscriptions",
        Some("u1"),
        Some(body),
    )
    .await;
    assert_eq!(
        (status, err["code"].as_str()),
        (422, Some("VALIDATION_FAILED"))
    );
    let mut keys: Vec<_> = err["fields"].as_object().unwrap().keys().cloned().collect();
    keys.sort();
    assert_eq!(keys, ["accent", "amount", "cycle", "name", "next_due_date"]);
    let (status, err) = send(
        &db,
        Method::POST,
        "/v1/subscriptions",
        Some("u1"),
        Some(json!({})),
    )
    .await;
    assert_eq!((status, err["fields"].as_object().unwrap().len()), (422, 5));
    assert_eq!(list(&db, "u1").await["items"], json!([]));
}

#[sqlx::test]
async fn sub_001_amount_bounds(db: PgPool) {
    create(&db, "u1", input("Min", 1_000, "monthly", 5)).await;
    create(&db, "u1", input("Max", 100_000_000, "yearly", 5)).await;
    for bad in [999, 100_000_001, 0, -1] {
        let (status, _) = send(
            &db,
            Method::POST,
            "/v1/subscriptions",
            Some("u1"),
            Some(input("X", bad, "monthly", 5)),
        )
        .await;
        assert_eq!(status, 422, "{bad}");
    }
}

#[sqlx::test]
async fn sub_002_label_with_eight_digits_is_rejected(db: PgPool) {
    for label in [
        "4111111111111111",
        "Rek 12345678",
        "BCA 0123456789 utama",
        "4111 1111 1111 1111",
        "0812-3456-7890",
    ] {
        let mut body = input("Netflix", 186_000, "monthly", 5);
        body["payment_label"] = json!(label);
        let (status, err) = send(
            &db,
            Method::POST,
            "/v1/subscriptions",
            Some("u1"),
            Some(body),
        )
        .await;
        assert_eq!(
            (status, err["code"].as_str()),
            (422, Some("PAYMENT_LABEL_LOOKS_SENSITIVE")),
            "{label}"
        );
        assert!(
            !err.to_string().contains(label),
            "label tidak boleh dipantulkan di respons"
        );
    }
    assert_eq!(
        list(&db, "u1").await["items"],
        json!([]),
        "tidak ada yang tersimpan"
    );
    for ok in ["Kartu 1234567", "Gopay Auto", "Visa *1234"] {
        let mut body = input("Netflix", 186_000, "monthly", 5);
        body["payment_label"] = json!(ok);
        create(&db, "u1", body).await;
    }
}

#[sqlx::test]
async fn sub_002_label_too_long_is_a_field_error(db: PgPool) {
    let mut body = input("Netflix", 186_000, "monthly", 5);
    body["payment_label"] = json!("a".repeat(25));
    let (status, err) = send(
        &db,
        Method::POST,
        "/v1/subscriptions",
        Some("u1"),
        Some(body),
    )
    .await;
    assert_eq!(
        (status, err["code"].as_str()),
        (422, Some("VALIDATION_FAILED"))
    );
    assert!(err["fields"]["payment_label"].is_string());
}

#[sqlx::test]
async fn sub_003_list_active_only_sorted_by_due_date_with_days_until_due(db: PgPool) {
    create(&db, "u1", input("Jauh", 50_000, "monthly", 20)).await;
    create(&db, "u1", input("Dekat", 50_000, "monthly", 2)).await;
    create(&db, "u1", input("Tengah", 50_000, "monthly", 9)).await;
    let gone = create(&db, "u1", input("Diarsip", 50_000, "monthly", 1)).await;
    create(&db, "u2", input("Milik Lain", 50_000, "monthly", 1)).await;
    let uri = format!("/v1/subscriptions/{}/archive", gone["id"].as_str().unwrap());
    assert_eq!(send(&db, Method::POST, &uri, Some("u1"), None).await.0, 204);

    let l = list(&db, "u1").await;
    let items = l["items"].as_array().unwrap();
    let names: Vec<_> = items.iter().map(|s| s["name"].as_str().unwrap()).collect();
    assert_eq!(names, ["Dekat", "Tengah", "Jauh"]);
    let days: Vec<_> = items
        .iter()
        .map(|s| s["days_until_due"].as_i64().unwrap())
        .collect();
    assert_eq!(days, [2, 9, 20]);
}

#[sqlx::test]
async fn sub_030_monthly_gross_sums_equivalents_rounding_yearly_up(db: PgPool) {
    create(&db, "u1", input("Netflix", 186_000, "monthly", 5)).await;
    create(&db, "u1", input("Spotify", 54_990, "monthly", 6)).await;
    let y = create(&db, "u1", input("Domain", 300_001, "yearly", 7)).await;
    assert_eq!(y["monthly_equivalent"], 25_001); // ceil(300.001 / 12)
    create(&db, "u2", input("Milik Lain", 999_000, "monthly", 5)).await;
    let l = list(&db, "u1").await;
    assert_eq!(l["monthly_gross"], 186_000 + 54_990 + 25_001);
    assert_eq!(l["active_count"], 3);
}

#[sqlx::test]
async fn sub_030_empty_list_totals_zero(db: PgPool) {
    assert_eq!(
        list(&db, "u1").await,
        json!({ "items": [], "monthly_gross": 0, "active_count": 0 })
    );
}

#[sqlx::test]
async fn sub_004_patch_updates_fields_and_recomputes(db: PgPool) {
    let s = create(&db, "u1", input("Netflix", 186_000, "monthly", 5)).await;
    let uri = format!("/v1/subscriptions/{}", s["id"].as_str().unwrap());
    let body = json!({ "name": "Netflix Premium", "amount": 600_000, "cycle": "yearly", "next_due_date": date_in(10), "accent": "black", "auto_renew": false });
    let (status, got) = send(&db, Method::PATCH, &uri, Some("u1"), Some(body)).await;
    assert_eq!(status, 200, "{got}");
    assert_eq!(
        (
            got["name"].clone(),
            got["amount"].clone(),
            got["cycle"].clone()
        ),
        (json!("Netflix Premium"), json!(600_000), json!("yearly"))
    );
    assert_eq!(
        (
            got["monthly_equivalent"].clone(),
            got["days_until_due"].clone()
        ),
        (json!(50_000), json!(10))
    );
    assert_eq!(
        (got["accent"].clone(), got["auto_renew"].clone()),
        (json!("black"), json!(false))
    );
    assert_eq!(
        got["payment_label"], "Gopay Auto",
        "tidak dikirim → tidak berubah"
    );
}

#[sqlx::test]
async fn sub_004_patch_label_set_clear_and_keep(db: PgPool) {
    let s = create(&db, "u1", input("Netflix", 186_000, "monthly", 5)).await;
    let uri = format!("/v1/subscriptions/{}", s["id"].as_str().unwrap());
    let (_, got) = send(
        &db,
        Method::PATCH,
        &uri,
        Some("u1"),
        Some(json!({ "payment_label": "OVO" })),
    )
    .await;
    assert_eq!(got["payment_label"], "OVO");
    let (_, got) = send(
        &db,
        Method::PATCH,
        &uri,
        Some("u1"),
        Some(json!({ "name": "N" })),
    )
    .await;
    assert_eq!(got["payment_label"], "OVO");
    let (_, got) = send(
        &db,
        Method::PATCH,
        &uri,
        Some("u1"),
        Some(json!({ "payment_label": null })),
    )
    .await;
    assert_eq!(got["payment_label"], Value::Null);
}

#[sqlx::test]
async fn sub_004_patch_validates_and_changes_nothing_on_failure(db: PgPool) {
    let s = create(&db, "u1", input("Netflix", 186_000, "monthly", 5)).await;
    let uri = format!("/v1/subscriptions/{}", s["id"].as_str().unwrap());
    let (status, err) = send(
        &db,
        Method::PATCH,
        &uri,
        Some("u1"),
        Some(json!({ "name": "Baru", "amount": 1 })),
    )
    .await;
    assert_eq!(
        (status, err["code"].as_str()),
        (422, Some("VALIDATION_FAILED"))
    );
    let (status, err) = send(
        &db,
        Method::PATCH,
        &uri,
        Some("u1"),
        Some(json!({ "name": "Baru", "payment_label": "12345678" })),
    )
    .await;
    assert_eq!(
        (status, err["code"].as_str()),
        (422, Some("PAYMENT_LABEL_LOOKS_SENSITIVE"))
    );
    assert_eq!(list(&db, "u1").await["items"][0]["name"], "Netflix");
}

#[sqlx::test]
async fn sub_004_empty_patch_is_a_noop(db: PgPool) {
    let s = create(&db, "u1", input("Netflix", 186_000, "monthly", 5)).await;
    let uri = format!("/v1/subscriptions/{}", s["id"].as_str().unwrap());
    let (status, got) = send(&db, Method::PATCH, &uri, Some("u1"), Some(json!({}))).await;
    assert_eq!((status, got), (200, s));
}

#[sqlx::test]
async fn sub_005_archive_removes_from_list_and_total_but_keeps_row(db: PgPool) {
    let a = create(&db, "u1", input("Netflix", 186_000, "monthly", 5)).await;
    create(&db, "u1", input("Spotify", 54_990, "monthly", 6)).await;
    let id = a["id"].as_str().unwrap();
    let uri = format!("/v1/subscriptions/{id}/archive");
    assert_eq!(send(&db, Method::POST, &uri, Some("u1"), None).await.0, 204);
    assert_eq!(
        send(&db, Method::POST, &uri, Some("u1"), None).await.0,
        204,
        "idempoten"
    );
    let l = list(&db, "u1").await;
    assert_eq!(
        (l["monthly_gross"].clone(), l["active_count"].clone()),
        (json!(54_990), json!(1))
    );
    let kept: i64 =
        sqlx::query_scalar("SELECT count(*) FROM subscriptions WHERE archived_at IS NOT NULL")
            .fetch_one(&db)
            .await
            .unwrap();
    assert_eq!(kept, 1);
}

#[sqlx::test]
async fn sub_005_archived_subscription_cannot_be_edited(db: PgPool) {
    let s = create(&db, "u1", input("Netflix", 186_000, "monthly", 5)).await;
    let id = s["id"].as_str().unwrap();
    send(
        &db,
        Method::POST,
        &format!("/v1/subscriptions/{id}/archive"),
        Some("u1"),
        None,
    )
    .await;
    let (status, err) = send(
        &db,
        Method::PATCH,
        &format!("/v1/subscriptions/{id}"),
        Some("u1"),
        Some(json!({ "name": "X" })),
    )
    .await;
    assert_eq!(
        (status, err["code"].as_str()),
        (409, Some("SUBSCRIPTION_ARCHIVED"))
    );
}

#[sqlx::test]
async fn sub_032_family_plan_link_is_returned(db: PgPool) {
    let s = create(&db, "u1", input("Netflix", 186_000, "monthly", 5)).await;
    let uid: Uuid = sqlx::query_scalar("SELECT id FROM users")
        .fetch_one(&db)
        .await
        .unwrap();
    let plan = Uuid::now_v7();
    sqlx::query("INSERT INTO family_plans (id, host_id, subscription_id, name, price, total_slots) VALUES ($1, $2, $3, 'Netflix', 186000, 4)")
        .bind(plan)
        .bind(uid)
        .bind(s["id"].as_str().unwrap().parse::<Uuid>().unwrap())
        .execute(&db)
        .await
        .unwrap();
    assert_eq!(
        list(&db, "u1").await["items"][0]["family_plan_id"],
        plan.to_string()
    );
}

#[sqlx::test]
async fn sub_003_days_until_due_follows_the_users_timezone(db: PgPool) {
    // Jakarta (UTC+7) dan Kiritimati (UTC+14) berbeda hari kalender sebagian besar hari.
    create(&db, "u1", input("Netflix", 186_000, "monthly", 5)).await;
    let (status, _) = send(
        &db,
        Method::PATCH,
        "/v1/me",
        Some("u1"),
        Some(json!({ "tz": "Pacific/Kiritimati" })),
    )
    .await;
    assert_eq!(status, 200);
    let kiritimati = today_in("Pacific/Kiritimati".parse().unwrap(), Utc::now());
    let jakarta = today_in(stashly_api::time::DEFAULT_TZ, Utc::now());
    let due = jakarta + Duration::days(5);
    let (_, l) = send(&db, Method::GET, "/v1/subscriptions", Some("u1"), None).await;
    assert_eq!(
        l["items"][0]["days_until_due"],
        (due - kiritimati).num_days()
    );
}

#[sqlx::test]
async fn auth_003_subscription_endpoints_require_login(db: PgPool) {
    let id = "00000000-0000-0000-0000-000000000000";
    for (method, path) in [
        (Method::GET, "/v1/subscriptions".to_string()),
        (Method::POST, "/v1/subscriptions".to_string()),
        (Method::PATCH, format!("/v1/subscriptions/{id}")),
        (Method::POST, format!("/v1/subscriptions/{id}/archive")),
    ] {
        let (status, err) = send(&db, method.clone(), &path, None, None).await;
        assert_eq!(
            (status, err["code"].as_str()),
            (401, Some("UNAUTHENTICATED")),
            "{method} {path}"
        );
    }
}

#[sqlx::test]
async fn auth_031_other_users_subscription_is_404_and_identical_to_missing(db: PgPool) {
    let s = create(&db, "owner", input("Rahasia", 186_000, "monthly", 5)).await;
    let id = s["id"].as_str().unwrap();
    send(
        &db,
        Method::GET,
        "/v1/subscriptions",
        Some("intruder"),
        None,
    )
    .await; // pengguna kedua ada
    let ghost = Uuid::now_v7();
    for (method, suffix, body) in [
        (Method::PATCH, "", Some(json!({ "name": "Dibajak" }))),
        (Method::POST, "/archive", None),
    ] {
        let (s1, foreign) = send(
            &db,
            method.clone(),
            &format!("/v1/subscriptions/{id}{suffix}"),
            Some("intruder"),
            body.clone(),
        )
        .await;
        let (s2, missing) = send(
            &db,
            method.clone(),
            &format!("/v1/subscriptions/{ghost}{suffix}"),
            Some("intruder"),
            body,
        )
        .await;
        assert_eq!((s1, s2), (404, 404), "{method} {suffix}");
        assert_eq!(foreign["code"], "NOT_FOUND");
        assert_eq!(foreign, missing);
    }
    let got = list(&db, "owner").await;
    assert_eq!(
        got["items"],
        json!([s]),
        "tidak berubah dan tidak diarsipkan"
    );
    assert_eq!(list(&db, "intruder").await["items"], json!([]));
    let (status, _) = send(
        &db,
        Method::PATCH,
        "/v1/subscriptions/bukan-uuid",
        Some("owner"),
        Some(json!({})),
    )
    .await;
    assert_eq!(status, 404);
}
