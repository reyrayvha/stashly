//! AUTH-030, AUTH-032: health check & bentuk error.

use std::time::Duration;

use axum::{body::Body, http::Request};
use http_body_util::BodyExt;
use serde_json::Value;
use sqlx::{PgPool, postgres::PgPoolOptions};
use stashly_api::{AppState, app, openapi::ApiDoc};
use tower::ServiceExt;
use utoipa::OpenApi;

async fn get(state: AppState, uri: &str) -> (u16, Value) {
    let res = app(state)
        .oneshot(Request::get(uri).body(Body::empty()).unwrap())
        .await
        .unwrap();
    let status = res.status().as_u16();
    let bytes = res.into_body().collect().await.unwrap().to_bytes();
    (
        status,
        serde_json::from_slice(&bytes).unwrap_or(Value::Null),
    )
}

#[sqlx::test]
async fn auth_032_healthz_ok_when_database_reachable(db: PgPool) {
    let (status, body) = get(AppState { db }, "/v1/healthz").await;
    assert_eq!(status, 200);
    assert_eq!(body["status"], "ok");
}

#[tokio::test]
async fn auth_032_auth_030_healthz_503_with_error_shape_when_database_down() {
    // Port 1 tidak pernah dipakai Postgres → koneksi pasti gagal, tanpa butuh DB sungguhan.
    let db = PgPoolOptions::new()
        .acquire_timeout(Duration::from_millis(500))
        .connect_lazy("postgres://nobody:nobody@127.0.0.1:1/none")
        .unwrap();
    let (status, body) = get(AppState { db }, "/v1/healthz").await;
    assert_eq!(status, 503);
    assert_eq!(body["code"], "UNAVAILABLE");
    assert!(body["message"].as_str().is_some_and(|m| !m.is_empty()));
}

#[tokio::test]
async fn auth_030_unknown_route_returns_json_not_found() {
    let db = PgPoolOptions::new()
        .connect_lazy("postgres://nobody:nobody@127.0.0.1:1/none")
        .unwrap();
    for uri in ["/v1/tidak-ada", "/tidak-ada"] {
        let (status, body) = get(AppState { db: db.clone() }, uri).await;
        assert_eq!(status, 404, "{uri}");
        assert_eq!(body["code"], "NOT_FOUND", "{uri}");
    }
}

#[test]
fn openapi_export_lists_healthz() {
    let yaml = ApiDoc::openapi().to_yaml().unwrap();
    assert!(yaml.contains("/healthz"), "{yaml}");
}
