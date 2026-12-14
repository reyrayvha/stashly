//! Server FCM palsu lokal untuk test (dipakai `notify` dan `subscription_push`).
//! Perilaku ditentukan awalan token perangkat:
//! `dead-` → 404 UNREGISTERED, `flaky-` → 503, `bad-` → 400 INVALID_ARGUMENT, lainnya → 200.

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
use stashly_api::notify::FcmClient;

pub const PROJECT: &str = "stashly-test";
pub const OAUTH: &str = "oauth-token-palsu";

#[derive(Clone, Default)]
pub struct Fake {
    pub calls: Arc<Mutex<Vec<Value>>>,
    pub delay: Duration,
}

impl Fake {
    pub fn calls(&self) -> Vec<Value> {
        self.calls.lock().unwrap().clone()
    }
    pub fn tokens(&self) -> Vec<String> {
        let mut t: Vec<String> = self
            .calls()
            .iter()
            .map(|c| c["message"]["token"].as_str().unwrap().to_string())
            .collect();
        t.sort();
        t
    }
}

async fn fake_send(
    State(fake): State<Fake>,
    headers: HeaderMap,
    Json(body): Json<Value>,
) -> (StatusCode, Json<Value>) {
    assert_eq!(
        headers["authorization"].to_str().unwrap(),
        format!("Bearer {OAUTH}")
    );
    tokio::time::sleep(fake.delay).await;
    let token = body["message"]["token"]
        .as_str()
        .unwrap_or_default()
        .to_string();
    fake.calls.lock().unwrap().push(body);
    let err = |status: StatusCode, code: &str| {
        let s = if code == "UNREGISTERED" {
            "NOT_FOUND"
        } else {
            code
        };
        (
            status,
            Json(json!({ "error": { "code": status.as_u16(), "status": s,
                "details": [{ "@type": "type.googleapis.com/google.firebase.fcm.v1.FcmError", "errorCode": code }] } })),
        )
    };
    if token.starts_with("dead-") {
        err(StatusCode::NOT_FOUND, "UNREGISTERED")
    } else if token.starts_with("flaky-") {
        err(StatusCode::SERVICE_UNAVAILABLE, "UNAVAILABLE")
    } else if token.starts_with("bad-") {
        err(StatusCode::BAD_REQUEST, "INVALID_ARGUMENT")
    } else {
        (
            StatusCode::OK,
            Json(json!({ "name": format!("projects/{PROJECT}/messages/1") })),
        )
    }
}

/// Jalankan server FCM palsu di port acak; kembalikan klien yang mengarah ke sana.
pub async fn fake_fcm(delay: Duration) -> (Fake, FcmClient) {
    let fake = Fake {
        delay,
        ..Default::default()
    };
    let app = Router::new()
        .route(
            &format!("/v1/projects/{PROJECT}/messages:send"),
            post(fake_send),
        )
        .with_state(fake.clone());
    let listener = tokio::net::TcpListener::bind("127.0.0.1:0").await.unwrap();
    let url = format!("http://{}", listener.local_addr().unwrap());
    tokio::spawn(async move { axum::serve(listener, app).await.unwrap() });
    (fake, FcmClient::with_endpoint(&url, PROJECT, OAUTH))
}
