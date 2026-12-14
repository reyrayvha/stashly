//! AUTH-010 (daftarkan token FCM, unik, pindah ke user yang login) dan AUTH-011 (hapus saat sign out).

mod common;

use axum::{
    body::Body,
    http::{Method, Request, header},
};
use common::*;
use http_body_util::BodyExt;
use serde_json::{Value, json};
use sqlx::PgPool;
use stashly_api::app;
use tower::ServiceExt;

const TOKEN: &str = "fcm-token:APA91bH-x_Yz0123456789";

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

async fn register(db: &PgPool, uid: &str, token: &str, platform: &str) -> (u16, Value) {
    let body = json!({ "fcm_token": token, "platform": platform });
    send(db, Method::POST, "/v1/me/devices", Some(uid), Some(body)).await
}

async fn unregister(db: &PgPool, uid: &str, token: &str) -> u16 {
    send(
        db,
        Method::DELETE,
        &format!("/v1/me/devices/{token}"),
        Some(uid),
        None,
    )
    .await
    .0
}

/// (firebase_uid pemilik, platform) dari setiap baris dengan token ini.
async fn owners(db: &PgPool, token: &str) -> Vec<(String, String)> {
    sqlx::query_as(
        "SELECT u.firebase_uid, d.platform FROM devices d JOIN users u ON u.id = d.user_id
         WHERE d.fcm_token = $1",
    )
    .bind(token)
    .fetch_all(db)
    .await
    .unwrap()
}

fn row(uid: &str, platform: &str) -> (String, String) {
    (uid.to_string(), platform.to_string())
}

#[sqlx::test]
async fn auth_010_register_stores_token(db: PgPool) {
    let (status, body) = register(&db, "uid-raka", TOKEN, "android").await;
    assert_eq!(status, 204, "{body}");
    assert_eq!(owners(&db, TOKEN).await, [row("uid-raka", "android")]);
}

#[sqlx::test]
async fn auth_010_register_again_is_idempotent_and_refreshes_last_seen(db: PgPool) {
    register(&db, "uid-raka", TOKEN, "android").await;
    sqlx::query("UPDATE devices SET last_seen_at = now() - interval '30 days'")
        .execute(&db)
        .await
        .unwrap();
    let (status, _) = register(&db, "uid-raka", TOKEN, "android").await;
    assert_eq!(status, 204);

    assert_eq!(owners(&db, TOKEN).await.len(), 1);
    let fresh: bool = sqlx::query_scalar(
        "SELECT last_seen_at > now() - interval '1 minute' FROM devices WHERE fcm_token = $1",
    )
    .bind(TOKEN)
    .fetch_one(&db)
    .await
    .unwrap();
    assert!(fresh);
}

#[sqlx::test]
async fn auth_010_same_token_moves_to_newly_logged_in_user(db: PgPool) {
    register(&db, "uid-raka", TOKEN, "android").await;
    let (status, _) = register(&db, "uid-siti", TOKEN, "android").await;
    assert_eq!(status, 204);
    assert_eq!(owners(&db, TOKEN).await, [row("uid-siti", "android")]);
}

#[sqlx::test]
async fn auth_010_two_phones_same_account_both_kept(db: PgPool) {
    register(&db, "uid-raka", "token-hp-satu-123", "android").await;
    register(&db, "uid-raka", "token-hp-dua-4567", "ios").await;
    let count: i64 = sqlx::query_scalar(
        "SELECT count(*) FROM devices d JOIN users u ON u.id = d.user_id WHERE u.firebase_uid = 'uid-raka'",
    )
    .fetch_one(&db)
    .await
    .unwrap();
    assert_eq!(count, 2);
}

#[sqlx::test]
async fn auth_010_invalid_input_is_422_and_stores_nothing(db: PgPool) {
    let (status, body) = register(&db, "uid-raka", "pendek", "web").await;
    assert_eq!(status, 422, "{body}");
    assert_eq!(body["code"], "VALIDATION_FAILED");
    assert!(body["fields"]["fcm_token"].is_string());
    assert!(body["fields"]["platform"].is_string());

    let (status, body) = send(
        &db,
        Method::POST,
        "/v1/me/devices",
        Some("uid-raka"),
        Some(json!({ "platform": "android" })),
    )
    .await;
    assert_eq!(status, 422, "field wajib hilang: {body}");

    let count: i64 = sqlx::query_scalar("SELECT count(*) FROM devices")
        .fetch_one(&db)
        .await
        .unwrap();
    assert_eq!(count, 0);
}

#[sqlx::test]
async fn auth_011_unregister_removes_own_token_and_is_idempotent(db: PgPool) {
    register(&db, "uid-raka", TOKEN, "android").await;
    assert_eq!(unregister(&db, "uid-raka", TOKEN).await, 204);
    assert!(owners(&db, TOKEN).await.is_empty());
    assert_eq!(
        unregister(&db, "uid-raka", TOKEN).await,
        204,
        "hapus kedua tetap 204"
    );
}

#[sqlx::test]
async fn auth_031_cannot_unregister_another_users_token(db: PgPool) {
    register(&db, "uid-raka", TOKEN, "android").await;
    assert_eq!(
        unregister(&db, "uid-siti", TOKEN).await,
        204,
        "tidak membocorkan keberadaan"
    );
    assert_eq!(owners(&db, TOKEN).await, [row("uid-raka", "android")]);
}

#[tokio::test]
async fn auth_003_devices_require_login() {
    let db = no_db();
    let body = json!({ "fcm_token": TOKEN, "platform": "android" });
    let (status, _) = send(&db, Method::POST, "/v1/me/devices", None, Some(body)).await;
    assert_eq!(status, 401);
    let (status, _) = send(
        &db,
        Method::DELETE,
        &format!("/v1/me/devices/{TOKEN}"),
        None,
        None,
    )
    .await;
    assert_eq!(status, 401);
}
