//! Helper test bersama. Kunci di `tests/fixtures/` HANYA untuk test (dibuat dengan openssl),
//! bukan kunci Firebase asli.
#![allow(dead_code)]

pub mod fake_fcm;

use std::{
    sync::Arc,
    time::{SystemTime, UNIX_EPOCH},
};

use axum::{Router, body::Body, http::Request};
use http_body_util::BodyExt;
use jsonwebtoken::{Algorithm, DecodingKey, EncodingKey, Header, encode};
use serde_json::{Value, json};
use sqlx::{PgPool, postgres::PgPoolOptions};
use stashly_api::{
    AppState,
    auth::{FirebaseVerifier, KeyStore},
};
use tower::ServiceExt;

pub const PROJECT: &str = "stashly-test";
pub const KID_A: &str = "kid-a";

const KEY_A: &[u8] = include_bytes!("../fixtures/test_key_a.pem");
const PUB_A: &[u8] = include_bytes!("../fixtures/test_key_a.pub.pem");
const KEY_B: &[u8] = include_bytes!("../fixtures/test_key_b.pem");

/// State dengan verifier yang hanya mengenal kunci A (`kid-a`).
pub fn state(db: PgPool) -> AppState {
    let keys = KeyStore::fixed([(KID_A.to_string(), DecodingKey::from_rsa_pem(PUB_A).unwrap())]);
    AppState {
        db,
        auth: Arc::new(FirebaseVerifier::new(PROJECT, keys)),
        contact_email: Arc::from("kontak@contoh.id"),
    }
}

/// Pool yang tidak pernah terhubung: untuk test yang gagal sebelum menyentuh DB.
pub fn no_db() -> PgPool {
    PgPoolOptions::new()
        .acquire_timeout(std::time::Duration::from_millis(500))
        .connect_lazy("postgres://nobody:nobody@127.0.0.1:1/none")
        .unwrap()
}

pub fn now() -> i64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .unwrap()
        .as_secs() as i64
}

/// Klaim token Firebase yang valid untuk `uid`. Ubah field-nya untuk membuat token salah.
pub fn claims(uid: &str) -> Value {
    let now = now();
    json!({
        "iss": format!("https://securetoken.google.com/{PROJECT}"),
        "aud": PROJECT,
        "sub": uid,
        "iat": now - 10,
        "auth_time": now - 10,
        "exp": now + 3600,
        "name": "Raka Pratama",
        "email": "raka@contoh.id",
    })
}

/// Tanda tangani dengan kunci A (valid).
pub fn sign(claims: &Value) -> String {
    sign_with(claims, KEY_A, KID_A)
}

/// Tanda tangani dengan kunci B tetapi mengaku `kid-a` (signature tidak cocok).
pub fn sign_with_wrong_key(claims: &Value) -> String {
    sign_with(claims, KEY_B, KID_A)
}

pub fn sign_with(claims: &Value, pem: &[u8], kid: &str) -> String {
    let mut header = Header::new(Algorithm::RS256);
    header.kid = Some(kid.to_string());
    encode(&header, claims, &EncodingKey::from_rsa_pem(pem).unwrap()).unwrap()
}

/// Kirim GET dengan header Authorization opsional; kembalikan (status, body JSON).
pub async fn get(router: Router, uri: &str, auth: Option<&str>) -> (u16, Value) {
    let mut req = Request::get(uri);
    if let Some(a) = auth {
        req = req.header("authorization", a);
    }
    let res = router
        .oneshot(req.body(Body::empty()).unwrap())
        .await
        .unwrap();
    let status = res.status().as_u16();
    let bytes = res.into_body().collect().await.unwrap().to_bytes();
    (
        status,
        serde_json::from_slice(&bytes).unwrap_or(Value::Null),
    )
}
