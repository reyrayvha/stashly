//! AUTH-006 (baca/ubah profil), AUTH-007 (tz diperbarui app), AUTH-030 (bentuk error).

mod common;

use axum::{
    Router,
    body::Body,
    http::{Request, header},
};
use common::*;
use http_body_util::BodyExt;
use serde_json::{Value, json};
use sqlx::PgPool;
use stashly_api::app;
use tower::ServiceExt;

fn bearer(uid: &str) -> String {
    format!("Bearer {}", sign(&claims(uid)))
}

async fn patch(router: Router, auth: &str, body: &str, json_ct: bool) -> (u16, Value) {
    let mut req = Request::patch("/v1/me").header(header::AUTHORIZATION, auth);
    if json_ct {
        req = req.header(header::CONTENT_TYPE, "application/json");
    }
    let res = router
        .oneshot(req.body(Body::from(body.to_string())).unwrap())
        .await
        .unwrap();
    let status = res.status().as_u16();
    let bytes = res.into_body().collect().await.unwrap().to_bytes();
    (
        status,
        serde_json::from_slice(&bytes).unwrap_or(Value::Null),
    )
}

async fn patch_json(db: &PgPool, uid: &str, body: Value) -> (u16, Value) {
    patch(
        app(state(db.clone())),
        &bearer(uid),
        &body.to_string(),
        true,
    )
    .await
}

#[sqlx::test]
async fn auth_006_get_me_returns_profile_with_defaults(db: PgPool) {
    let (status, body) = get(app(state(db)), "/v1/me", Some(&bearer("uid-raka"))).await;
    assert_eq!(status, 200, "{body}");
    assert_eq!(body["display_name"], "Raka Pratama");
    assert_eq!(body["email"], "raka@contoh.id");
    assert_eq!(body["tz"], "Asia/Jakarta");
    assert_eq!(body["notify_enabled"], true);
    assert!(body["id"].as_str().is_some_and(|s| s.len() == 36));
    assert!(
        body.get("firebase_uid").is_none(),
        "uid internal tidak dibocorkan"
    );
}

#[tokio::test]
async fn auth_003_me_requires_token() {
    let (status, body) = get(app(state(no_db())), "/v1/me", None).await;
    assert_eq!(status, 401);
    assert_eq!(body["code"], "UNAUTHENTICATED");
}

#[sqlx::test]
async fn auth_006_patch_updates_all_fields(db: PgPool) {
    let (status, body) = patch_json(
        &db,
        "uid-nadia",
        json!({ "display_name": "  Nadia  ", "tz": "Asia/Makassar", "notify_enabled": false }),
    )
    .await;
    assert_eq!(status, 200, "{body}");
    assert_eq!(body["display_name"], "Nadia");
    assert_eq!(body["tz"], "Asia/Makassar");
    assert_eq!(body["notify_enabled"], false);

    // Tersimpan: GET berikutnya melihat nilai yang sama.
    let (_, again) = get(app(state(db)), "/v1/me", Some(&bearer("uid-nadia"))).await;
    assert_eq!(again, body);
}

#[sqlx::test]
async fn auth_007_patch_only_tz_keeps_other_fields(db: PgPool) {
    patch_json(&db, "uid-bima", json!({ "display_name": "Bima" })).await;
    let (status, body) = patch_json(&db, "uid-bima", json!({ "tz": "Asia/Jayapura" })).await;
    assert_eq!(status, 200, "{body}");
    assert_eq!(body["tz"], "Asia/Jayapura");
    assert_eq!(body["display_name"], "Bima");
    assert_eq!(body["notify_enabled"], true);

    // Body kosong dan `null` sama-sama berarti "tidak diubah".
    let (status, same) = patch_json(&db, "uid-bima", json!({ "display_name": null })).await;
    assert_eq!(status, 200);
    assert_eq!(same, body);
    let (status, same) = patch_json(&db, "uid-bima", json!({})).await;
    assert_eq!(status, 200);
    assert_eq!(same, body);
}

#[sqlx::test]
async fn auth_006_invalid_fields_return_422_and_change_nothing(db: PgPool) {
    let (status, body) = patch_json(
        &db,
        "uid-sari",
        json!({ "display_name": "a".repeat(25), "tz": "WIB", "notify_enabled": false }),
    )
    .await;
    assert_eq!(status, 422, "{body}");
    assert_eq!(body["code"], "VALIDATION_FAILED");
    assert!(body["fields"]["display_name"].is_string());
    assert!(body["fields"]["tz"].is_string());

    let (_, me) = get(app(state(db)), "/v1/me", Some(&bearer("uid-sari"))).await;
    assert_eq!(
        me["notify_enabled"], true,
        "update sebagian tidak boleh terjadi"
    );
    assert_eq!(me["tz"], "Asia/Jakarta");
}

#[sqlx::test]
async fn auth_030_bad_json_body_uses_error_shape(db: PgPool) {
    let auth = bearer("uid-dewi");
    for (body, json_ct) in [
        ("{bukan json", true),
        (r#"{"notify_enabled": "ya"}"#, true),
        (r#"{"tz": "Asia/Jakarta"}"#, false),
    ] {
        let (status, res) = patch(app(state(db.clone())), &auth, body, json_ct).await;
        assert_eq!(status, 422, "{body}: {res}");
        assert_eq!(res["code"], "VALIDATION_FAILED", "{body}");
        assert!(res["fields"]["body"].is_string(), "{body}");
    }
}

#[sqlx::test]
async fn auth_031_each_user_only_sees_and_edits_own_profile(db: PgPool) {
    patch_json(&db, "uid-a", json!({ "display_name": "Andi" })).await;
    patch_json(&db, "uid-b", json!({ "display_name": "Budi" })).await;

    let (_, a) = get(app(state(db.clone())), "/v1/me", Some(&bearer("uid-a"))).await;
    let (_, b) = get(app(state(db)), "/v1/me", Some(&bearer("uid-b"))).await;
    assert_eq!(a["display_name"], "Andi");
    assert_eq!(b["display_name"], "Budi");
    assert_ne!(a["id"], b["id"]);
}
