//! VLT-030 (push setoran) dan VLT-031 (push target tercapai) lewat loop `notify` sungguhan dan
//! server FCM palsu.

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

async fn create(db: &PgPool, uid: &str, name: &str, target: i64) -> Value {
    let body =
        json!({ "name": name, "target_amount": target, "target_date": date_in(30).to_string() });
    let (st, v) = send(db, Method::POST, "/v1/vaults", Some(uid), Some(body)).await;
    assert_eq!(st, 201, "{v}");
    v
}

async fn join(db: &PgPool, uid: &str, code: &str) -> (u16, Value) {
    send(
        db,
        Method::POST,
        "/v1/vaults/join",
        Some(uid),
        Some(json!({ "invite_code": code })),
    )
    .await
}

async fn device(db: &PgPool, uid: &str, token: &str) {
    send(db, Method::GET, "/v1/me", Some(uid), None).await;
    sqlx::query("INSERT INTO devices (id, user_id, fcm_token, platform) SELECT $1, id, $3, 'android' FROM users WHERE firebase_uid = $2")
        .bind(Uuid::now_v7())
        .bind(uid)
        .bind(token)
        .execute(db)
        .await
        .unwrap();
}

async fn name_of(db: &PgPool, uid: &str) -> String {
    sqlx::query_scalar("SELECT display_name FROM users WHERE firebase_uid = $1")
        .bind(uid)
        .fetch_one(db)
        .await
        .unwrap()
}

async fn deposit(db: &PgPool, uid: &str, vault: &str, amount: i64) -> (u16, Value) {
    send(
        db,
        Method::POST,
        &format!("/v1/vaults/{vault}/entries"),
        Some(uid),
        Some(json!({ "amount": amount })),
    )
    .await
}

fn id(v: &Value) -> String {
    v["id"].as_str().unwrap().to_string()
}

/// Brankas "Liburan Bali" (target 1.000.000) dengan raka (owner), nadia, dewi; semuanya punya perangkat.
async fn setup(db: &PgPool) -> String {
    let v = create(db, "raka", "Liburan Bali", 1_000_000).await;
    let code = v["invite_code"].as_str().unwrap().to_string();
    for u in ["raka", "nadia", "dewi"] {
        device(db, u, &format!("hp-{u}")).await;
    }
    join(db, "nadia", &code).await;
    join(db, "dewi", &code).await;
    id(&v)
}

async fn pump(db: &PgPool) -> (common::fake_fcm::Fake, Stats) {
    let (fake, fcm) = fake_fcm(std::time::Duration::ZERO).await;
    let stats = run_once(db, &fcm, render).await.unwrap();
    (fake, stats)
}

/// (token, title, body) tiap push, urut token lalu judul.
fn pushes(fake: &common::fake_fcm::Fake) -> Vec<(String, String, String)> {
    let mut v: Vec<_> = fake
        .calls()
        .iter()
        .map(|c| {
            let m = &c["message"];
            (
                m["token"].as_str().unwrap().to_string(),
                m["notification"]["title"].as_str().unwrap().to_string(),
                m["notification"]["body"].as_str().unwrap().to_string(),
            )
        })
        .collect();
    v.sort();
    v
}

#[sqlx::test]
async fn vlt_030_a_deposit_notifies_every_other_member_but_not_the_depositor(db: PgPool) {
    let vid = setup(&db).await;
    assert_eq!(deposit(&db, "nadia", &vid, 250_000).await.0, 201);
    let (fake, stats) = pump(&db).await;
    let nadia = name_of(&db, "nadia").await;
    let want = format!("{nadia} setor Rp 250.000 ke Liburan Bali");
    let got = pushes(&fake);
    assert_eq!(
        got.iter().map(|p| p.0.as_str()).collect::<Vec<_>>(),
        ["hp-dewi", "hp-raka"]
    );
    assert!(got.iter().all(|p| p.2 == want), "{got:?}");
    assert_eq!(stats.sent, 2);
    let route = fake.calls()[0]["message"]["data"]["route"]
        .as_str()
        .unwrap()
        .to_string();
    assert_eq!(route, format!("/vaults/{vid}"));
    // dikirim sekali saja
    let (again, _) = pump(&db).await;
    assert!(again.calls().is_empty());
}

#[sqlx::test]
async fn vlt_030_members_with_notifications_off_or_without_devices_are_skipped_quietly(db: PgPool) {
    let vid = setup(&db).await;
    sqlx::query("UPDATE users SET notify_enabled = false WHERE firebase_uid = 'dewi'")
        .execute(&db)
        .await
        .unwrap();
    send(&db, Method::GET, "/v1/me", Some("tamu"), None).await; // anggota tanpa perangkat
    let code = send(
        &db,
        Method::GET,
        &format!("/v1/vaults/{vid}"),
        Some("raka"),
        None,
    )
    .await
    .1["invite_code"]
        .as_str()
        .unwrap()
        .to_string();
    join(&db, "tamu", &code).await;
    deposit(&db, "nadia", &vid, 10_000).await;
    let (fake, stats) = pump(&db).await;
    assert_eq!(
        pushes(&fake)
            .iter()
            .map(|p| p.0.as_str())
            .collect::<Vec<_>>(),
        ["hp-raka"]
    );
    assert_eq!(stats.sent, 1);
    let pending: i64 = sqlx::query_scalar("SELECT count(*) FROM reminders WHERE sent_at IS NULL")
        .fetch_one(&db)
        .await
        .unwrap();
    assert_eq!(pending, 0, "yang dilewati tetap ditandai selesai");
}

#[sqlx::test]
async fn vlt_030_stale_notifications_are_dropped(db: PgPool) {
    let vid = setup(&db).await;
    // dibatalkan sebelum terkirim
    deposit(&db, "nadia", &vid, 100_000).await;
    let (_, page) = send(
        &db,
        Method::GET,
        &format!("/v1/vaults/{vid}/entries"),
        Some("nadia"),
        None,
    )
    .await;
    let entry = page["items"][0]["id"].as_str().unwrap().to_string();
    send(
        &db,
        Method::POST,
        &format!("/v1/vaults/{vid}/entries/{entry}/reverse"),
        Some("nadia"),
        None,
    )
    .await;
    // dewi keluar sebelum terkirim
    deposit(&db, "nadia", &vid, 200_000).await;
    send(
        &db,
        Method::POST,
        &format!("/v1/vaults/{vid}/leave"),
        Some("dewi"),
        None,
    )
    .await;
    let (fake, _) = pump(&db).await;
    let got = pushes(&fake);
    assert_eq!(got.len(), 1, "{got:?}");
    assert_eq!(got[0].0, "hp-raka");
    assert!(got[0].2.contains("200.000"));
}

#[sqlx::test]
async fn vlt_030_an_archived_vault_sends_nothing_and_reversals_never_notify(db: PgPool) {
    let vid = setup(&db).await;
    deposit(&db, "nadia", &vid, 100_000).await;
    send(
        &db,
        Method::POST,
        &format!("/v1/vaults/{vid}/archive"),
        Some("raka"),
        None,
    )
    .await;
    let (fake, _) = pump(&db).await;
    assert!(fake.calls().is_empty());

    let v2 = create(&db, "raka", "Lain", 1_000_000).await;
    join(&db, "nadia", v2["invite_code"].as_str().unwrap()).await;
    deposit(&db, "nadia", &id(&v2), 5_000).await;
    pump(&db).await;
    let (_, page) = send(
        &db,
        Method::GET,
        &format!("/v1/vaults/{}/entries", id(&v2)),
        Some("nadia"),
        None,
    )
    .await;
    let entry = page["items"][0]["id"].as_str().unwrap().to_string();
    send(
        &db,
        Method::POST,
        &format!("/v1/vaults/{}/entries/{entry}/reverse", id(&v2)),
        Some("nadia"),
        None,
    )
    .await;
    let n: i64 = sqlx::query_scalar(
        "SELECT count(*) FROM reminders WHERE kind = 'vault_deposit' AND sent_at IS NULL",
    )
    .fetch_one(&db)
    .await
    .unwrap();
    assert_eq!(n, 0, "pembatalan tidak membuat pengingat");
}

#[sqlx::test]
async fn vlt_030_a_rejected_deposit_leaves_no_reminders(db: PgPool) {
    let vid = setup(&db).await;
    assert_eq!(deposit(&db, "nadia", &vid, 0).await.0, 422);
    assert_eq!(deposit(&db, "orang-asing", &vid, 1000).await.0, 404);
    let n: i64 = sqlx::query_scalar("SELECT count(*) FROM reminders")
        .fetch_one(&db)
        .await
        .unwrap();
    assert_eq!(n, 0);
}

#[sqlx::test]
async fn vlt_031_reaching_the_target_notifies_everyone_once_even_after_dips(db: PgPool) {
    let vid = setup(&db).await;
    deposit(&db, "nadia", &vid, 600_000).await;
    pump(&db).await; // hanya push setoran
    let reached = |f: &common::fake_fcm::Fake| {
        pushes(f)
            .into_iter()
            .filter(|p| p.1.starts_with("Target"))
            .collect::<Vec<_>>()
    };
    let n: i64 = sqlx::query_scalar("SELECT count(*) FROM reminders WHERE kind = 'vault_reached'")
        .fetch_one(&db)
        .await
        .unwrap();
    assert_eq!(n, 0, "belum tercapai");

    deposit(&db, "dewi", &vid, 400_000).await; // tepat 100%
    let (fake, _) = pump(&db).await;
    let r = reached(&fake);
    assert_eq!(
        r.iter().map(|p| p.0.as_str()).collect::<Vec<_>>(),
        ["hp-dewi", "hp-nadia", "hp-raka"],
        "semua anggota, termasuk penyetor"
    );
    assert!(r.iter().all(|p| p.1 == "Target Liburan Bali tercapai!"));

    // turun karena pembatalan, lalu naik lagi: tidak dikirim ulang
    let (_, page) = send(
        &db,
        Method::GET,
        &format!("/v1/vaults/{vid}/entries"),
        Some("dewi"),
        None,
    )
    .await;
    let entry = page["items"][0]["id"].as_str().unwrap().to_string();
    send(
        &db,
        Method::POST,
        &format!("/v1/vaults/{vid}/entries/{entry}/reverse"),
        Some("dewi"),
        None,
    )
    .await;
    assert_eq!(
        send(
            &db,
            Method::GET,
            &format!("/v1/vaults/{vid}"),
            Some("dewi"),
            None
        )
        .await
        .1["percent"],
        60
    );
    deposit(&db, "dewi", &vid, 500_000).await;
    let (fake, _) = pump(&db).await;
    assert!(reached(&fake).is_empty(), "tepat satu kali");
    let per_user: Vec<i64> = sqlx::query_scalar(
        "SELECT count(*) FROM reminders WHERE kind = 'vault_reached' GROUP BY user_id",
    )
    .fetch_all(&db)
    .await
    .unwrap();
    assert_eq!(per_user, [1, 1, 1]);
}

#[sqlx::test]
async fn vlt_031_one_big_deposit_that_overshoots_also_triggers_it(db: PgPool) {
    let vid = setup(&db).await;
    deposit(&db, "raka", &vid, 5_000_000).await;
    let (fake, _) = pump(&db).await;
    let titles: Vec<_> = pushes(&fake).into_iter().map(|p| (p.0, p.1)).collect();
    assert_eq!(
        titles.iter().filter(|p| p.1.starts_with("Target")).count(),
        3
    );
    assert_eq!(titles.iter().filter(|p| p.1 == "Setoran baru").count(), 2);
}

#[sqlx::test]
async fn vlt_031_parallel_deposits_crossing_the_target_notify_each_member_exactly_once(db: PgPool) {
    let vid = setup(&db).await;
    let tasks: Vec<_> = (0..12)
        .map(|i| {
            let (db, vid) = (db.clone(), vid.clone());
            tokio::spawn(async move {
                deposit(&db, ["raka", "nadia", "dewi"][i % 3], &vid, 100_000)
                    .await
                    .0
            })
        })
        .collect();
    for t in tasks {
        assert_eq!(t.await.unwrap(), 201);
    }
    // tiga worker sekaligus
    let (fake, fcm) = fake_fcm(std::time::Duration::from_millis(5)).await;
    let fcm = std::sync::Arc::new(fcm);
    let handles: Vec<_> = (0..3)
        .map(|_| {
            let (db, fcm) = (db.clone(), fcm.clone());
            tokio::spawn(async move { run_once(&db, &fcm, render).await.unwrap() })
        })
        .collect();
    for h in handles {
        h.await.unwrap();
    }
    let all = pushes(&fake);
    assert_eq!(
        all.iter().filter(|p| p.1.starts_with("Target")).count(),
        3,
        "satu per anggota"
    );
    assert_eq!(
        all.iter().filter(|p| p.1 == "Setoran baru").count(),
        12 * 2,
        "tiap setoran ke dua anggota lain"
    );
}
