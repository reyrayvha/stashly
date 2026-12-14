//! AUTH-003 (token tidak valid → 401) dan AUTH-004 (user dibuat di request pertama).

mod common;

use axum::{Json, Router, routing};
use common::*;
use jsonwebtoken::{Algorithm, EncodingKey, Header, encode};
use serde_json::{Value, json};
use sqlx::PgPool;
use stashly_api::{AppState, auth::CurrentUser};

/// Router kecil khusus test: satu endpoint yang hanya butuh `CurrentUser`.
fn router(state: AppState) -> Router {
    async fn whoami(user: CurrentUser) -> Json<Value> {
        Json(json!({ "id": user.id, "uid": user.firebase_uid, "tz": user.tz.name() }))
    }
    Router::new()
        .route("/whoami", routing::get(whoami))
        .with_state(state)
}

async fn expect_401(auth: Option<&str>) {
    let (status, body) = get(router(state(no_db())), "/whoami", auth).await;
    assert_eq!(status, 401, "{body}");
    assert_eq!(body["code"], "UNAUTHENTICATED");
}

fn bearer(token: &str) -> String {
    format!("Bearer {token}")
}

#[tokio::test]
async fn auth_003_missing_authorization_header() {
    expect_401(None).await;
}

#[tokio::test]
async fn auth_003_non_bearer_or_empty_header() {
    expect_401(Some("Basic dXNlcjpwYXNz")).await;
    expect_401(Some("Bearer ")).await;
    expect_401(Some("Bearer bukan.jwt")).await;
}

#[tokio::test]
async fn auth_003_signature_from_another_key() {
    expect_401(Some(&bearer(&sign_with_wrong_key(&claims("u1"))))).await;
}

#[tokio::test]
async fn auth_003_unknown_kid() {
    let pem = include_bytes!("fixtures/test_key_a.pem");
    expect_401(Some(&bearer(&sign_with(&claims("u1"), pem, "kid-lain")))).await;
}

#[tokio::test]
async fn auth_003_wrong_audience() {
    let mut c = claims("u1");
    c["aud"] = json!("proyek-lain");
    expect_401(Some(&bearer(&sign(&c)))).await;
}

#[tokio::test]
async fn auth_003_wrong_issuer() {
    let mut c = claims("u1");
    c["iss"] = json!("https://securetoken.google.com/proyek-lain");
    expect_401(Some(&bearer(&sign(&c)))).await;
}

#[tokio::test]
async fn auth_003_expired_token() {
    let mut c = claims("u1");
    c["iat"] = json!(now() - 7200);
    c["exp"] = json!(now() - 3600);
    expect_401(Some(&bearer(&sign(&c)))).await;
}

#[tokio::test]
async fn auth_003_issued_in_the_future() {
    let mut c = claims("u1");
    c["iat"] = json!(now() + 600);
    expect_401(Some(&bearer(&sign(&c)))).await;

    let mut c = claims("u1");
    c["auth_time"] = json!(now() + 600);
    expect_401(Some(&bearer(&sign(&c)))).await;
}

#[tokio::test]
async fn auth_003_empty_or_missing_subject() {
    expect_401(Some(&bearer(&sign(&claims(""))))).await;

    let mut c = claims("u1");
    c.as_object_mut().unwrap().remove("sub");
    expect_401(Some(&bearer(&sign(&c)))).await;
}

#[tokio::test]
async fn auth_003_hs256_token_rejected() {
    // Serangan "alg confusion": token HMAC dengan kid yang dikenal tetap harus ditolak.
    let mut header = Header::new(Algorithm::HS256);
    header.kid = Some(KID_A.into());
    let token = encode(
        &header,
        &claims("u1"),
        &EncodingKey::from_secret(b"rahasia").unwrap(),
    )
    .unwrap();
    expect_401(Some(&bearer(&token))).await;
}

#[sqlx::test]
async fn auth_004_first_request_creates_user_with_token_name(db: PgPool) {
    let (status, body) = get(
        router(state(db.clone())),
        "/whoami",
        Some(&bearer(&sign(&claims("uid-raka")))),
    )
    .await;
    assert_eq!(status, 200, "{body}");
    assert_eq!(body["uid"], "uid-raka");
    assert_eq!(body["tz"], "Asia/Jakarta");

    let (name, email, tz): (String, Option<String>, String) =
        sqlx::query_as("SELECT display_name, email, tz FROM users WHERE firebase_uid = 'uid-raka'")
            .fetch_one(&db)
            .await
            .unwrap();
    assert_eq!(name, "Raka Pratama");
    assert_eq!(email.as_deref(), Some("raka@contoh.id"));
    assert_eq!(tz, "Asia/Jakarta");
}

#[sqlx::test]
async fn auth_004_name_falls_back_to_email_prefix(db: PgPool) {
    let mut c = claims("uid-nadia");
    c.as_object_mut().unwrap().remove("name");
    c["email"] = json!("nadia.putri@contoh.id");
    let (status, _) = get(
        router(state(db.clone())),
        "/whoami",
        Some(&bearer(&sign(&c))),
    )
    .await;
    assert_eq!(status, 200);

    let name: String =
        sqlx::query_scalar("SELECT display_name FROM users WHERE firebase_uid = 'uid-nadia'")
            .fetch_one(&db)
            .await
            .unwrap();
    assert_eq!(name, "nadia.putri");
}

#[sqlx::test]
async fn auth_004_next_requests_reuse_same_user_and_keep_name(db: PgPool) {
    let token = bearer(&sign(&claims("uid-bima")));
    let (_, first) = get(router(state(db.clone())), "/whoami", Some(&token)).await;

    // Pengguna mengganti nama sendiri; login berikutnya tidak boleh menimpanya.
    sqlx::query("UPDATE users SET display_name = 'Bima' WHERE firebase_uid = 'uid-bima'")
        .execute(&db)
        .await
        .unwrap();
    let (_, second) = get(router(state(db.clone())), "/whoami", Some(&token)).await;

    assert_eq!(first["id"], second["id"]);
    let (count, name): (i64, String) = sqlx::query_as(
        "SELECT count(*), max(display_name) FROM users WHERE firebase_uid = 'uid-bima'",
    )
    .fetch_one(&db)
    .await
    .unwrap();
    assert_eq!(count, 1);
    assert_eq!(name, "Bima");
}
