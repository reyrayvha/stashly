//! SUB-022: pengingat langganan tidak pernah terkirim dua kali, juga bila beberapa worker (instance)
//! berjalan bersamaan atau proses dimulai ulang. Memakai renderer produksi `notify::render` dan
//! server FCM palsu; baris langganan dan pengingat diisi langsung lewat SQL supaya jumlahnya besar.

mod common;

use std::{collections::BTreeMap, sync::Arc, time::Duration};

use chrono::{Duration as Days, NaiveDate, Utc};
use common::{fake_fcm::fake_fcm, *};
use serde_json::Value;
use sqlx::PgPool;
use stashly_api::{
    notify::{FcmClient, Stats, render, run_once},
    subscriptions::rollover,
    time::{DEFAULT_TZ, today_in},
};
use uuid::Uuid;

fn today() -> NaiveDate {
    today_in(DEFAULT_TZ, Utc::now())
}

/// Pengguna dengan perangkat, dibuat lewat login sungguhan (GET /me).
async fn user(db: &PgPool, uid: &str, tokens: &[&str]) -> Uuid {
    use axum::{
        body::Body,
        http::{Request, header},
    };
    use tower::ServiceExt;
    let req = Request::get("/v1/me")
        .header(
            header::AUTHORIZATION,
            format!("Bearer {}", sign(&claims(uid))),
        )
        .body(Body::empty())
        .unwrap();
    let res = stashly_api::app(state(db.clone()))
        .oneshot(req)
        .await
        .unwrap();
    assert_eq!(res.status(), 200);
    let id: Uuid = sqlx::query_scalar("SELECT id FROM users WHERE firebase_uid = $1")
        .bind(uid)
        .fetch_one(db)
        .await
        .unwrap();
    for t in tokens {
        sqlx::query(
            "INSERT INTO devices (id, user_id, fcm_token, platform) VALUES ($1, $2, $3, 'android')",
        )
        .bind(Uuid::now_v7())
        .bind(id)
        .bind(t)
        .execute(db)
        .await
        .unwrap();
    }
    id
}

/// `n` langganan bernama `Sub {i}` yang jatuh tempo `due_in` hari lagi, masing-masing dengan satu
/// pengingat yang sudah jatuh tempo (siap kirim).
async fn seed(db: &PgPool, user: Uuid, n: i32, due_in: i64, prefix: &str) {
    sqlx::query(
        "INSERT INTO subscriptions (id, user_id, name, amount, cycle, next_due_date, due_day, accent)
         SELECT gen_random_uuid(), $1, $4 || i, 10000, 'monthly', $2, EXTRACT(day FROM $2::date), 'blue'
         FROM generate_series(1, $3) AS i",
    )
    .bind(user)
    .bind(today() + Days::days(due_in))
    .bind(n)
    .bind(prefix)
    .execute(db)
    .await
    .unwrap();
    sqlx::query(
        "INSERT INTO reminders (id, user_id, kind, ref_id, due_at)
         SELECT gen_random_uuid(), user_id, 'subscription_due', id, now() - interval '1 minute'
         FROM subscriptions WHERE user_id = $1 AND name LIKE $2 || '%'",
    )
    .bind(user)
    .bind(prefix)
    .execute(db)
    .await
    .unwrap();
}

/// Jumlah push per judul untuk satu token perangkat.
fn per_title(calls: &[Value], token: &str) -> BTreeMap<String, usize> {
    let mut m = BTreeMap::new();
    for c in calls.iter().filter(|c| c["message"]["token"] == token) {
        let title = c["message"]["notification"]["title"]
            .as_str()
            .unwrap()
            .to_string();
        *m.entry(title).or_default() += 1;
    }
    m
}

async fn pending(db: &PgPool) -> i64 {
    sqlx::query_scalar("SELECT count(*) FROM reminders WHERE sent_at IS NULL")
        .fetch_one(db)
        .await
        .unwrap()
}

/// `n` worker `notify` yang berjalan bersamaan (seperti `n` instance), hasilnya per worker.
async fn workers(db: &PgPool, fcm: &Arc<FcmClient>, n: usize) -> Vec<Stats> {
    let handles: Vec<_> = (0..n)
        .map(|_| {
            let (db, fcm) = (db.clone(), fcm.clone());
            tokio::spawn(async move { run_once(&db, &fcm, render).await.unwrap() })
        })
        .collect();
    let mut out = Vec::new();
    for h in handles {
        out.push(h.await.unwrap());
    }
    out
}

async fn fcm(delay_ms: u64) -> (common::fake_fcm::Fake, Arc<FcmClient>) {
    // Jeda kecil di server palsu memastikan worker benar-benar tumpang tindih.
    let (fake, client) = fake_fcm(Duration::from_millis(delay_ms)).await;
    (fake, Arc::new(client))
}

#[sqlx::test]
async fn sub_022_two_workers_send_every_subscription_reminder_exactly_once(db: PgPool) {
    let u = user(&db, "u1", &["hp-1"]).await;
    seed(&db, u, 60, 2, "Sub ").await;
    let (fake, client) = fcm(20).await;

    let stats = workers(&db, &client, 2).await;
    assert_eq!(stats.iter().map(|s| s.sent).sum::<u32>(), 60);

    let counts = per_title(&fake.calls(), "hp-1");
    assert_eq!(counts.len(), 60, "setiap langganan mendapat pengingatnya");
    assert!(
        counts.values().all(|c| *c == 1),
        "tidak ada yang terkirim dua kali: {counts:?}"
    );
    assert_eq!(fake.calls().len(), 60);
    assert_eq!(pending(&db).await, 0);
}

#[sqlx::test]
async fn sub_022_many_workers_still_send_exactly_once(db: PgPool) {
    let u = user(&db, "u1", &["hp-1"]).await;
    seed(&db, u, 250, 2, "Sub ").await; // lebih dari satu batch (100)
    let (fake, client) = fcm(5).await;
    // 6 worker bersamaan, lalu beberapa tick lagi sampai habis
    let mut sent: u32 = workers(&db, &client, 6).await.iter().map(|s| s.sent).sum();
    for _ in 0..4 {
        sent += workers(&db, &client, 3)
            .await
            .iter()
            .map(|s| s.sent)
            .sum::<u32>();
    }
    assert_eq!(sent, 250);
    let counts = per_title(&fake.calls(), "hp-1");
    assert_eq!(
        (counts.len(), counts.values().max().copied()),
        (250, Some(1))
    );
    assert_eq!(pending(&db).await, 0);
}

#[sqlx::test]
async fn sub_022_a_restarted_process_does_not_resend_what_was_already_sent(db: PgPool) {
    let u = user(&db, "u1", &["hp-1"]).await;
    seed(&db, u, 20, 2, "Sub ").await;
    let (fake, client) = fcm(0).await;
    workers(&db, &client, 1).await;
    assert_eq!(fake.calls().len(), 20);
    // "restart": klien dan koneksi baru, state hanya di database
    let (fake2, client2) = fcm(0).await;
    let again = workers(&db, &client2, 2).await;
    assert!(again.iter().all(|s| *s == Stats::default()));
    assert!(
        fake2.calls().is_empty(),
        "pengingat yang sudah tercatat terkirim tidak dikirim lagi"
    );
}

#[sqlx::test]
async fn sub_022_every_device_gets_each_reminder_once_even_with_parallel_workers(db: PgPool) {
    let u = user(&db, "u1", &["hp-a", "hp-b"]).await;
    seed(&db, u, 40, 2, "Sub ").await;
    let (fake, client) = fcm(10).await;
    workers(&db, &client, 3).await;
    for token in ["hp-a", "hp-b"] {
        let counts = per_title(&fake.calls(), token);
        assert_eq!(
            (counts.len(), counts.values().max().copied()),
            (40, Some(1)),
            "{token}"
        );
    }
}

#[sqlx::test]
async fn sub_022_users_only_receive_their_own_reminders_under_parallel_load(db: PgPool) {
    let a = user(&db, "u1", &["hp-a"]).await;
    let b = user(&db, "u2", &["hp-b"]).await;
    seed(&db, a, 30, 2, "Aaa ").await;
    seed(&db, b, 30, 2, "Bbb ").await;
    let (fake, client) = fcm(10).await;
    workers(&db, &client, 4).await;
    let (ca, cb) = (
        per_title(&fake.calls(), "hp-a"),
        per_title(&fake.calls(), "hp-b"),
    );
    assert!(ca.keys().all(|t| t.contains("Aaa ")) && cb.keys().all(|t| t.contains("Bbb ")));
    assert_eq!((ca.len(), cb.len()), (30, 30));
    assert!(ca.values().chain(cb.values()).all(|c| *c == 1));
}

#[sqlx::test]
async fn sub_023_workers_racing_with_archiving_never_send_for_an_archived_subscription(db: PgPool) {
    let u = user(&db, "u1", &["hp-1"]).await;
    seed(&db, u, 60, 2, "Sub ").await;
    let (fake, client) = fcm(15).await;

    // Separuh langganan diarsipkan lewat jalur API (hapus pengingat yang menunggu) selagi worker jalan.
    let archive = {
        let db = db.clone();
        tokio::spawn(async move {
            let mut tx = db.begin().await.unwrap();
            let ids: Vec<Uuid> =
                sqlx::query_scalar("SELECT id FROM subscriptions WHERE name ~ '[02468]$'")
                    .fetch_all(&mut *tx)
                    .await
                    .unwrap();
            sqlx::query("UPDATE subscriptions SET archived_at = now() WHERE id = ANY($1)")
                .bind(&ids)
                .execute(&mut *tx)
                .await
                .unwrap();
            sqlx::query("DELETE FROM reminders WHERE ref_id = ANY($1) AND sent_at IS NULL")
                .bind(&ids)
                .execute(&mut *tx)
                .await
                .unwrap();
            tx.commit().await.unwrap();
        })
    };
    workers(&db, &client, 3).await;
    archive.await.unwrap();
    workers(&db, &client, 2).await;

    let counts = per_title(&fake.calls(), "hp-1");
    assert!(counts.values().all(|c| *c == 1), "{counts:?}");
    assert!(
        counts.len() >= 30,
        "yang tidak diarsipkan semuanya terkirim"
    );
    assert_eq!(pending(&db).await, 0);
}

#[sqlx::test]
async fn sub_022_notify_workers_and_rollover_running_together_do_not_double_send_or_deadlock(
    db: PgPool,
) {
    let u = user(&db, "u1", &["hp-1"]).await;
    seed(&db, u, 40, 2, "Ok ").await; // normal: harus terkirim tepat sekali
    seed(&db, u, 40, -2, "Lewat ").await; // sudah lewat tagih: tidak boleh ada push "akan terpotong"
    let (fake, client) = fcm(10).await;

    let roll = {
        let db = db.clone();
        tokio::spawn(async move { rollover::run_once(&db).await.unwrap() })
    };
    workers(&db, &client, 3).await;
    let rolled = roll.await.unwrap();
    workers(&db, &client, 2).await;

    assert_eq!(
        rolled.renewed, 40,
        "semua langganan yang lewat diperpanjang"
    );
    let counts = per_title(&fake.calls(), "hp-1");
    assert!(
        counts.keys().all(|t| t.contains("Ok ")),
        "tidak ada push untuk yang sudah lewat: {counts:?}"
    );
    assert_eq!(
        (counts.len(), counts.values().max().copied()),
        (40, Some(1))
    );
    // pengingat langganan yang diperpanjang dijadwalkan untuk bulan depan, bukan terkirim sekarang
    let waiting: i64 = sqlx::query_scalar(
        "SELECT count(*) FROM reminders r JOIN subscriptions s ON s.id = r.ref_id
         WHERE s.name LIKE 'Lewat %' AND r.sent_at IS NULL AND r.due_at > now()",
    )
    .fetch_one(&db)
    .await
    .unwrap();
    assert_eq!(waiting, 40);
}
