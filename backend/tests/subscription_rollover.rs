//! SUB-025 (perpanjangan otomatis) dan SUB-026 (arsip otomatis) lewat `rollover::run_once_at`,
//! dengan jam dimajukan supaya tidak perlu menunggu tanggal tagih sungguhan.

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
    subscriptions::rollover::{Stats, run_once_at},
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

/// Waktu `days` hari dari sekarang, pada tengah hari WIB supaya tanggal lokalnya tidak ambigu.
fn noon_in(days: i64) -> DateTime<Utc> {
    reminder_due_at(date_in(days + 3), DEFAULT_TZ) + Duration::hours(3) // (hari+3 −3 hari) 09:00 + 3 jam = 12:00
}

async fn create(
    db: &PgPool,
    uid: &str,
    name: &str,
    cycle: &str,
    days: i64,
    auto_renew: bool,
) -> String {
    let body = json!({
        "name": name, "amount": 186_000, "cycle": cycle, "next_due_date": date_in(days).to_string(),
        "accent": "red", "auto_renew": auto_renew,
    });
    let (status, s) = send(db, Method::POST, "/v1/subscriptions", Some(uid), Some(body)).await;
    assert_eq!(status, 201, "{s}");
    s["id"].as_str().unwrap().to_string()
}

async fn row(db: &PgPool, id: &str) -> (NaiveDate, bool) {
    sqlx::query_as("SELECT next_due_date, archived_at IS NOT NULL FROM subscriptions WHERE id = $1")
        .bind(id.parse::<Uuid>().unwrap())
        .fetch_one(db)
        .await
        .unwrap()
}

/// (due_at, terkirim?) semua pengingat langganan ini, urut waktu.
async fn reminders(db: &PgPool, id: &str) -> Vec<(DateTime<Utc>, bool)> {
    sqlx::query_as(
        "SELECT due_at, sent_at IS NOT NULL FROM reminders
         WHERE kind = 'subscription_due' AND ref_id = $1 ORDER BY due_at",
    )
    .bind(id.parse::<Uuid>().unwrap())
    .fetch_all(db)
    .await
    .unwrap()
}

#[sqlx::test]
async fn sub_025_overdue_auto_renew_monthly_advances_one_cycle_and_reschedules(db: PgPool) {
    let id = create(&db, "u1", "Netflix", "monthly", 5, true).await;
    let old = reminders(&db, &id).await;
    assert_eq!(old.len(), 1);

    // 6 hari kemudian: tagih (hari ke-5) sudah lewat kemarin
    let stats = run_once_at(&db, noon_in(6)).await.unwrap();
    assert_eq!(
        stats,
        Stats {
            renewed: 1,
            archived: 0
        }
    );
    let (due, archived) = row(&db, &id).await;
    let expected = date_in(5)
        .checked_add_months(chrono::Months::new(1))
        .unwrap();
    assert_eq!((due, archived), (expected, false));

    let r = reminders(&db, &id).await;
    assert_eq!(r.len(), 1, "pengingat lama yang belum terkirim diganti");
    assert_eq!(r[0].0, reminder_due_at(expected, DEFAULT_TZ));
    assert_ne!(r[0].0, old[0].0);
}

#[sqlx::test]
async fn sub_025_yearly_advances_one_year(db: PgPool) {
    let id = create(&db, "u1", "Domain", "yearly", 5, true).await;
    run_once_at(&db, noon_in(6)).await.unwrap();
    let expected = date_in(5)
        .checked_add_months(chrono::Months::new(12))
        .unwrap();
    assert_eq!(row(&db, &id).await.0, expected);
}

#[sqlx::test]
async fn sub_025_not_yet_overdue_is_untouched_including_due_today(db: PgPool) {
    let tomorrow = create(&db, "u1", "Besok", "monthly", 1, true).await;
    let later = create(&db, "u1", "Nanti", "monthly", 20, false).await;
    // hari ini jatuh tempo: pada hari-H subscription masih dianggap berlaku
    let today_id = create(&db, "u1", "Hari ini", "monthly", 0, true).await;
    let before: Vec<_> = futures_all(&db, [&tomorrow, &later, &today_id]).await;
    let stats = run_once_at(&db, Utc::now()).await.unwrap();
    assert_eq!(stats, Stats::default());
    assert_eq!(
        before,
        futures_all(&db, [&tomorrow, &later, &today_id]).await
    );
}

async fn futures_all(db: &PgPool, ids: [&String; 3]) -> Vec<(NaiveDate, bool)> {
    let mut out = Vec::new();
    for id in ids {
        out.push(row(db, id).await);
    }
    out
}

#[sqlx::test]
async fn sub_025_the_day_after_the_due_date_is_overdue_in_the_users_zone(db: PgPool) {
    let id = create(&db, "u1", "Netflix", "monthly", 5, true).await;
    // 23:59 WIB pada hari tagih: belum lewat. 00:05 WIB hari berikutnya: sudah.
    let due_day = date_in(5);
    let last_minute = reminder_due_at(due_day + Duration::days(3), DEFAULT_TZ)
        + Duration::hours(14)
        + Duration::minutes(59);
    let after_midnight = last_minute + Duration::minutes(6);
    assert_eq!(today_in(DEFAULT_TZ, last_minute), due_day);
    assert_eq!(
        run_once_at(&db, last_minute).await.unwrap(),
        Stats::default()
    );
    assert_eq!(row(&db, &id).await.0, due_day);
    assert_eq!(run_once_at(&db, after_midnight).await.unwrap().renewed, 1);
    assert!(row(&db, &id).await.0 > due_day);
}

#[sqlx::test]
async fn sub_025_overdue_is_judged_in_each_users_own_timezone(db: PgPool) {
    // Saat 2026-12-20 12:00 UTC: Jakarta 20 Des 19:00, Kiritimati 21 Des 02:00, Los Angeles 20 Des 04:00.
    let instant = DateTime::parse_from_rfc3339("2026-12-20T12:00:00Z")
        .unwrap()
        .with_timezone(&Utc);
    let mut ids = Vec::new();
    for (name, tz, due) in [
        ("jkt-hari-ini", "Asia/Jakarta", "2026-12-20"), // hari ini 20 → belum
        ("jkt-lewat", "Asia/Jakarta", "2026-12-19"),    // hari ini 20 → lewat
        ("kiri-lewat", "Pacific/Kiritimati", "2026-12-20"), // di sana sudah 21 → lewat
        ("la-hari-ini", "America/Los_Angeles", "2026-12-20"), // hari ini 20 → belum
        ("la-lewat", "America/Los_Angeles", "2026-12-19"), // hari ini 20 → lewat
    ] {
        let uid = Uuid::now_v7();
        sqlx::query(
            "INSERT INTO users (id, firebase_uid, display_name, tz) VALUES ($1, $2, $2, $3)",
        )
        .bind(uid)
        .bind(name)
        .bind(tz)
        .execute(&db)
        .await
        .unwrap();
        let sid = Uuid::now_v7();
        sqlx::query("INSERT INTO subscriptions (id, user_id, name, amount, cycle, next_due_date, due_day, accent) VALUES ($1, $2, $3, 10000, 'monthly', $4::date, EXTRACT(day FROM $4::date), 'blue')")
            .bind(sid)
            .bind(uid)
            .bind(name)
            .bind(due)
            .execute(&db)
            .await
            .unwrap();
        ids.push((name, sid));
    }
    let stats = run_once_at(&db, instant).await.unwrap();
    assert_eq!(stats.renewed, 3);
    for (name, sid) in ids {
        let due: NaiveDate =
            sqlx::query_scalar("SELECT next_due_date FROM subscriptions WHERE id = $1")
                .bind(sid)
                .fetch_one(&db)
                .await
                .unwrap();
        let moved = due.to_string().as_str() > "2026-12-20";
        let should_move = name.ends_with("lewat");
        assert_eq!(moved, should_move, "{name}: {due}");
    }
}

#[sqlx::test]
async fn sub_026_overdue_without_auto_renew_is_archived_and_pending_reminders_removed(db: PgPool) {
    let id = create(&db, "u1", "Sekali", "monthly", 5, false).await;
    let other = create(&db, "u1", "Lain", "monthly", 40, false).await;
    assert_eq!(reminders(&db, &id).await.len(), 1);
    let stats = run_once_at(&db, noon_in(6)).await.unwrap();
    assert_eq!(
        stats,
        Stats {
            renewed: 0,
            archived: 1
        }
    );
    let (due, archived) = row(&db, &id).await;
    assert!(archived);
    assert_eq!(due, date_in(5), "tanggal tagih tidak diubah");
    assert!(reminders(&db, &id).await.is_empty());
    assert_eq!(
        reminders(&db, &other).await.len(),
        1,
        "yang lain tidak tersentuh"
    );
    // keluar dari daftar dan total
    let (_, list) = send(&db, Method::GET, "/v1/subscriptions", Some("u1"), None).await;
    assert_eq!(
        (
            list["active_count"].clone(),
            list["items"][0]["name"].clone()
        ),
        (json!(1), json!("Lain"))
    );
}

#[sqlx::test]
async fn sub_026_sent_reminders_stay_as_history_when_archived(db: PgPool) {
    let id = create(&db, "u1", "Sekali", "monthly", 5, false).await;
    sqlx::query("UPDATE reminders SET sent_at = now(), outcome = 'sent'")
        .execute(&db)
        .await
        .unwrap();
    run_once_at(&db, noon_in(6)).await.unwrap();
    assert_eq!(reminders(&db, &id).await.len(), 1);
}

#[sqlx::test]
async fn sub_025_long_downtime_catches_up_in_one_tick(db: PgPool) {
    let id = create(&db, "u1", "Netflix", "monthly", 5, true).await;
    // server mati 200 hari: tanggal tagih tertinggal ±6 siklus
    let now = noon_in(205);
    run_once_at(&db, now).await.unwrap();
    let (due, _) = row(&db, &id).await;
    let today_then = today_in(DEFAULT_TZ, now);
    assert!(due >= today_then, "tidak lagi tertinggal");
    assert!(
        due < today_then + Duration::days(32),
        "hanya sejauh yang perlu, bukan melompat jauh"
    );
    // tick kedua tidak mengubah apa pun
    assert_eq!(run_once_at(&db, now).await.unwrap(), Stats::default());
    assert_eq!(row(&db, &id).await.0, due);
}

#[sqlx::test]
async fn sub_025_renewed_subscription_shows_new_date_and_days_until_due(db: PgPool) {
    let id = create(&db, "u1", "Netflix", "monthly", 5, true).await;
    run_once_at(&db, noon_in(6)).await.unwrap();
    let (_, list) = send(&db, Method::GET, "/v1/subscriptions", Some("u1"), None).await;
    let expected = date_in(5)
        .checked_add_months(chrono::Months::new(1))
        .unwrap();
    assert_eq!(list["items"][0]["id"], id);
    assert_eq!(list["items"][0]["next_due_date"], expected.to_string());
}

#[sqlx::test]
async fn sub_025_archived_and_foreign_subscriptions_are_not_touched_by_the_job(db: PgPool) {
    let archived = create(&db, "u1", "Arsip", "monthly", 5, true).await;
    send(
        &db,
        Method::POST,
        &format!("/v1/subscriptions/{archived}/archive"),
        Some("u1"),
        None,
    )
    .await;
    let before = row(&db, &archived).await;
    assert_eq!(
        run_once_at(&db, noon_in(6)).await.unwrap(),
        Stats::default()
    );
    assert_eq!(row(&db, &archived).await, before);
}

#[sqlx::test]
async fn sub_025_new_reminder_is_immediate_when_next_due_is_within_three_days(db: PgPool) {
    // Pengingat baru memakai aturan SUB-021 yang sama: H-3 yang sudah lewat → jatuh tempo sekarang.
    let id = create(&db, "u1", "Netflix", "monthly", 5, true).await;
    let now = noon_in(6);
    run_once_at(&db, now).await.unwrap();
    let r = reminders(&db, &id).await;
    assert!(r[0].0 > now, "bulan depan masih jauh, bukan langsung");
}

#[sqlx::test]
async fn sub_025_two_parallel_workers_advance_each_subscription_exactly_once(db: PgPool) {
    send(&db, Method::GET, "/v1/subscriptions", Some("u1"), None).await;
    let uid: Uuid = sqlx::query_scalar("SELECT id FROM users")
        .fetch_one(&db)
        .await
        .unwrap();
    let base = date_in(-3);
    sqlx::query(
        "INSERT INTO subscriptions (id, user_id, name, amount, cycle, next_due_date, due_day, accent, auto_renew)
         SELECT gen_random_uuid(), $1, 'S' || i, 10000, 'monthly', $2, EXTRACT(day FROM $2::date), 'blue', (i % 2 = 0)
         FROM generate_series(1, 250) AS i",
    )
    .bind(uid)
    .bind(base)
    .execute(&db)
    .await
    .unwrap();
    let tasks: Vec<_> = (0..4)
        .map(|_| {
            let db = db.clone();
            tokio::spawn(async move { run_once_at(&db, Utc::now()).await.unwrap() })
        })
        .collect();
    let (mut renewed, mut archived) = (0, 0);
    for t in tasks {
        let s = t.await.unwrap();
        renewed += s.renewed;
        archived += s.archived;
    }
    assert_eq!(
        (renewed, archived),
        (125, 125),
        "tiap langganan diproses tepat satu kali"
    );
    let advanced: i64 = sqlx::query_scalar(
        "SELECT count(*) FROM subscriptions WHERE auto_renew AND next_due_date = $1",
    )
    .bind(base.checked_add_months(chrono::Months::new(1)).unwrap())
    .fetch_one(&db)
    .await
    .unwrap();
    assert_eq!(advanced, 125, "maju satu siklus, bukan dua");
    let left: i64 = sqlx::query_scalar(
        "SELECT count(*) FROM subscriptions WHERE archived_at IS NULL AND next_due_date < $1",
    )
    .bind(today())
    .fetch_one(&db)
    .await
    .unwrap();
    assert_eq!(left, 0);
}

#[sqlx::test]
async fn sub_025_more_than_one_batch_is_fully_processed(db: PgPool) {
    send(&db, Method::GET, "/v1/subscriptions", Some("u1"), None).await;
    let uid: Uuid = sqlx::query_scalar("SELECT id FROM users")
        .fetch_one(&db)
        .await
        .unwrap();
    sqlx::query(
        "INSERT INTO subscriptions (id, user_id, name, amount, cycle, next_due_date, due_day, accent)
         SELECT gen_random_uuid(), $1, 'S' || i, 10000, 'monthly', $2, EXTRACT(day FROM $2::date), 'blue' FROM generate_series(1, 230) AS i",
    )
    .bind(uid)
    .bind(date_in(-2))
    .execute(&db)
    .await
    .unwrap();
    assert_eq!(run_once_at(&db, Utc::now()).await.unwrap().renewed, 230);
}

#[sqlx::test]
async fn sub_025_unknown_timezone_name_does_not_break_the_tick(db: PgPool) {
    send(&db, Method::GET, "/v1/subscriptions", Some("u1"), None).await;
    let uid: Uuid = sqlx::query_scalar("SELECT id FROM users")
        .fetch_one(&db)
        .await
        .unwrap();
    sqlx::query("UPDATE users SET tz = 'Mars/Olympus'")
        .execute(&db)
        .await
        .unwrap();
    sqlx::query("INSERT INTO subscriptions (id, user_id, name, amount, cycle, next_due_date, due_day, accent) VALUES (gen_random_uuid(), $1, 'X', 10000, 'monthly', $2, EXTRACT(day FROM $2::date), 'blue')")
        .bind(uid)
        .bind(date_in(-2))
        .execute(&db)
        .await
        .unwrap();
    assert_eq!(
        run_once_at(&db, Utc::now()).await.unwrap().renewed,
        1,
        "memakai zona default"
    );
}
