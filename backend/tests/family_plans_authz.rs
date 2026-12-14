//! AUTH-031 untuk SEMUA endpoint `/family-plans`: plan milik host lain → 404 yang identik dengan id
//! yang tidak ada, anggota milik plan lain tidak terjangkau lewat plan sendiri, tanpa token → 401,
//! dan percobaan yang ditolak tidak mengubah apa pun.
//!
//! Daftar endpoint diambil dari OpenAPI yang dihasilkan kode, jadi endpoint family plan baru yang
//! belum punya body uji di sini membuat test ini gagal, bukan lolos diam-diam.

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
        ("get", _) | ("delete", _) => None,
        ("post", "/family-plans") => {
            Some(json!({ "name": "X", "price": 50_000, "total_slots": 3 }))
        }
        ("patch", "/family-plans/{plan_id}") => Some(json!({ "name": "Diubah", "total_slots": 5 })),
        ("post", "/family-plans/{plan_id}/members") => Some(json!({ "display_name": "Penyusup" })),
        ("patch", "/family-plans/{plan_id}/members/{member_id}") => {
            Some(json!({ "display_name": "Diubah" }))
        }
        ("put", "/family-plans/{plan_id}/members/{member_id}/payments/{period}") => {
            Some(json!({ "status": "paid" }))
        }
        _ => panic!(
            "endpoint baru {method} {path}: tambahkan body uji dan aturan otorisasinya di sini"
        ),
    }
}

struct World {
    plan_id: String,
    /// Anggota non-host milik plan raka.
    member_id: String,
    period: String,
    sub_id: String,
}

/// raka = host (plan tertaut ke langganan, satu anggota), penyusup = pengguna lain yang terdaftar.
async fn world(db: &PgPool) -> World {
    let (st, s) = send(
        db,
        Method::POST,
        "/v1/subscriptions",
        Some("raka"),
        Some(json!({ "name": "Netflix", "amount": 186_000, "cycle": "monthly", "next_due_date": date_in(10), "accent": "red" })),
    )
    .await;
    assert_eq!(st, 201, "{s}");
    let sub_id = s["id"].as_str().unwrap().to_string();
    let (st, p) = send(
        db,
        Method::POST,
        "/v1/family-plans",
        Some("raka"),
        Some(json!({ "name": "Netflix", "total_slots": 4, "subscription_id": sub_id })),
    )
    .await;
    assert_eq!(st, 201, "{p}");
    let plan_id = p["id"].as_str().unwrap().to_string();
    let period = p["period"].as_str().unwrap().to_string();
    let (st, p) = send(
        db,
        Method::POST,
        &format!("/v1/family-plans/{plan_id}/members"),
        Some("raka"),
        Some(json!({ "display_name": "Dewi" })),
    )
    .await;
    assert_eq!(st, 201, "{p}");
    let member_id = p["members"][1]["id"].as_str().unwrap().to_string();
    // penyusup terdaftar (punya baris users) dan punya plan sendiri
    let (st, _) = send(
        db,
        Method::POST,
        "/v1/family-plans",
        Some("penyusup"),
        Some(json!({ "name": "Milik penyusup", "price": 60_000, "total_slots": 2 })),
    )
    .await;
    assert_eq!(st, 201);
    World {
        plan_id,
        member_id,
        period,
        sub_id,
    }
}

/// Foto kondisi milik raka yang tidak boleh berubah oleh percobaan yang ditolak.
async fn snapshot(db: &PgPool) -> Value {
    let (_, plans) = send(db, Method::GET, "/v1/family-plans", Some("raka"), None).await;
    let (_, subs) = send(db, Method::GET, "/v1/subscriptions", Some("raka"), None).await;
    let rows: i64 = sqlx::query_scalar("SELECT count(*) FROM family_plan_payments")
        .fetch_one(db)
        .await
        .unwrap();
    json!({ "plans": plans, "subscriptions": subs, "payment_rows": rows })
}

fn plan_ops() -> Vec<(String, &'static str)> {
    let doc = ApiDoc::openapi();
    let mut out = Vec::new();
    for (path, item) in doc
        .paths
        .paths
        .iter()
        .filter(|(p, _)| p.starts_with("/family-plans"))
    {
        let ops = serde_json::to_value(item).unwrap();
        for method in ["get", "post", "patch", "put", "delete"] {
            if ops.get(method).is_some() {
                out.push((path.clone(), method));
            }
        }
    }
    out
}

fn fill(path: &str, plan: &str, member: &str, period: &str) -> String {
    path.replace("{plan_id}", plan)
        .replace("{member_id}", member)
        .replace("{period}", period)
}

fn verb(method: &str) -> Method {
    Method::from_bytes(method.to_uppercase().as_bytes()).unwrap()
}

#[sqlx::test]
async fn auth_031_other_hosts_get_the_same_404_as_for_a_missing_plan_on_every_endpoint(db: PgPool) {
    let w = world(&db).await;
    let before = snapshot(&db).await;
    let mut checked = 0;
    for (path, method) in plan_ops()
        .into_iter()
        .filter(|(p, _)| p.contains("{plan_id}"))
    {
        let body = body_for(method, &path);
        let real = fill(&path, &w.plan_id, &w.member_id, &w.period);
        let ghost = fill(
            &path,
            &Uuid::now_v7().to_string(),
            &Uuid::now_v7().to_string(),
            &w.period,
        );
        let (s1, foreign) = send(
            &db,
            verb(method),
            &format!("/v1{real}"),
            Some("penyusup"),
            body.clone(),
        )
        .await;
        let (s2, missing) = send(
            &db,
            verb(method),
            &format!("/v1{ghost}"),
            Some("penyusup"),
            body,
        )
        .await;
        assert_eq!((s1, s2), (404, 404), "{method} {path}");
        assert_eq!(foreign["code"], "NOT_FOUND", "{method} {path}");
        assert_eq!(
            foreign, missing,
            "{method} {path}: tidak boleh membocorkan keberadaan plan"
        );
        checked += 1;
    }
    assert!(
        checked >= 7,
        "hanya {checked} operasi diperiksa; apakah daftar endpoint terbaca?"
    );
    assert_eq!(
        snapshot(&db).await,
        before,
        "percobaan penyusup tidak mengubah apa pun"
    );
}

#[sqlx::test]
async fn auth_031_a_foreign_host_cannot_link_or_take_my_subscription(db: PgPool) {
    let w = world(&db).await;
    let before = snapshot(&db).await;
    let (st, e) = send(
        &db,
        Method::POST,
        "/v1/family-plans",
        Some("penyusup"),
        Some(json!({ "name": "Curi", "total_slots": 2, "subscription_id": w.sub_id })),
    )
    .await;
    assert_eq!(
        (st, e["code"].as_str()),
        (404, Some("NOT_FOUND")),
        "langganan orang lain tidak tertaut dan tidak bocor sebagai 409"
    );
    let (_, mine) = send(&db, Method::GET, "/v1/family-plans", Some("penyusup"), None).await;
    let own = mine[0]["id"].as_str().unwrap().to_string();
    let (st, e) = send(
        &db,
        Method::PATCH,
        &format!("/v1/family-plans/{own}"),
        Some("penyusup"),
        Some(json!({ "subscription_id": w.sub_id })),
    )
    .await;
    assert_eq!((st, e["code"].as_str()), (404, Some("NOT_FOUND")));
    assert_eq!(snapshot(&db).await, before);
}

#[sqlx::test]
async fn auth_031_members_of_another_plan_are_unreachable_through_my_own_plan(db: PgPool) {
    let w = world(&db).await;
    let before = snapshot(&db).await;
    let (_, mine) = send(&db, Method::GET, "/v1/family-plans", Some("penyusup"), None).await;
    let own = mine[0]["id"].as_str().unwrap().to_string();
    let mut checked = 0;
    for (path, method) in plan_ops()
        .into_iter()
        .filter(|(p, _)| p.contains("{member_id}"))
    {
        let uri = format!("/v1{}", fill(&path, &own, &w.member_id, &w.period));
        let (st, e) = send(
            &db,
            verb(method),
            &uri,
            Some("penyusup"),
            body_for(method, &path),
        )
        .await;
        assert_eq!(
            (st, e["code"].as_str()),
            (404, Some("NOT_FOUND")),
            "{method} {path}"
        );
        checked += 1;
    }
    assert!(checked >= 3, "hanya {checked} operasi diperiksa");
    assert_eq!(snapshot(&db).await, before);
}

#[sqlx::test]
async fn auth_031_lists_never_include_other_hosts_plans(db: PgPool) {
    world(&db).await;
    let names = |l: &Value| {
        l.as_array()
            .unwrap()
            .iter()
            .map(|p| p["name"].as_str().unwrap().to_string())
            .collect::<Vec<_>>()
    };
    let (_, mine) = send(&db, Method::GET, "/v1/family-plans", Some("raka"), None).await;
    let (_, theirs) = send(&db, Method::GET, "/v1/family-plans", Some("penyusup"), None).await;
    assert_eq!(names(&mine), ["Netflix"]);
    assert_eq!(names(&theirs), ["Milik penyusup"]);
    let (_, nobody) = send(
        &db,
        Method::GET,
        "/v1/family-plans",
        Some("orang-baru"),
        None,
    )
    .await;
    assert_eq!(nobody, json!([]));
}

#[sqlx::test]
async fn auth_003_every_family_plan_endpoint_requires_a_token(db: PgPool) {
    let w = world(&db).await;
    let before = snapshot(&db).await;
    let mut checked = 0;
    for (path, method) in plan_ops() {
        let uri = format!("/v1{}", fill(&path, &w.plan_id, &w.member_id, &w.period));
        let (st, e) = send(&db, verb(method), &uri, None, body_for(method, &path)).await;
        assert_eq!(
            (st, e["code"].as_str()),
            (401, Some("UNAUTHENTICATED")),
            "{method} {path}"
        );
        checked += 1;
    }
    assert!(checked >= 9, "hanya {checked} operasi diperiksa");
    assert_eq!(snapshot(&db).await, before);
}

#[sqlx::test]
async fn auth_031_only_the_host_can_delete_the_plan(db: PgPool) {
    let w = world(&db).await;
    let (st, _) = send(
        &db,
        Method::DELETE,
        &format!("/v1/family-plans/{}", w.plan_id),
        Some("penyusup"),
        None,
    )
    .await;
    assert_eq!(st, 404);
    let (st, p) = send(
        &db,
        Method::GET,
        &format!("/v1/family-plans/{}", w.plan_id),
        Some("raka"),
        None,
    )
    .await;
    assert_eq!((st, p["filled_slots"].clone()), (200, json!(2)));
    let (st, _) = send(
        &db,
        Method::DELETE,
        &format!("/v1/family-plans/{}", w.plan_id),
        Some("raka"),
        None,
    )
    .await;
    assert_eq!(st, 204);
}
