//! SUB-028: hari tagih jangkar (`subscriptions.due_day`). Rollover harian lewat
//! `rollover::run_once_at` memajukan tanggal dari jangkar, PATCH tanggal tagih memindahkan
//! jangkar, dan migrasi mengisi jangkar data lama.

mod common;

use axum::{
    body::Body,
    http::{Method, Request, header},
};
use chrono::{DateTime, Datelike, Duration, NaiveDate, Utc};
use common::*;
use http_body_util::BodyExt;
use serde_json::{Value, json};
use sqlx::PgPool;
use stashly_api::{
    app,
    subscriptions::rollover::run_once_at,
    time::{DEFAULT_TZ, reminder_due_at, today_in},
};
use tower::ServiceExt;
use uuid::Uuid;

async fn send(
    db: &PgPool,
    method: Method,
    uri: &str,
    uid: &str,
    body: Option<Value>,
) -> (u16, Value) {
    let mut req = Request::builder().method(method).uri(uri).header(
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

fn d(y: i32, m: u32, day: u32) -> NaiveDate {
    NaiveDate::from_ymd_opt(y, m, day).unwrap()
}

/// Tahun depan, supaya tanggal 31 Jan selalu ≥ hari ini (validasi SUB-001) kapan pun test jalan.
fn next_year() -> i32 {
    today_in(DEFAULT_TZ, Utc::now()).year() + 1
}

fn end_of_feb(y: i32) -> NaiveDate {
    d(y, 3, 1).pred_opt().unwrap()
}

/// Pukul 12:00 WIB pada `date`: (date + 3 hari − 3 hari) 09:00 + 3 jam.
fn noon_on(date: NaiveDate) -> DateTime<Utc> {
    reminder_due_at(date + Duration::days(3), DEFAULT_TZ) + Duration::hours(3)
}

async fn create(db: &PgPool, cycle: &str, due: NaiveDate) -> String {
    let body = json!({
        "name": "Netflix", "amount": 186_000, "cycle": cycle, "next_due_date": due.to_string(),
        "accent": "red",
    });
    let (status, s) = send(db, Method::POST, "/v1/subscriptions", "u1", Some(body)).await;
    assert_eq!(status, 201, "{s}");
    s["id"].as_str().unwrap().to_string()
}

async fn patch(db: &PgPool, id: &str, body: Value) {
    let uri = format!("/v1/subscriptions/{id}");
    let (status, s) = send(db, Method::PATCH, &uri, "u1", Some(body)).await;
    assert_eq!(status, 200, "{s}");
}

/// (next_due_date, due_day)
async fn row(db: &PgPool, id: &str) -> (NaiveDate, i16) {
    sqlx::query_as("SELECT next_due_date, due_day FROM subscriptions WHERE id = $1")
        .bind(id.parse::<Uuid>().unwrap())
        .fetch_one(db)
        .await
        .unwrap()
}

async fn pending_reminder(db: &PgPool, id: &str) -> DateTime<Utc> {
    sqlx::query_scalar(
        "SELECT due_at FROM reminders
         WHERE kind = 'subscription_due' AND ref_id = $1 AND sent_at IS NULL",
    )
    .bind(id.parse::<Uuid>().unwrap())
    .fetch_one(db)
    .await
    .unwrap()
}

/// Satu tick tiap hari setelah tanggal tagih, lalu kembalikan tanggal tagih baru.
async fn tick_after(db: &PgPool, id: &str, due: NaiveDate) -> NaiveDate {
    let stats = run_once_at(db, noon_on(due + Duration::days(1)))
        .await
        .unwrap();
    assert_eq!(stats.renewed, 1);
    row(db, id).await.0
}

#[sqlx::test]
async fn sub_028_daily_rollover_returns_to_anchor_day(db: PgPool) {
    let y = next_year();
    let id = create(&db, "monthly", d(y, 1, 31)).await;
    assert_eq!(row(&db, &id).await, (d(y, 1, 31), 31));

    let mut due = d(y, 1, 31);
    for expected in [end_of_feb(y), d(y, 3, 31), d(y, 4, 30), d(y, 5, 31)] {
        due = tick_after(&db, &id, due).await;
        assert_eq!(due, expected);
        assert_eq!(row(&db, &id).await.1, 31, "rollover tidak mengubah jangkar");
        // pengingat H-3 tetap dijadwalkan ulang ke tanggal baru
        assert_eq!(
            pending_reminder(&db, &id).await,
            reminder_due_at(expected, DEFAULT_TZ)
        );
    }

    // tick kedua di hari yang sama tidak memajukan lagi
    let stats = run_once_at(&db, noon_on(d(y, 5, 1))).await.unwrap();
    assert_eq!(stats.renewed, 0);
    assert_eq!(row(&db, &id).await.0, d(y, 5, 31));
}

#[sqlx::test]
async fn sub_028_long_downtime_lands_on_anchor_day(db: PgPool) {
    let y = next_year();
    let id = create(&db, "monthly", d(y, 1, 31)).await;
    // server mati sejak 31 Jan sampai 15 Jun: satu tick langsung ke 30 Jun
    run_once_at(&db, noon_on(d(y, 6, 15))).await.unwrap();
    assert_eq!(row(&db, &id).await, (d(y, 6, 30), 31));
    run_once_at(&db, noon_on(d(y, 7, 1))).await.unwrap();
    assert_eq!(row(&db, &id).await.0, d(y, 7, 31));
}

#[sqlx::test]
async fn sub_028_yearly_leap_day_returns_in_next_leap_year(db: PgPool) {
    let leap = (next_year()..)
        .find(|y| d(*y, 3, 1).pred_opt().unwrap().day() == 29)
        .unwrap();
    let id = create(&db, "yearly", d(leap, 2, 29)).await;
    let mut due = d(leap, 2, 29);
    for k in 1..=4 {
        due = tick_after(&db, &id, due).await;
        assert_eq!(due, end_of_feb(leap + k));
    }
    assert_eq!(row(&db, &id).await, (d(leap + 4, 2, 29), 29));
}

#[sqlx::test]
async fn sub_028_patching_the_due_date_moves_the_anchor(db: PgPool) {
    let y = next_year();
    let id = create(&db, "monthly", d(y, 1, 31)).await;
    let feb = tick_after(&db, &id, d(y, 1, 31)).await;
    assert_eq!(row(&db, &id).await, (end_of_feb(y), 31));

    // form edit mengirim ulang tanggal yang sama beserta field lain: jangkar tetap 31
    patch(
        &db,
        &id,
        json!({ "name": "Netflix HD", "next_due_date": feb.to_string() }),
    )
    .await;
    assert_eq!(row(&db, &id).await, (feb, 31));
    // mengubah nominal saja tidak menyentuh jangkar
    patch(&db, &id, json!({ "amount": 200_000 })).await;
    assert_eq!(row(&db, &id).await.1, 31);
    // dan rollover berikutnya tetap kembali ke tanggal 31
    assert_eq!(tick_after(&db, &id, feb).await, d(y, 3, 31));

    // pengguna memilih tanggal baru: jangkar mengikuti hari tanggal itu
    patch(
        &db,
        &id,
        json!({ "next_due_date": d(y, 4, 30).to_string() }),
    )
    .await;
    assert_eq!(row(&db, &id).await, (d(y, 4, 30), 30));
    assert_eq!(tick_after(&db, &id, d(y, 4, 30)).await, d(y, 5, 30));
    assert_eq!(tick_after(&db, &id, d(y, 5, 30)).await, d(y, 6, 30));

    // tanggal baru di akhir Februari: jangkar ikut turun (pilihan pengguna), 28 atau 29
    let feb_end = end_of_feb(y + 1);
    patch(&db, &id, json!({ "next_due_date": feb_end.to_string() })).await;
    assert_eq!(row(&db, &id).await, (feb_end, feb_end.day() as i16));
    assert_eq!(
        tick_after(&db, &id, feb_end).await,
        d(y + 1, 3, feb_end.day())
    );
}

#[sqlx::test(migrations = false)]
async fn sub_028_migration_backfills_anchor_from_next_due_date(db: PgPool) {
    let migrator = sqlx::migrate!("./migrations");
    migrator.run_to(2, &db).await.unwrap();
    let user = Uuid::now_v7();
    sqlx::query("INSERT INTO users (id, firebase_uid, display_name) VALUES ($1, 'u1', 'Raka')")
        .bind(user)
        .execute(&db)
        .await
        .unwrap();
    for (name, due) in [
        ("A", d(2027, 2, 28)),
        ("B", d(2027, 1, 31)),
        ("C", d(2027, 3, 5)),
    ] {
        sqlx::query(
            "INSERT INTO subscriptions (id, user_id, name, amount, cycle, next_due_date, accent)
             VALUES ($1, $2, $3, 10000, 'monthly', $4, 'red')",
        )
        .bind(Uuid::now_v7())
        .bind(user)
        .bind(name)
        .bind(due)
        .execute(&db)
        .await
        .unwrap();
    }
    migrator.run(&db).await.unwrap();

    let rows: Vec<(String, i16)> =
        sqlx::query_as("SELECT name, due_day FROM subscriptions ORDER BY name")
            .fetch_all(&db)
            .await
            .unwrap();
    assert_eq!(rows, [("A".into(), 28), ("B".into(), 31), ("C".into(), 5)]);
    // jangkar wajib dan dibatasi 1..31
    let bad = sqlx::query("UPDATE subscriptions SET due_day = 32 WHERE name = 'A'")
        .execute(&db)
        .await;
    assert!(bad.is_err());
}
