//! SUB-020, SUB-021 (penjadwalan pengingat H-3) dan SUB-005 (arsip menghapus pengingat yang belum terkirim).
//! Pengiriman push (SUB-022..024) ada di T002-04.

mod common;

use axum::{
    body::Body,
    http::{Method, Request, header},
};
use chrono::{DateTime, Duration, NaiveDate, Utc};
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

fn today() -> NaiveDate {
    today_in(DEFAULT_TZ, Utc::now())
}

fn date_in(days: i64) -> NaiveDate {
    today() + Duration::days(days)
}

async fn create(db: &PgPool, uid: &str, name: &str, days: i64) -> String {
    let body = json!({
        "name": name, "amount": 186_000, "cycle": "monthly",
        "next_due_date": date_in(days).to_string(), "accent": "red",
    });
    let (status, s) = send(db, Method::POST, "/v1/subscriptions", Some(uid), Some(body)).await;
    assert_eq!(status, 201, "{s}");
    s["id"].as_str().unwrap().to_string()
}

async fn patch(db: &PgPool, uid: &str, id: &str, body: Value) -> (u16, Value) {
    send(
        db,
        Method::PATCH,
        &format!("/v1/subscriptions/{id}"),
        Some(uid),
        Some(body),
    )
    .await
}

/// (id, due_at, sent) semua pengingat langganan ini, urut waktu.
async fn reminders(db: &PgPool, sub: &str) -> Vec<(Uuid, DateTime<Utc>, bool)> {
    sqlx::query_as(
        "SELECT id, due_at, sent_at IS NOT NULL FROM reminders
         WHERE kind = 'subscription_due' AND ref_id = $1 ORDER BY due_at",
    )
    .bind(sub.parse::<Uuid>().unwrap())
    .fetch_all(db)
    .await
    .unwrap()
}

async fn mark_sent(db: &PgPool, sub: &str) {
    sqlx::query("UPDATE reminders SET sent_at = now(), outcome = 'sent' WHERE ref_id = $1")
        .bind(sub.parse::<Uuid>().unwrap())
        .execute(db)
        .await
        .unwrap();
}

#[sqlx::test]
async fn sub_020_create_schedules_one_reminder_three_days_before_at_nine(db: PgPool) {
    let id = create(&db, "u1", "Netflix", 20).await;
    let r = reminders(&db, &id).await;
    assert_eq!(r.len(), 1);
    assert_eq!(r[0].1, reminder_due_at(date_in(20), DEFAULT_TZ));
    assert!(!r[0].2, "belum terkirim");
    // dimiliki pengguna yang membuat
    let owner: Uuid = sqlx::query_scalar("SELECT user_id FROM reminders WHERE ref_id = $1")
        .bind(id.parse::<Uuid>().unwrap())
        .fetch_one(&db)
        .await
        .unwrap();
    let uid: Uuid = sqlx::query_scalar("SELECT id FROM users")
        .fetch_one(&db)
        .await
        .unwrap();
    assert_eq!(owner, uid);
}

#[sqlx::test]
async fn sub_020_reminder_uses_the_users_timezone(db: PgPool) {
    send(
        &db,
        Method::PATCH,
        "/v1/me",
        Some("u1"),
        Some(json!({ "tz": "Asia/Makassar" })),
    )
    .await;
    let id = create(&db, "u1", "Netflix", 20).await;
    let r = reminders(&db, &id).await;
    let tz: chrono_tz::Tz = "Asia/Makassar".parse().unwrap();
    assert_eq!(r[0].1, reminder_due_at(date_in(20), tz));
    assert_ne!(
        r[0].1,
        reminder_due_at(date_in(20), DEFAULT_TZ),
        "WITA berbeda 1 jam dari WIB"
    );
}

#[sqlx::test]
async fn sub_021_reminder_time_already_passed_is_due_immediately(db: PgPool) {
    for days in [0, 1, 2] {
        let id = create(&db, "u1", &format!("Segera {days}"), days).await;
        let r = reminders(&db, &id).await;
        assert_eq!(r.len(), 1, "{days}");
        let overdue: bool = sqlx::query_scalar("SELECT $1::timestamptz <= now()")
            .bind(r[0].1)
            .fetch_one(&db)
            .await
            .unwrap();
        assert!(
            overdue,
            "pengingat harus langsung jatuh tempo untuk job berikutnya (hari {days})"
        );
        assert!(
            r[0].1 > Utc::now() - Duration::minutes(1),
            "bukan di masa lalu jauh"
        );
    }
}

#[sqlx::test]
async fn sub_020_three_days_out_is_today_at_nine_or_now_if_that_has_passed(db: PgPool) {
    // tagih 3 hari lagi → H-3 = hari ini 09:00 WIB. Hasilnya tidak boleh lebih awal dari itu,
    // dan tidak boleh lebih lambat dari "sekarang" bila jam 09:00 sudah lewat (SUB-021).
    let id = create(&db, "u1", "Netflix", 3).await;
    let at = reminders(&db, &id).await[0].1;
    let nine = reminder_due_at(date_in(3), DEFAULT_TZ);
    assert!(at >= nine, "tidak lebih awal dari 09:00");
    assert!(
        at <= nine.max(Utc::now()),
        "tidak lebih lambat dari 09:00 atau sekarang"
    );
}

#[sqlx::test]
async fn sub_020_each_subscription_gets_its_own_reminder(db: PgPool) {
    let a = create(&db, "u1", "A", 20).await;
    let b = create(&db, "u1", "B", 20).await;
    assert_eq!(
        (
            reminders(&db, &a).await.len(),
            reminders(&db, &b).await.len()
        ),
        (1, 1)
    );
    let total: i64 = sqlx::query_scalar("SELECT count(*) FROM reminders")
        .fetch_one(&db)
        .await
        .unwrap();
    assert_eq!(total, 2);
}

#[sqlx::test]
async fn sub_004_changing_due_date_replaces_the_pending_reminder(db: PgPool) {
    let id = create(&db, "u1", "Netflix", 20).await;
    let before = reminders(&db, &id).await;
    let (status, _) = patch(
        &db,
        "u1",
        &id,
        json!({ "next_due_date": date_in(30).to_string() }),
    )
    .await;
    assert_eq!(status, 200);
    let after = reminders(&db, &id).await;
    assert_eq!(after.len(), 1, "tetap satu pengingat");
    assert_eq!(after[0].1, reminder_due_at(date_in(30), DEFAULT_TZ));
    assert_ne!(after[0].0, before[0].0);
}

#[sqlx::test]
async fn sub_004_edit_without_date_change_keeps_the_reminder_untouched(db: PgPool) {
    let id = create(&db, "u1", "Netflix", 20).await;
    let before = reminders(&db, &id).await;
    for body in [
        json!({ "name": "Netflix Premium", "amount": 250_000 }),
        json!({ "next_due_date": date_in(20).to_string() }), // tanggal sama
        json!({}),
    ] {
        assert_eq!(patch(&db, "u1", &id, body).await.0, 200);
    }
    assert_eq!(reminders(&db, &id).await, before);
}

#[sqlx::test]
async fn sub_022_editing_after_the_reminder_was_sent_does_not_resend_it(db: PgPool) {
    // tagih lusa → pengingat langsung dikirim; mengubah nama atau nominal tidak boleh mengirim lagi
    let id = create(&db, "u1", "Netflix", 2).await;
    mark_sent(&db, &id).await;
    let before = reminders(&db, &id).await;
    assert_eq!(
        patch(&db, "u1", &id, json!({ "name": "Baru", "amount": 99_000 }))
            .await
            .0,
        200
    );
    assert_eq!(reminders(&db, &id).await, before);
}

#[sqlx::test]
async fn sub_004_moving_the_date_after_a_sent_reminder_adds_a_new_pending_one(db: PgPool) {
    let id = create(&db, "u1", "Netflix", 2).await;
    mark_sent(&db, &id).await;
    assert_eq!(
        patch(
            &db,
            "u1",
            &id,
            json!({ "next_due_date": date_in(40).to_string() })
        )
        .await
        .0,
        200
    );
    let r = reminders(&db, &id).await;
    assert_eq!(r.len(), 2);
    assert!(
        r[0].2 && !r[1].2,
        "yang lama tetap tercatat terkirim, yang baru menunggu"
    );
    assert_eq!(r[1].1, reminder_due_at(date_in(40), DEFAULT_TZ));
}

#[sqlx::test]
async fn sub_004_moving_back_to_an_already_notified_date_does_not_notify_twice(db: PgPool) {
    let id = create(&db, "u1", "Netflix", 20).await;
    mark_sent(&db, &id).await; // pengingat untuk tanggal +20 sudah terkirim
    patch(
        &db,
        "u1",
        &id,
        json!({ "next_due_date": date_in(30).to_string() }),
    )
    .await;
    patch(
        &db,
        "u1",
        &id,
        json!({ "next_due_date": date_in(20).to_string() }),
    )
    .await;
    let r = reminders(&db, &id).await;
    // tinggal yang sudah terkirim untuk +20; tidak ada duplikat yang menunggu
    assert_eq!(r.len(), 1, "{r:?}");
    assert!(r[0].2);
}

#[sqlx::test]
async fn sub_004_failed_patch_leaves_reminders_unchanged(db: PgPool) {
    let id = create(&db, "u1", "Netflix", 20).await;
    let before = reminders(&db, &id).await;
    let (status, _) = patch(
        &db,
        "u1",
        &id,
        json!({ "next_due_date": date_in(30).to_string(), "amount": 1 }),
    )
    .await;
    assert_eq!(status, 422);
    assert_eq!(reminders(&db, &id).await, before);
}

#[sqlx::test]
async fn sub_005_archive_deletes_pending_reminders_but_keeps_sent_ones(db: PgPool) {
    let a = create(&db, "u1", "Netflix", 20).await;
    let b = create(&db, "u1", "Spotify", 25).await;
    let sent = create(&db, "u1", "iCloud", 2).await;
    mark_sent(&db, &sent).await;
    for id in [&a, &sent] {
        let uri = format!("/v1/subscriptions/{id}/archive");
        assert_eq!(send(&db, Method::POST, &uri, Some("u1"), None).await.0, 204);
    }
    assert!(reminders(&db, &a).await.is_empty(), "yang menunggu dihapus");
    assert_eq!(
        reminders(&db, &sent).await.len(),
        1,
        "riwayat terkirim tetap"
    );
    assert_eq!(
        reminders(&db, &b).await.len(),
        1,
        "langganan lain tidak tersentuh"
    );
    // arsip kedua tidak error dan tidak membuat apa pun
    let uri = format!("/v1/subscriptions/{a}/archive");
    assert_eq!(send(&db, Method::POST, &uri, Some("u1"), None).await.0, 204);
    assert!(reminders(&db, &a).await.is_empty());
}

#[sqlx::test]
async fn sub_005_other_users_cannot_clear_my_reminders(db: PgPool) {
    let id = create(&db, "owner", "Netflix", 20).await;
    send(
        &db,
        Method::GET,
        "/v1/subscriptions",
        Some("intruder"),
        None,
    )
    .await;
    let uri = format!("/v1/subscriptions/{id}/archive");
    assert_eq!(
        send(&db, Method::POST, &uri, Some("intruder"), None)
            .await
            .0,
        404
    );
    assert_eq!(
        patch(
            &db,
            "intruder",
            &id,
            json!({ "next_due_date": date_in(40).to_string() })
        )
        .await
        .0,
        404
    );
    let r = reminders(&db, &id).await;
    assert_eq!(
        (r.len(), r[0].1),
        (1, reminder_due_at(date_in(20), DEFAULT_TZ))
    );
}

#[sqlx::test]
async fn sub_020_rejected_create_schedules_nothing(db: PgPool) {
    let body = json!({ "name": "X", "amount": 1, "cycle": "monthly", "next_due_date": date_in(20).to_string(), "accent": "red" });
    let (status, _) = send(
        &db,
        Method::POST,
        "/v1/subscriptions",
        Some("u1"),
        Some(body),
    )
    .await;
    assert_eq!(status, 422);
    let total: i64 = sqlx::query_scalar("SELECT count(*) FROM reminders")
        .fetch_one(&db)
        .await
        .unwrap();
    assert_eq!(total, 0);
}
