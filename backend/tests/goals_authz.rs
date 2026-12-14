//! AUTH-031 untuk SEMUA endpoint `/goals`: milik pengguna lain → 404, data tidak berubah, dan respons
//! sama persis dengan id yang tidak ada (tidak membocorkan keberadaan).
//!
//! Daftar endpoint diambil dari OpenAPI yang dihasilkan kode, jadi endpoint goals baru yang belum
//! punya body uji di sini membuat test ini gagal, bukan lolos diam-diam.

mod common;

use axum::{
    body::Body,
    http::{Method, Request, header},
};
use chrono::{Duration, Utc};
use common::*;
use http_body_util::BodyExt;
use serde_json::{Value, json};
use sqlx::PgPool;
use stashly_api::{app, openapi::ApiDoc, time::today_in};
use tower::ServiceExt;
use utoipa::OpenApi;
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

fn date_in(days: i64) -> String {
    let today = today_in(stashly_api::time::DEFAULT_TZ, Utc::now());
    (today + Duration::days(days)).to_string()
}

/// Body valid (lolos validasi) untuk operasi bertubuh, supaya yang menolak benar-benar otorisasi.
fn body_for(method: &str, path: &str) -> Option<Value> {
    match (method, path) {
        ("get", _) => None,
        ("post", "/goals") => Some(json!({
            "name": "X", "target_amount": 1_000_000, "target_date": date_in(30),
            "accent": "blue", "shape": "square",
        })),
        ("patch", "/goals/{goal_id}") => Some(json!({ "name": "Dibajak" })),
        ("post", "/goals/{goal_id}/archive") => None,
        ("post", "/goals/{goal_id}/entries") => Some(json!({ "kind": "deposit", "amount": 1_000 })),
        ("post", "/goals/{goal_id}/entries/{entry_id}/reverse") => None,
        _ => panic!(
            "endpoint baru {method} {path}: tambahkan body uji dan kasus otorisasinya di sini"
        ),
    }
}

/// Endpoint yang tidak menyebut id target di path tidak bisa menyentuh milik orang lain
/// (daftar dan buat selalu terikat ke pemanggil); kasusnya diuji terpisah di bawah.
fn targets_a_goal(path: &str) -> bool {
    path.contains("{goal_id}")
}

#[sqlx::test]
async fn auth_031_every_goal_endpoint_hides_other_users_goal(db: PgPool) {
    let (st, goal) = send(
        &db,
        Method::POST,
        "/v1/goals",
        Some("owner"),
        Some(body_for("post", "/goals").unwrap()),
    )
    .await;
    assert_eq!(st, 201);
    let goal_id = goal["id"].as_str().unwrap().to_string();
    let (st, _) = send(
        &db,
        Method::POST,
        &format!("/v1/goals/{goal_id}/entries"),
        Some("owner"),
        Some(json!({ "kind": "deposit", "amount": 50_000 })),
    )
    .await;
    assert_eq!(st, 201);
    let entry_id: Uuid = sqlx::query_scalar("SELECT id FROM goal_deposits LIMIT 1")
        .fetch_one(&db)
        .await
        .unwrap();
    let (_, before) = send(
        &db,
        Method::GET,
        &format!("/v1/goals/{goal_id}"),
        Some("owner"),
        None,
    )
    .await;
    send(&db, Method::GET, "/v1/goals", Some("intruder"), None).await; // pengguna kedua ada

    let doc = ApiDoc::openapi();
    let mut checked = 0;
    for (path, item) in doc
        .paths
        .paths
        .iter()
        .filter(|(p, _)| p.starts_with("/goals"))
    {
        if !targets_a_goal(path) {
            continue;
        }
        let ops = serde_json::to_value(item).unwrap();
        for method in ["get", "post", "patch", "put", "delete"] {
            if ops.get(method).is_none() {
                continue;
            }
            let body = body_for(method, path);
            let real = path
                .replace("{goal_id}", &goal_id)
                .replace("{entry_id}", &entry_id.to_string());
            let ghost = path
                .replace("{goal_id}", &Uuid::now_v7().to_string())
                .replace("{entry_id}", &Uuid::now_v7().to_string());
            let m = Method::from_bytes(method.to_uppercase().as_bytes()).unwrap();

            let (s1, foreign) = send(
                &db,
                m.clone(),
                &format!("/v1{real}"),
                Some("intruder"),
                body.clone(),
            )
            .await;
            let (s2, missing) = send(
                &db,
                m.clone(),
                &format!("/v1{ghost}"),
                Some("intruder"),
                body,
            )
            .await;
            assert_eq!((s1, s2), (404, 404), "{method} {path}");
            assert_eq!(foreign["code"], "NOT_FOUND", "{method} {path}");
            assert_eq!(
                foreign, missing,
                "{method} {path}: id milik orang lain harus identik dengan id yang tidak ada"
            );
            checked += 1;
        }
    }
    assert!(
        checked >= 6,
        "hanya {checked} operasi diperiksa; apakah daftar endpoint terbaca?"
    );

    // Tidak ada efek samping: target, ledger, dan status arsip utuh.
    let (_, after) = send(
        &db,
        Method::GET,
        &format!("/v1/goals/{goal_id}"),
        Some("owner"),
        None,
    )
    .await;
    assert_eq!(after, before);
    let rows: i64 = sqlx::query_scalar("SELECT count(*) FROM goal_deposits")
        .fetch_one(&db)
        .await
        .unwrap();
    assert_eq!(rows, 1);
    let archived: bool = sqlx::query_scalar("SELECT archived_at IS NOT NULL FROM goals")
        .fetch_one(&db)
        .await
        .unwrap();
    assert!(!archived);
}

#[sqlx::test]
async fn auth_031_entry_of_own_other_goal_does_not_leak_across_owners(db: PgPool) {
    // Entri milik owner tidak bisa dibatalkan intruder lewat target milik intruder sendiri.
    let mk = |name: &str| json!({ "name": name, "target_amount": 1_000_000, "target_date": date_in(30), "accent": "blue", "shape": "square" });
    let (_, mine) = send(&db, Method::POST, "/v1/goals", Some("owner"), Some(mk("A"))).await;
    let (_, theirs) = send(
        &db,
        Method::POST,
        "/v1/goals",
        Some("intruder"),
        Some(mk("B")),
    )
    .await;
    let (a, b) = (mine["id"].as_str().unwrap(), theirs["id"].as_str().unwrap());
    send(
        &db,
        Method::POST,
        &format!("/v1/goals/{a}/entries"),
        Some("owner"),
        Some(json!({ "kind": "deposit", "amount": 5_000 })),
    )
    .await;
    let entry: Uuid = sqlx::query_scalar("SELECT id FROM goal_deposits")
        .fetch_one(&db)
        .await
        .unwrap();
    let (status, err) = send(
        &db,
        Method::POST,
        &format!("/v1/goals/{b}/entries/{entry}/reverse"),
        Some("intruder"),
        None,
    )
    .await;
    assert_eq!((status, err["code"].as_str()), (404, Some("NOT_FOUND")));
    let rows: i64 = sqlx::query_scalar("SELECT count(*) FROM goal_deposits")
        .fetch_one(&db)
        .await
        .unwrap();
    assert_eq!(rows, 1);
}

#[sqlx::test]
async fn auth_031_list_and_create_only_ever_touch_the_callers_own_goals(db: PgPool) {
    let body = body_for("post", "/goals").unwrap();
    send(
        &db,
        Method::POST,
        "/v1/goals",
        Some("owner"),
        Some(body.clone()),
    )
    .await;
    send(&db, Method::POST, "/v1/goals", Some("intruder"), Some(body)).await;
    for uid in ["owner", "intruder"] {
        let (_, list) = send(&db, Method::GET, "/v1/goals", Some(uid), None).await;
        assert_eq!(list.as_array().unwrap().len(), 1, "{uid}");
    }
    let owners: Vec<(Uuid, i64)> =
        sqlx::query_as("SELECT user_id, count(*) FROM goals GROUP BY user_id")
            .fetch_all(&db)
            .await
            .unwrap();
    assert_eq!(owners.len(), 2);
}
