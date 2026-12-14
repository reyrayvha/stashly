//! SUB-027: zona waktu berubah → pengingat langganan yang belum terkirim ikut dihitung ulang.

mod common;

use axum::{
    body::Body,
    http::{Method, Request, header},
};
use chrono::{DateTime, Duration, Utc};
use common::*;
use http_body_util::BodyExt;
use serde_json::{Value, json};
use sqlx::PgPool;
use stashly_api::{
    app,
    time::{DEFAULT_TZ, reminder_due_at, today_in},
};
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

async fn sub(db: &PgPool, uid: &str, days: i64) -> (String, chrono::NaiveDate) {
    let due = today_in(DEFAULT_TZ, Utc::now()) + Duration::days(days);
    let body = json!({ "name": "Netflix", "amount": 186_000, "cycle": "monthly", "next_due_date": due.to_string(), "accent": "red" });
    let (st, s) = send(db, Method::POST, "/v1/subscriptions", Some(uid), Some(body)).await;
    assert_eq!(st, 201, "{s}");
    (s["id"].as_str().unwrap().to_string(), due)
}

async fn reminders(db: &PgPool) -> Vec<(Uuid, Uuid, DateTime<Utc>, bool)> {
    sqlx::query_as("SELECT id, ref_id, due_at, sent_at IS NOT NULL FROM reminders WHERE kind = 'subscription_due' ORDER BY ref_id, due_at")
        .fetch_all(db)
        .await
        .unwrap()
}

async fn set_tz(db: &PgPool, uid: &str, tz: &str) -> u16 {
    send(
        db,
        Method::PATCH,
        "/v1/me",
        Some(uid),
        Some(json!({ "tz": tz })),
    )
    .await
    .0
}

#[sqlx::test]
async fn sub_027_a_pending_reminder_moves_to_nine_local_in_the_new_zone(db: PgPool) {
    let (_, due) = sub(&db, "raka", 10).await;
    let makassar: chrono_tz::Tz = "Asia/Makassar".parse().unwrap();
    assert_eq!(reminders(&db).await[0].2, reminder_due_at(due, DEFAULT_TZ));
    assert_eq!(set_tz(&db, "raka", "Asia/Makassar").await, 200);
    let r = reminders(&db).await;
    assert_eq!(r.len(), 1, "diganti, bukan ditambah");
    assert_eq!(r[0].2, reminder_due_at(due, makassar));
    assert_eq!(
        reminder_due_at(due, DEFAULT_TZ) - r[0].2,
        Duration::hours(1),
        "09:00 WITA jatuh 1 jam lebih awal dari 09:00 WIB di UTC"
    );
    // pindah lagi, ke zona yang jauh
    assert_eq!(set_tz(&db, "raka", "America/Los_Angeles").await, 200);
    assert_eq!(
        reminders(&db).await[0].2,
        reminder_due_at(due, "America/Los_Angeles".parse().unwrap())
    );
}

#[sqlx::test]
async fn sub_027_a_sent_reminder_is_left_alone_and_nothing_new_is_created(db: PgPool) {
    let (_, due) = sub(&db, "raka", 10).await;
    sqlx::query("UPDATE reminders SET sent_at = now(), outcome = 'sent'")
        .execute(&db)
        .await
        .unwrap();
    let before = reminders(&db).await;
    assert_eq!(set_tz(&db, "raka", "Asia/Jayapura").await, 200);
    assert_eq!(
        reminders(&db).await,
        before,
        "yang sudah terkirim utuh dan tidak ada kiriman ganda"
    );
    assert_eq!(before[0].2, reminder_due_at(due, DEFAULT_TZ));
}

#[sqlx::test]
async fn sub_027_other_changes_and_the_same_zone_do_not_touch_reminders(db: PgPool) {
    sub(&db, "raka", 10).await;
    let before = reminders(&db).await;
    assert_eq!(set_tz(&db, "raka", "Asia/Jakarta").await, 200);
    assert_eq!(
        send(
            &db,
            Method::PATCH,
            "/v1/me",
            Some("raka"),
            Some(json!({ "display_name": "Raka B", "notify_enabled": false }))
        )
        .await
        .0,
        200
    );
    assert_eq!(
        reminders(&db).await,
        before,
        "baris yang sama, id tidak berganti"
    );
}

#[sqlx::test]
async fn sub_027_only_my_reminders_move_and_an_invalid_zone_changes_nothing(db: PgPool) {
    sub(&db, "raka", 10).await;
    sub(&db, "nadia", 10).await;
    let nadia_before: Vec<_> = reminders(&db).await;
    assert_eq!(set_tz(&db, "raka", "Asia/Makassar").await, 200);
    let after = reminders(&db).await;
    let moved = after
        .iter()
        .zip(&nadia_before)
        .filter(|(a, b)| a.2 != b.2)
        .count();
    assert_eq!(moved, 1, "hanya milik raka yang berubah");
    let snap = reminders(&db).await;
    assert_eq!(set_tz(&db, "raka", "WIB").await, 422);
    assert_eq!(reminders(&db).await, snap);
    let (_, me) = send(&db, Method::GET, "/v1/me", Some("raka"), None).await;
    assert_eq!(me["tz"], "Asia/Makassar");
}

#[sqlx::test]
async fn sub_027_an_archived_subscription_gets_no_reminder_back(db: PgPool) {
    let (id, _) = sub(&db, "raka", 10).await;
    send(
        &db,
        Method::POST,
        &format!("/v1/subscriptions/{id}/archive"),
        Some("raka"),
        None,
    )
    .await;
    assert!(reminders(&db).await.is_empty());
    assert_eq!(set_tz(&db, "raka", "Asia/Makassar").await, 200);
    assert!(reminders(&db).await.is_empty());
}
