//! VLT-008 dan VLT-011 untuk SEMUA endpoint `/vaults`: bukan anggota → 404 yang identik dengan id
//! yang tidak ada, anggota biasa → 403 untuk aksi owner dan untuk setoran orang lain, tanpa token →
//! 401, dan tidak ada efek samping dari percobaan yang ditolak.
//!
//! Daftar endpoint diambil dari OpenAPI yang dihasilkan kode, jadi endpoint brankas baru yang belum
//! punya aturan di sini membuat test ini gagal, bukan lolos diam-diam.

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
        ("post", "/vaults") => Some(json!({
            "name": "X", "target_amount": 1_000_000, "target_date": date_in(30),
        })),
        ("post", "/vaults/join") => Some(json!({ "invite_code": "ABCDEF" })),
        ("post", "/vaults/{vault_id}/invite-code")
        | ("post", "/vaults/{vault_id}/leave")
        | ("post", "/vaults/{vault_id}/archive")
        | ("post", "/vaults/{vault_id}/entries/{entry_id}/reverse") => None,
        ("post", "/vaults/{vault_id}/entries") => Some(json!({ "amount": 1_000 })),
        _ => panic!(
            "endpoint baru {method} {path}: tambahkan body uji dan aturan otorisasinya di sini"
        ),
    }
}

/// Status yang diharapkan untuk ANGGOTA BIASA (bukan owner) pada brankasnya sendiri. `leave`
/// diuji terpisah di akhir karena mengubah keanggotaan.
fn member_expectation(method: &str, path: &str) -> (u16, Option<&'static str>) {
    match (method, path) {
        ("get", "/vaults/{vault_id}") | ("get", "/vaults/{vault_id}/entries") => (200, None),
        ("post", "/vaults/{vault_id}/entries") => (201, None),
        ("post", "/vaults/{vault_id}/invite-code") | ("post", "/vaults/{vault_id}/archive") => {
            (403, Some("NOT_VAULT_OWNER"))
        }
        // entri yang diuji milik owner
        ("post", "/vaults/{vault_id}/entries/{entry_id}/reverse") => (403, Some("NOT_ENTRY_OWNER")),
        _ => panic!("endpoint baru {method} {path}: tentukan harapan untuk anggota biasa"),
    }
}

struct World {
    vault_id: String,
    code: String,
    /// Setoran milik owner (raka).
    owner_entry: Uuid,
}

/// raka = owner, nadia = anggota biasa, penyusup = bukan anggota (tapi pengguna terdaftar).
async fn world(db: &PgPool) -> World {
    let (st, v) = send(
        db,
        Method::POST,
        "/v1/vaults",
        Some("raka"),
        Some(body_for("post", "/vaults").unwrap()),
    )
    .await;
    assert_eq!(st, 201);
    let vault_id = v["id"].as_str().unwrap().to_string();
    let code = v["invite_code"].as_str().unwrap().to_string();
    let (st, _) = send(
        db,
        Method::POST,
        "/v1/vaults/join",
        Some("nadia"),
        Some(json!({ "invite_code": code })),
    )
    .await;
    assert_eq!(st, 200);
    for who in ["raka", "nadia"] {
        let (st, _) = send(
            db,
            Method::POST,
            &format!("/v1/vaults/{vault_id}/entries"),
            Some(who),
            Some(json!({ "amount": 50_000 })),
        )
        .await;
        assert_eq!(st, 201);
    }
    send(db, Method::GET, "/v1/vaults", Some("penyusup"), None).await;
    let owner_entry: Uuid = sqlx::query_scalar(
        "SELECT d.id FROM vault_deposits d JOIN users u ON u.id = d.user_id WHERE u.firebase_uid = 'raka'",
    )
    .fetch_one(db)
    .await
    .unwrap();
    World {
        vault_id,
        code,
        owner_entry,
    }
}

/// Foto kondisi brankas yang tidak boleh berubah oleh percobaan yang ditolak.
async fn snapshot(db: &PgPool, w: &World) -> Value {
    let (_, d) = send(
        db,
        Method::GET,
        &format!("/v1/vaults/{}", w.vault_id),
        Some("raka"),
        None,
    )
    .await;
    let (_, e) = send(
        db,
        Method::GET,
        &format!("/v1/vaults/{}/entries", w.vault_id),
        Some("raka"),
        None,
    )
    .await;
    let pending: i64 = sqlx::query_scalar("SELECT count(*) FROM reminders")
        .fetch_one(db)
        .await
        .unwrap();
    json!({ "detail": d, "entries": e, "reminders": pending })
}

fn vault_ops() -> Vec<(String, &'static str)> {
    let doc = ApiDoc::openapi();
    let mut out = Vec::new();
    for (path, item) in doc
        .paths
        .paths
        .iter()
        .filter(|(p, _)| p.starts_with("/vaults"))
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

fn fill(path: &str, vault: &str, entry: &str) -> String {
    path.replace("{vault_id}", vault)
        .replace("{entry_id}", entry)
}

#[sqlx::test]
async fn vlt_008_non_members_get_the_same_404_as_for_a_missing_vault_on_every_endpoint(db: PgPool) {
    let w = world(&db).await;
    let before = snapshot(&db, &w).await;
    let mut checked = 0;
    for (path, method) in vault_ops()
        .into_iter()
        .filter(|(p, _)| p.contains("{vault_id}"))
    {
        let body = body_for(method, &path);
        let real = fill(&path, &w.vault_id, &w.owner_entry.to_string());
        let ghost = fill(
            &path,
            &Uuid::now_v7().to_string(),
            &Uuid::now_v7().to_string(),
        );
        let m = Method::from_bytes(method.to_uppercase().as_bytes()).unwrap();
        let (s1, foreign) = send(
            &db,
            m.clone(),
            &format!("/v1{real}"),
            Some("penyusup"),
            body.clone(),
        )
        .await;
        let (s2, missing) = send(&db, m, &format!("/v1{ghost}"), Some("penyusup"), body).await;
        assert_eq!((s1, s2), (404, 404), "{method} {path}");
        assert_eq!(foreign["code"], "NOT_FOUND", "{method} {path}");
        assert_eq!(
            foreign, missing,
            "{method} {path}: tidak boleh membocorkan keberadaan brankas"
        );
        checked += 1;
    }
    assert!(
        checked >= 7,
        "hanya {checked} operasi diperiksa; apakah daftar endpoint terbaca?"
    );
    assert_eq!(
        snapshot(&db, &w).await,
        before,
        "percobaan penyusup tidak mengubah apa pun"
    );
}

#[sqlx::test]
async fn vlt_008_a_former_member_loses_all_access(db: PgPool) {
    let w = world(&db).await;
    let (st, _) = send(
        &db,
        Method::POST,
        &format!("/v1/vaults/{}/leave", w.vault_id),
        Some("nadia"),
        None,
    )
    .await;
    assert_eq!(st, 204);
    let before = snapshot(&db, &w).await;
    for (path, method) in vault_ops()
        .into_iter()
        .filter(|(p, _)| p.contains("{vault_id}"))
    {
        let m = Method::from_bytes(method.to_uppercase().as_bytes()).unwrap();
        let uri = format!(
            "/v1{}",
            fill(&path, &w.vault_id, &w.owner_entry.to_string())
        );
        let (s, e) = send(&db, m, &uri, Some("nadia"), body_for(method, &path)).await;
        assert_eq!(
            (s, e["code"].as_str()),
            (404, Some("NOT_FOUND")),
            "{method} {path}"
        );
    }
    assert_eq!(snapshot(&db, &w).await, before);
    let (_, list) = send(&db, Method::GET, "/v1/vaults", Some("nadia"), None).await;
    assert_eq!(list, json!([]));
}

#[sqlx::test]
async fn vlt_011_plain_members_are_forbidden_from_owner_actions_and_from_others_entries(
    db: PgPool,
) {
    let w = world(&db).await;
    let mut checked = 0;
    for (path, method) in vault_ops()
        .into_iter()
        .filter(|(p, _)| p.contains("{vault_id}"))
    {
        if path.ends_with("/leave") {
            continue;
        }
        let (want, code) = member_expectation(method, &path);
        let m = Method::from_bytes(method.to_uppercase().as_bytes()).unwrap();
        let uri = format!(
            "/v1{}",
            fill(&path, &w.vault_id, &w.owner_entry.to_string())
        );
        let (st, body) = send(&db, m, &uri, Some("nadia"), body_for(method, &path)).await;
        assert_eq!(st, want, "{method} {path}: {body}");
        if let Some(code) = code {
            assert_eq!(body["code"], code, "{method} {path}");
        }
        checked += 1;
    }
    assert!(checked >= 6, "hanya {checked} operasi diperiksa");
    // aksi yang ditolak tidak mengubah apa pun: kode lama masih berlaku, brankas tidak terarsip, setoran owner utuh
    let (_, d) = send(
        &db,
        Method::GET,
        &format!("/v1/vaults/{}", w.vault_id),
        Some("raka"),
        None,
    )
    .await;
    assert_eq!(
        (d["invite_code"].clone(), d["archived"].clone()),
        (json!(w.code), json!(false))
    );
    let reversed: i64 =
        sqlx::query_scalar("SELECT count(*) FROM vault_deposits WHERE kind = 'reversal'")
            .fetch_one(&db)
            .await
            .unwrap();
    assert_eq!(reversed, 0);
    // owner pun tidak bisa membatalkan setoran anggota
    let nadia_entry: Uuid = sqlx::query_scalar(
        "SELECT d.id FROM vault_deposits d JOIN users u ON u.id = d.user_id WHERE u.firebase_uid = 'nadia' AND d.kind = 'deposit' ORDER BY d.occurred_at LIMIT 1",
    )
    .fetch_one(&db)
    .await
    .unwrap();
    let (st, e) = send(
        &db,
        Method::POST,
        &format!("/v1/vaults/{}/entries/{nadia_entry}/reverse", w.vault_id),
        Some("raka"),
        None,
    )
    .await;
    assert_eq!((st, e["code"].as_str()), (403, Some("NOT_ENTRY_OWNER")));
    // sedangkan leave oleh anggota biasa berhasil
    let (st, _) = send(
        &db,
        Method::POST,
        &format!("/v1/vaults/{}/leave", w.vault_id),
        Some("nadia"),
        None,
    )
    .await;
    assert_eq!(st, 204);
}

#[sqlx::test]
async fn vlt_008_an_entry_of_another_vault_cannot_be_reached_through_a_vault_you_belong_to(
    db: PgPool,
) {
    let w = world(&db).await;
    // penyusup punya brankas sendiri, dan mencoba membatalkan setoran milik brankas lain lewatnya
    let (_, mine) = send(
        &db,
        Method::POST,
        "/v1/vaults",
        Some("penyusup"),
        Some(body_for("post", "/vaults").unwrap()),
    )
    .await;
    let mine = mine["id"].as_str().unwrap();
    let (st, e) = send(
        &db,
        Method::POST,
        &format!("/v1/vaults/{mine}/entries/{}/reverse", w.owner_entry),
        Some("penyusup"),
        None,
    )
    .await;
    assert_eq!((st, e["code"].as_str()), (404, Some("NOT_FOUND")));
    // dan sebaliknya: tidak bisa membaca brankas orang lain walau sudah punya brankas sendiri
    let (st, _) = send(
        &db,
        Method::GET,
        &format!("/v1/vaults/{}", w.vault_id),
        Some("penyusup"),
        None,
    )
    .await;
    assert_eq!(st, 404);
    let reversed: i64 =
        sqlx::query_scalar("SELECT count(*) FROM vault_deposits WHERE kind = 'reversal'")
            .fetch_one(&db)
            .await
            .unwrap();
    assert_eq!(reversed, 0);
}

#[sqlx::test]
async fn auth_003_every_vault_endpoint_requires_a_token(db: PgPool) {
    let w = world(&db).await;
    let mut checked = 0;
    for (path, method) in vault_ops() {
        let m = Method::from_bytes(method.to_uppercase().as_bytes()).unwrap();
        let uri = format!(
            "/v1{}",
            fill(&path, &w.vault_id, &w.owner_entry.to_string())
        );
        let (st, e) = send(&db, m, &uri, None, body_for(method, &path)).await;
        assert_eq!(
            (st, e["code"].as_str()),
            (401, Some("UNAUTHENTICATED")),
            "{method} {path}"
        );
        checked += 1;
    }
    assert!(checked >= 9, "hanya {checked} operasi diperiksa");
}

#[sqlx::test]
async fn vlt_008_list_and_join_only_ever_touch_the_callers_own_memberships(db: PgPool) {
    let w = world(&db).await;
    // penyusup tidak melihat brankas orang lain di daftar
    let (_, list) = send(&db, Method::GET, "/v1/vaults", Some("penyusup"), None).await;
    assert_eq!(list, json!([]));
    for uid in ["raka", "nadia"] {
        let (_, list) = send(&db, Method::GET, "/v1/vaults", Some(uid), None).await;
        assert_eq!(list.as_array().unwrap().len(), 1, "{uid}");
    }
    // kode undangan hanya terlihat oleh anggota
    let (_, d) = send(
        &db,
        Method::GET,
        &format!("/v1/vaults/{}", w.vault_id),
        Some("penyusup"),
        None,
    )
    .await;
    assert!(d.get("invite_code").is_none(), "{d}");
    // gabung dengan kode yang salah tidak menambah keanggotaan siapa pun
    let n: i64 = sqlx::query_scalar("SELECT count(*) FROM vault_members")
        .fetch_one(&db)
        .await
        .unwrap();
    let (st, _) = send(
        &db,
        Method::POST,
        "/v1/vaults/join",
        Some("penyusup"),
        Some(json!({ "invite_code": "ZZZZZZ" })),
    )
    .await;
    assert_eq!(st, 404);
    assert_eq!(
        sqlx::query_scalar::<_, i64>("SELECT count(*) FROM vault_members")
            .fetch_one(&db)
            .await
            .unwrap(),
        n
    );
}
