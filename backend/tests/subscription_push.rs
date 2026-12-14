//! SUB-023 (skip bila notifikasi mati atau langganan diarsipkan) dan SUB-024 (isi push),
//! lewat loop `notify` sungguhan dengan server FCM palsu. Idempotensi beberapa worker ada di `subscription_parallel.rs`.

mod common;

use axum::{
    body::Body,
    http::{Method, Request, header},
};
use chrono::{Duration, NaiveDate, Utc};
use common::{fake_fcm::fake_fcm, *};
use http_body_util::BodyExt;
use serde_json::{Value, json};
use sqlx::PgPool;
use stashly_api::{
    app,
    notify::{Stats, render, run_once},
    subscriptions::push::short_date,
    time::{DEFAULT_TZ, today_in},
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

fn date_in(days: i64) -> NaiveDate {
    today_in(DEFAULT_TZ, Utc::now()) + Duration::days(days)
}

/// Pengguna dengan satu perangkat, dibuat lewat login sungguhan supaya `tz` dan `notify_enabled` default.
async fn user_with_device(db: &PgPool, uid: &str, token: &str) -> Uuid {
    send(db, Method::GET, "/v1/subscriptions", Some(uid), None).await;
    let id: Uuid = sqlx::query_scalar("SELECT id FROM users WHERE firebase_uid = $1")
        .bind(uid)
        .fetch_one(db)
        .await
        .unwrap();
    sqlx::query(
        "INSERT INTO devices (id, user_id, fcm_token, platform) VALUES ($1, $2, $3, 'android')",
    )
    .bind(Uuid::now_v7())
    .bind(id)
    .bind(token)
    .execute(db)
    .await
    .unwrap();
    id
}

async fn create(db: &PgPool, uid: &str, name: &str, days: i64, label: Option<&str>) -> String {
    let mut body = json!({
        "name": name, "amount": 186_000, "cycle": "monthly",
        "next_due_date": date_in(days).to_string(), "accent": "red",
    });
    if let Some(l) = label {
        body["payment_label"] = json!(l);
    }
    let (status, s) = send(db, Method::POST, "/v1/subscriptions", Some(uid), Some(body)).await;
    assert_eq!(status, 201, "{s}");
    s["id"].as_str().unwrap().to_string()
}

async fn outcome(db: &PgPool, sub: &str) -> (bool, Option<String>) {
    sqlx::query_as("SELECT sent_at IS NOT NULL, outcome FROM reminders WHERE ref_id = $1")
        .bind(sub.parse::<Uuid>().unwrap())
        .fetch_one(db)
        .await
        .unwrap()
}

#[sqlx::test]
async fn sub_024_push_has_the_specified_title_body_and_radar_route(db: PgPool) {
    user_with_device(&db, "u1", "tok-1").await;
    let (fake, fcm) = fake_fcm(std::time::Duration::ZERO).await;
    let sub = create(&db, "u1", "Netflix", 2, Some("Gopay Auto")).await;

    let stats = run_once(&db, &fcm, render).await.unwrap();
    assert_eq!(
        stats,
        Stats {
            sent: 1,
            ..Default::default()
        }
    );
    let calls = fake.calls();
    assert_eq!(calls.len(), 1);
    let m = &calls[0]["message"];
    assert_eq!(m["token"], "tok-1");
    // dibuat 2 hari sebelum tagih → H-3 sudah lewat → terkirim dengan sisa hari yang benar
    assert_eq!(m["notification"]["title"], "H-2: Netflix akan terpotong");
    assert_eq!(
        m["notification"]["body"],
        format!("{} dari Gopay Auto • Rp 186.000", short_date(date_in(2)))
    );
    assert_eq!(m["data"]["route"], "/radar");
    assert_eq!(outcome(&db, &sub).await, (true, Some("sent".into())));
}

#[sqlx::test]
async fn sub_024_title_says_h3_when_sent_three_days_ahead(db: PgPool) {
    user_with_device(&db, "u1", "tok-1").await;
    let (fake, fcm) = fake_fcm(std::time::Duration::ZERO).await;
    let sub = create(&db, "u1", "Spotify", 20, None).await;
    // majukan waktu pengingat seolah H-3 baru tiba; tanggal tagih dibuat tepat 3 hari lagi
    sqlx::query("UPDATE subscriptions SET next_due_date = $2 WHERE id = $1")
        .bind(sub.parse::<Uuid>().unwrap())
        .bind(date_in(3))
        .execute(&db)
        .await
        .unwrap();
    sqlx::query("UPDATE reminders SET due_at = now() - interval '1 minute' WHERE ref_id = $1")
        .bind(sub.parse::<Uuid>().unwrap())
        .execute(&db)
        .await
        .unwrap();
    run_once(&db, &fcm, render).await.unwrap();
    let m = &fake.calls()[0]["message"];
    assert_eq!(m["notification"]["title"], "H-3: Spotify akan terpotong");
    assert_eq!(
        m["notification"]["body"],
        format!("{} • Rp 186.000", short_date(date_in(3)))
    );
}

#[sqlx::test]
async fn sub_024_due_today_says_hari_ini(db: PgPool) {
    user_with_device(&db, "u1", "tok-1").await;
    let (fake, fcm) = fake_fcm(std::time::Duration::ZERO).await;
    create(&db, "u1", "Netflix", 0, None).await;
    run_once(&db, &fcm, render).await.unwrap();
    assert_eq!(
        fake.calls()[0]["message"]["notification"]["title"],
        "Hari ini: Netflix akan terpotong"
    );
}

#[sqlx::test]
async fn sub_024_latest_name_and_amount_are_sent_not_the_ones_at_scheduling_time(db: PgPool) {
    user_with_device(&db, "u1", "tok-1").await;
    let (fake, fcm) = fake_fcm(std::time::Duration::ZERO).await;
    let sub = create(&db, "u1", "Netflix", 2, None).await;
    let body = json!({ "name": "Netflix Premium", "amount": 250_000 });
    send(
        &db,
        Method::PATCH,
        &format!("/v1/subscriptions/{sub}"),
        Some("u1"),
        Some(body),
    )
    .await;
    run_once(&db, &fcm, render).await.unwrap();
    let m = &fake.calls()[0]["message"]["notification"];
    assert_eq!(m["title"], "H-2: Netflix Premium akan terpotong");
    assert!(m["body"].as_str().unwrap().ends_with("Rp 250.000"));
}

#[sqlx::test]
async fn sub_023_notifications_off_means_skipped_and_nothing_is_sent(db: PgPool) {
    user_with_device(&db, "u1", "tok-1").await;
    let (fake, fcm) = fake_fcm(std::time::Duration::ZERO).await;
    let (status, _) = send(
        &db,
        Method::PATCH,
        "/v1/me",
        Some("u1"),
        Some(json!({ "notify_enabled": false })),
    )
    .await;
    assert_eq!(status, 200);
    let sub = create(&db, "u1", "Netflix", 2, None).await;
    let stats = run_once(&db, &fcm, render).await.unwrap();
    assert_eq!(
        stats,
        Stats {
            skipped: 1,
            ..Default::default()
        }
    );
    assert!(fake.calls().is_empty());
    assert_eq!(outcome(&db, &sub).await, (true, Some("skipped".into())));
}

#[sqlx::test]
async fn sub_023_archived_subscription_is_skipped_even_if_a_reminder_slipped_through(db: PgPool) {
    user_with_device(&db, "u1", "tok-1").await;
    let (fake, fcm) = fake_fcm(std::time::Duration::ZERO).await;
    let sub = create(&db, "u1", "Netflix", 2, None).await;
    // arsip lewat DB langsung (tanpa menghapus pengingat) untuk menguji pagar kedua di renderer
    sqlx::query("UPDATE subscriptions SET archived_at = now() WHERE id = $1")
        .bind(sub.parse::<Uuid>().unwrap())
        .execute(&db)
        .await
        .unwrap();
    let stats = run_once(&db, &fcm, render).await.unwrap();
    assert_eq!(
        stats,
        Stats {
            skipped: 1,
            ..Default::default()
        }
    );
    assert!(fake.calls().is_empty());
    assert_eq!(outcome(&db, &sub).await, (true, Some("skipped".into())));
}

#[sqlx::test]
async fn sub_023_archived_through_the_api_never_reaches_the_sender(db: PgPool) {
    user_with_device(&db, "u1", "tok-1").await;
    let (fake, fcm) = fake_fcm(std::time::Duration::ZERO).await;
    let sub = create(&db, "u1", "Netflix", 2, None).await;
    let uri = format!("/v1/subscriptions/{sub}/archive");
    assert_eq!(send(&db, Method::POST, &uri, Some("u1"), None).await.0, 204);
    assert_eq!(run_once(&db, &fcm, render).await.unwrap(), Stats::default());
    assert!(fake.calls().is_empty());
}

#[sqlx::test]
async fn deleted_subscription_or_one_already_charged_is_skipped(db: PgPool) {
    user_with_device(&db, "u1", "tok-1").await;
    let (fake, fcm) = fake_fcm(std::time::Duration::ZERO).await;
    let gone = create(&db, "u1", "Hilang", 2, None).await;
    let late = create(&db, "u1", "Terlambat", 2, None).await;
    sqlx::query("DELETE FROM subscriptions WHERE id = $1")
        .bind(gone.parse::<Uuid>().unwrap())
        .execute(&db)
        .await
        .unwrap();
    // server mati lama: tanggal tagih sudah lewat saat pengingat diproses → jangan bilang "akan terpotong"
    sqlx::query("UPDATE subscriptions SET next_due_date = $2 WHERE id = $1")
        .bind(late.parse::<Uuid>().unwrap())
        .bind(date_in(-1))
        .execute(&db)
        .await
        .unwrap();
    let stats = run_once(&db, &fcm, render).await.unwrap();
    assert_eq!(
        stats,
        Stats {
            skipped: 2,
            ..Default::default()
        }
    );
    assert!(fake.calls().is_empty());
}

#[sqlx::test]
async fn sub_024_reminder_goes_to_every_device_of_the_owner_only(db: PgPool) {
    user_with_device(&db, "u1", "tok-a").await;
    let u1: Uuid = sqlx::query_scalar("SELECT id FROM users WHERE firebase_uid = 'u1'")
        .fetch_one(&db)
        .await
        .unwrap();
    sqlx::query("INSERT INTO devices (id, user_id, fcm_token, platform) VALUES ($1, $2, 'tok-b', 'android')")
        .bind(Uuid::now_v7())
        .bind(u1)
        .execute(&db)
        .await
        .unwrap();
    user_with_device(&db, "u2", "tok-other").await;
    let (fake, fcm) = fake_fcm(std::time::Duration::ZERO).await;
    create(&db, "u1", "Netflix", 2, None).await;
    run_once(&db, &fcm, render).await.unwrap();
    assert_eq!(fake.tokens(), ["tok-a", "tok-b"]);
}

#[sqlx::test]
async fn sub_022_a_sent_reminder_is_not_sent_again_on_the_next_tick(db: PgPool) {
    user_with_device(&db, "u1", "tok-1").await;
    let (fake, fcm) = fake_fcm(std::time::Duration::ZERO).await;
    create(&db, "u1", "Netflix", 2, None).await;
    run_once(&db, &fcm, render).await.unwrap();
    assert_eq!(run_once(&db, &fcm, render).await.unwrap(), Stats::default());
    assert_eq!(fake.calls().len(), 1);
}

#[sqlx::test]
async fn reminders_for_the_future_wait_for_their_time(db: PgPool) {
    user_with_device(&db, "u1", "tok-1").await;
    let (fake, fcm) = fake_fcm(std::time::Duration::ZERO).await;
    create(&db, "u1", "Netflix", 30, None).await;
    assert_eq!(run_once(&db, &fcm, render).await.unwrap(), Stats::default());
    assert!(fake.calls().is_empty());
}
