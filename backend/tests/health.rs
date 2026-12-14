//! AUTH-030, AUTH-032: health check & bentuk error.

mod common;

use common::{get, no_db, state};
use sqlx::PgPool;
use stashly_api::{app, openapi::ApiDoc};
use utoipa::OpenApi;

#[sqlx::test]
async fn auth_032_healthz_ok_when_database_reachable(db: PgPool) {
    let (status, body) = get(app(state(db)), "/v1/healthz", None).await;
    assert_eq!(status, 200);
    assert_eq!(body["status"], "ok");
}

#[tokio::test]
async fn auth_032_auth_030_healthz_503_with_error_shape_when_database_down() {
    let (status, body) = get(app(state(no_db())), "/v1/healthz", None).await;
    assert_eq!(status, 503);
    assert_eq!(body["code"], "UNAVAILABLE");
    assert!(body["message"].as_str().is_some_and(|m| !m.is_empty()));
}

#[tokio::test]
async fn auth_030_unknown_route_returns_json_not_found() {
    for uri in ["/v1/tidak-ada", "/tidak-ada"] {
        let (status, body) = get(app(state(no_db())), uri, None).await;
        assert_eq!(status, 404, "{uri}");
        assert_eq!(body["code"], "NOT_FOUND", "{uri}");
    }
}

#[test]
fn openapi_export_lists_healthz() {
    let yaml = ApiDoc::openapi().to_yaml().unwrap();
    assert!(yaml.contains("/healthz"), "{yaml}");
}
