//! AUTH-022: hapus user Firebase setelah data Postgres terhapus, dengan retry.
//! Server palsu: uid berawalan `gone-` → 400 USER_NOT_FOUND, `flaky-` → 503,
//! `denied-` → 403 PERMISSION_DENIED, lainnya → 200.

use std::{
    sync::{Arc, Mutex},
    time::Duration,
};

use axum::{
    Json, Router,
    extract::State,
    http::{HeaderMap, StatusCode},
    routing::post,
};
use serde_json::{Value, json};
use sqlx::PgPool;
use stashly_api::firebase_admin::{FirebaseAdmin, MAX_ATTEMPTS, Stats, run_once};

const PROJECT: &str = "stashly-test";
const OAUTH: &str = "oauth-token-palsu";

#[derive(Clone, Default)]
struct Fake {
    calls: Arc<Mutex<Vec<String>>>,
    delay: Duration,
}

impl Fake {
    fn uids(&self) -> Vec<String> {
        let mut u = self.calls.lock().unwrap().clone();
        u.sort();
        u
    }
}

async fn fake_delete(
    State(fake): State<Fake>,
    headers: HeaderMap,
    Json(body): Json<Value>,
) -> (StatusCode, Json<Value>) {
    assert_eq!(
        headers["authorization"].to_str().unwrap(),
        format!("Bearer {OAUTH}")
    );
    tokio::time::sleep(fake.delay).await;
    let uid = body["localId"].as_str().unwrap().to_string();
    fake.calls.lock().unwrap().push(uid.clone());
    let err = |status: StatusCode, message: &str| {
        (
            status,
            Json(json!({ "error": { "code": status.as_u16(), "message": message } })),
        )
    };
    if uid.starts_with("gone-") {
        err(StatusCode::BAD_REQUEST, "USER_NOT_FOUND")
    } else if uid.starts_with("flaky-") {
        err(StatusCode::SERVICE_UNAVAILABLE, "UNAVAILABLE")
    } else if uid.starts_with("denied-") {
        err(StatusCode::FORBIDDEN, "PERMISSION_DENIED")
    } else {
        (
            StatusCode::OK,
            Json(json!({ "kind": "identitytoolkit#DeleteAccountResponse" })),
        )
    }
}

async fn fake_firebase(delay: Duration) -> (Fake, FirebaseAdmin) {
    let fake = Fake {
        delay,
        ..Default::default()
    };
    let app = Router::new()
        .route(
            &format!("/v1/projects/{PROJECT}/accounts:delete"),
            post(fake_delete),
        )
        .with_state(fake.clone());
    let listener = tokio::net::TcpListener::bind("127.0.0.1:0").await.unwrap();
    let url = format!("http://{}", listener.local_addr().unwrap());
    tokio::spawn(async move { axum::serve(listener, app).await.unwrap() });
    (fake, FirebaseAdmin::with_endpoint(&url, PROJECT, OAUTH))
}

async fn pending(db: &PgPool, uid: &str) {
    sqlx::query("INSERT INTO pending_firebase_deletions (firebase_uid) VALUES ($1)")
        .bind(uid)
        .execute(db)
        .await
        .unwrap();
}

/// Anggap baris dibuat `minutes` menit lalu (melewati jeda retry tanpa menunggu).
async fn age(db: &PgPool, uid: &str, minutes: i32) {
    sqlx::query(
        "UPDATE pending_firebase_deletions SET created_at = now() - make_interval(mins => $2)
         WHERE firebase_uid = $1",
    )
    .bind(uid)
    .bind(minutes)
    .execute(db)
    .await
    .unwrap();
}

async fn row(db: &PgPool, uid: &str) -> Option<i16> {
    sqlx::query_scalar("SELECT attempts FROM pending_firebase_deletions WHERE firebase_uid = $1")
        .bind(uid)
        .fetch_optional(db)
        .await
        .unwrap()
}

#[sqlx::test]
async fn auth_022_deleted_user_row_is_removed(db: PgPool) {
    let (fake, admin) = fake_firebase(Duration::ZERO).await;
    pending(&db, "uid-raka").await;

    let stats = run_once(&db, &admin).await.unwrap();
    assert_eq!(
        stats,
        Stats {
            deleted: 1,
            ..Default::default()
        }
    );
    assert_eq!(fake.uids(), ["uid-raka"]);
    assert_eq!(row(&db, "uid-raka").await, None);

    assert_eq!(run_once(&db, &admin).await.unwrap(), Stats::default());
    assert_eq!(fake.uids().len(), 1, "tidak dipanggil ulang");
}

#[sqlx::test]
async fn auth_022_user_not_found_at_firebase_counts_as_done(db: PgPool) {
    let (_, admin) = fake_firebase(Duration::ZERO).await;
    pending(&db, "gone-uid").await;
    let stats = run_once(&db, &admin).await.unwrap();
    assert_eq!(stats.deleted, 1);
    assert_eq!(row(&db, "gone-uid").await, None);
}

#[sqlx::test]
async fn auth_022_failure_keeps_row_and_backs_off(db: PgPool) {
    let (fake, admin) = fake_firebase(Duration::ZERO).await;
    pending(&db, "flaky-uid").await;

    let stats = run_once(&db, &admin).await.unwrap();
    assert_eq!(
        stats,
        Stats {
            retried: 1,
            ..Default::default()
        }
    );
    assert_eq!(row(&db, "flaky-uid").await, Some(1));

    // Langsung ulang: belum waktunya (jeda 1 menit setelah percobaan pertama).
    assert_eq!(run_once(&db, &admin).await.unwrap(), Stats::default());
    assert_eq!(fake.uids().len(), 1);

    // Setelah jeda lewat, dicoba lagi.
    age(&db, "flaky-uid", 2).await;
    let stats = run_once(&db, &admin).await.unwrap();
    assert_eq!(stats.retried, 1);
    assert_eq!(row(&db, "flaky-uid").await, Some(2));
}

#[sqlx::test]
async fn auth_022_gives_up_after_max_attempts_but_keeps_row(db: PgPool) {
    let (fake, admin) = fake_firebase(Duration::ZERO).await;
    pending(&db, "denied-uid").await;

    for attempt in 1..MAX_ATTEMPTS {
        age(&db, "denied-uid", 60).await;
        let stats = run_once(&db, &admin).await.unwrap();
        assert_eq!(stats.retried, 1, "percobaan {attempt}");
    }
    age(&db, "denied-uid", 60).await;
    let stats = run_once(&db, &admin).await.unwrap();
    assert_eq!(
        stats,
        Stats {
            gave_up: 1,
            ..Default::default()
        }
    );
    assert_eq!(row(&db, "denied-uid").await, Some(MAX_ATTEMPTS));

    // Tidak dicoba lagi, tetapi barisnya tetap ada untuk ditangani manual.
    age(&db, "denied-uid", 600).await;
    assert_eq!(run_once(&db, &admin).await.unwrap(), Stats::default());
    assert_eq!(fake.uids().len(), MAX_ATTEMPTS as usize);
}

#[sqlx::test]
async fn auth_022_one_failure_does_not_block_others(db: PgPool) {
    let (fake, admin) = fake_firebase(Duration::ZERO).await;
    for uid in ["flaky-a", "uid-b", "gone-c"] {
        pending(&db, uid).await;
    }
    let stats = run_once(&db, &admin).await.unwrap();
    assert_eq!(
        stats,
        Stats {
            deleted: 2,
            retried: 1,
            gave_up: 0
        }
    );
    assert_eq!(fake.uids().len(), 3);
    assert_eq!(row(&db, "flaky-a").await, Some(1));
}

#[sqlx::test]
async fn auth_022_two_parallel_workers_call_firebase_once_per_user(db: PgPool) {
    let (fake, admin) = fake_firebase(Duration::from_millis(20)).await;
    for i in 0..20 {
        pending(&db, &format!("uid-{i:02}")).await;
    }
    let (a, b) = tokio::join!(run_once(&db, &admin), run_once(&db, &admin));
    assert_eq!(a.unwrap().deleted + b.unwrap().deleted, 20);
    assert_eq!(fake.uids().len(), 20, "tidak ada panggilan ganda");
    let left: i64 = sqlx::query_scalar("SELECT count(*) FROM pending_firebase_deletions")
        .fetch_one(&db)
        .await
        .unwrap();
    assert_eq!(left, 0);
}
