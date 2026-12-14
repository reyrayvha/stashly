//! VLT-001..008 dan VLT-020/021: membuat, bergabung, kode baru, keluar, arsip, dan angka detail.

mod common;

use axum::{
    body::Body,
    http::{Method, Request, header},
};
use chrono::{Duration, NaiveDate, Utc};
use common::*;
use http_body_util::BodyExt;
use serde_json::{Value, json};
use sqlx::PgPool;
use stashly_api::{
    app,
    time::{DEFAULT_TZ, today_in},
};
use tower::ServiceExt;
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

fn date_in(days: i64) -> NaiveDate {
    today_in(DEFAULT_TZ, Utc::now()) + Duration::days(days)
}

async fn create(db: &PgPool, uid: &str, name: &str, target: i64) -> Value {
    let body =
        json!({ "name": name, "target_amount": target, "target_date": date_in(30).to_string() });
    let (st, v) = send(db, Method::POST, "/v1/vaults", Some(uid), Some(body)).await;
    assert_eq!(st, 201, "{v}");
    v
}

async fn join(db: &PgPool, uid: &str, code: &str) -> (u16, Value) {
    send(
        db,
        Method::POST,
        "/v1/vaults/join",
        Some(uid),
        Some(json!({ "invite_code": code })),
    )
    .await
}

async fn post(db: &PgPool, uid: &str, vault: &str, action: &str) -> (u16, Value) {
    send(
        db,
        Method::POST,
        &format!("/v1/vaults/{vault}/{action}"),
        Some(uid),
        None,
    )
    .await
}

async fn detail(db: &PgPool, uid: &str, vault: &str) -> (u16, Value) {
    send(
        db,
        Method::GET,
        &format!("/v1/vaults/{vault}"),
        Some(uid),
        None,
    )
    .await
}

async fn user_id(db: &PgPool, uid: &str) -> Uuid {
    send(db, Method::GET, "/v1/me", Some(uid), None).await;
    sqlx::query_scalar("SELECT id FROM users WHERE firebase_uid = $1")
        .bind(uid)
        .fetch_one(db)
        .await
        .unwrap()
}

/// Sisipkan baris ledger langsung (endpoint setor baru ada di T003-04).
async fn ledger(
    db: &PgPool,
    vault: &str,
    user: Option<Uuid>,
    kind: &str,
    amount: i64,
    reverses: Option<Uuid>,
) -> Uuid {
    let id = Uuid::now_v7();
    sqlx::query("INSERT INTO vault_deposits (id, vault_id, user_id, kind, amount, reverses_id) VALUES ($1, $2, $3, $4, $5, $6)")
        .bind(id)
        .bind(vault.parse::<Uuid>().unwrap())
        .bind(user)
        .bind(kind)
        .bind(amount)
        .bind(reverses)
        .execute(db)
        .await
        .unwrap();
    id
}

fn id(v: &Value) -> String {
    v["id"].as_str().unwrap().to_string()
}

fn code(v: &Value) -> String {
    v["invite_code"].as_str().unwrap().to_string()
}

#[sqlx::test]
async fn vlt_001_creator_becomes_owner_with_a_valid_code_and_first_style(db: PgPool) {
    let v = create(&db, "raka", "Liburan Bali", 5_000_000).await;
    assert_eq!(v["name"], "Liburan Bali");
    assert_eq!(
        (
            v["total"].clone(),
            v["percent"].clone(),
            v["member_count"].clone()
        ),
        (json!(0), json!(0), json!(1))
    );
    assert_eq!(
        (
            v["my_role"].clone(),
            v["archived"].clone(),
            v["others_contribution"].clone()
        ),
        (json!("owner"), json!(false), json!(0))
    );
    let c = code(&v);
    assert!(
        c.len() == 6
            && c.chars()
                .all(|ch| "ABCDEFGHJKLMNPQRSTUVWXYZ23456789".contains(ch)),
        "{c}"
    );
    let m = &v["members"][0];
    assert_eq!(
        (
            m["role"].clone(),
            m["accent"].clone(),
            m["shape"].clone(),
            m["contribution"].clone()
        ),
        (json!("owner"), json!("blue"), json!("circle"), json!(0))
    );
    assert_eq!(v["avatars"][0]["initial"].as_str().unwrap().len(), 1);
}

#[sqlx::test]
async fn vlt_001_every_vault_gets_its_own_code(db: PgPool) {
    let mut codes = std::collections::HashSet::new();
    for i in 0..15 {
        codes.insert(code(&create(&db, "raka", &format!("V{i}"), 100_000).await));
    }
    assert_eq!(codes.len(), 15);
}

#[sqlx::test]
async fn vlt_001_validation_reports_every_bad_field(db: PgPool) {
    let bad =
        json!({ "name": "  ", "target_amount": 9_999, "target_date": date_in(0).to_string() });
    let (st, e) = send(&db, Method::POST, "/v1/vaults", Some("raka"), Some(bad)).await;
    assert_eq!(st, 422);
    assert_eq!(e["code"], "VALIDATION_FAILED");
    for f in ["name", "target_amount", "target_date"] {
        assert!(e["fields"][f].is_string(), "{f}: {e}");
    }
    let (st, _) = send(
        &db,
        Method::POST,
        "/v1/vaults",
        Some("raka"),
        Some(json!({})),
    )
    .await;
    assert_eq!(st, 422);
    let (_, list) = send(&db, Method::GET, "/v1/vaults", Some("raka"), None).await;
    assert_eq!(list, json!([]));
}

#[sqlx::test]
async fn vlt_001_boundaries_are_accepted(db: PgPool) {
    for (name, target) in [("x".repeat(40), 10_000_i64), ("a".into(), 10_000_000_000)] {
        let body =
            json!({ "name": name, "target_amount": target, "target_date": date_in(1).to_string() });
        let (st, _) = send(&db, Method::POST, "/v1/vaults", Some("raka"), Some(body)).await;
        assert_eq!(st, 201);
    }
    let body = json!({ "name": "x".repeat(41), "target_amount": 10_000, "target_date": date_in(1).to_string() });
    assert_eq!(
        send(&db, Method::POST, "/v1/vaults", Some("raka"), Some(body))
            .await
            .0,
        422
    );
}

#[sqlx::test]
async fn vlt_002_joining_adds_a_member_with_the_next_style_and_is_idempotent(db: PgPool) {
    let v = create(&db, "raka", "Liburan", 5_000_000).await;
    let (st, j) = join(&db, "nadia", &code(&v)).await;
    assert_eq!(st, 200, "{j}");
    assert_eq!(
        (j["my_role"].clone(), j["member_count"].clone()),
        (json!("member"), json!(2))
    );
    let nadia = j["members"]
        .as_array()
        .unwrap()
        .iter()
        .find(|m| m["role"] == "member")
        .unwrap();
    assert_eq!(
        (nadia["accent"].clone(), nadia["shape"].clone()),
        (json!("red"), json!("square"))
    );

    // gabung lagi → sama saja, tanpa error dan tanpa anggota ganda
    let (st, again) = join(&db, "nadia", &code(&v)).await;
    assert_eq!((st, again["member_count"].clone()), (200, json!(2)));
    // owner memakai kodenya sendiri → tetap owner
    let (st, own) = join(&db, "raka", &code(&v)).await;
    assert_eq!(
        (st, own["my_role"].clone(), own["member_count"].clone()),
        (200, json!("owner"), json!(2))
    );
}

#[sqlx::test]
async fn vlt_002_code_is_accepted_in_lowercase_and_with_surrounding_spaces(db: PgPool) {
    let v = create(&db, "raka", "Liburan", 5_000_000).await;
    let (st, _) = join(&db, "nadia", &format!("  {}  ", code(&v).to_lowercase())).await;
    assert_eq!(st, 200);
}

#[sqlx::test]
async fn vlt_002_members_get_the_four_styles_in_order(db: PgPool) {
    let v = create(&db, "u0", "Rame", 1_000_000).await;
    let mut last = Value::Null;
    for i in 1..6 {
        last = join(&db, &format!("u{i}"), &code(&v)).await.1;
    }
    let styles: Vec<(String, String)> = last["members"]
        .as_array()
        .unwrap()
        .iter()
        .map(|m| {
            (
                m["accent"].as_str().unwrap().into(),
                m["shape"].as_str().unwrap().into(),
            )
        })
        .collect();
    let want = [
        ("blue", "circle"),
        ("red", "square"),
        ("yellow", "triangle"),
        ("black", "circle"),
        ("blue", "circle"),
        ("red", "square"),
    ];
    assert_eq!(styles, want.map(|(a, s)| (a.to_string(), s.to_string())));
    assert_eq!(
        last["avatars"].as_array().unwrap().len(),
        4,
        "avatar maksimal 4"
    );
}

#[sqlx::test]
async fn vlt_003_unknown_malformed_and_archived_codes_are_invite_not_found(db: PgPool) {
    let v = create(&db, "raka", "Liburan", 5_000_000).await;
    for bad in ["ZZZZZZ", "", "ABC", "ABCDE0", "toolongcode"] {
        let (st, e) = join(&db, "nadia", bad).await;
        assert_eq!(
            (st, e["code"].clone()),
            (404, json!("INVITE_NOT_FOUND")),
            "{bad:?}"
        );
    }
    assert_eq!(post(&db, "raka", &id(&v), "archive").await.0, 204);
    let (st, e) = join(&db, "nadia", &code(&v)).await;
    assert_eq!((st, e["code"].clone()), (404, json!("INVITE_NOT_FOUND")));
    // bukan anggota → tetap tidak ada akses
    assert_eq!(detail(&db, "nadia", &id(&v)).await.0, 404);
}

#[sqlx::test]
async fn vlt_003_the_thirteenth_member_is_refused_but_existing_members_can_rejoin(db: PgPool) {
    let v = create(&db, "u0", "Rame", 1_000_000).await;
    for i in 1..12 {
        assert_eq!(join(&db, &format!("u{i}"), &code(&v)).await.0, 200, "u{i}");
    }
    let (st, e) = join(&db, "u12", &code(&v)).await;
    assert_eq!((st, e["code"].clone()), (409, json!("VAULT_FULL")));
    assert_eq!(detail(&db, "u12", &id(&v)).await.0, 404, "tidak ikut masuk");
    assert_eq!(
        join(&db, "u5", &code(&v)).await.0,
        200,
        "anggota lama tetap idempoten walau penuh"
    );
    // satu keluar → ada tempat lagi
    assert_eq!(post(&db, "u11", &id(&v), "leave").await.0, 204);
    assert_eq!(join(&db, "u12", &code(&v)).await.0, 200);
}

#[sqlx::test]
async fn vlt_003_parallel_joins_never_exceed_twelve_members(db: PgPool) {
    let v = create(&db, "owner", "Rame", 1_000_000).await;
    let c = code(&v);
    let tasks: Vec<_> = (0..20)
        .map(|i| {
            let (db, c) = (db.clone(), c.clone());
            tokio::spawn(async move { join(&db, &format!("p{i}"), &c).await.0 })
        })
        .collect();
    let mut ok = 0;
    let mut full = 0;
    for t in tasks {
        match t.await.unwrap() {
            200 => ok += 1,
            409 => full += 1,
            other => panic!("status tak terduga {other}"),
        }
    }
    assert_eq!((ok, full), (11, 9));
    let (_, d) = detail(&db, "owner", &id(&v)).await;
    assert_eq!(d["member_count"], 12);
    // gaya tiap anggota sesuai urutan (tidak ada dua anggota yang berebut urutan yang sama)
    let mut counts = std::collections::BTreeMap::new();
    for m in d["members"].as_array().unwrap() {
        *counts
            .entry((
                m["accent"].as_str().unwrap().to_string(),
                m["shape"].as_str().unwrap().to_string(),
            ))
            .or_insert(0) += 1;
    }
    assert!(
        counts.values().all(|c| *c == 3),
        "12 anggota = 3 putaran penuh: {counts:?}"
    );
}

#[sqlx::test]
async fn vlt_005_regenerating_replaces_the_code_and_the_old_one_stops_working(db: PgPool) {
    let v = create(&db, "raka", "Liburan", 5_000_000).await;
    let old = code(&v);
    join(&db, "nadia", &old).await;
    let (st, new) = post(&db, "raka", &id(&v), "invite-code").await;
    assert_eq!(st, 200);
    let fresh = code(&new);
    assert_ne!(fresh, old);
    assert_eq!(join(&db, "dewi", &old).await.0, 404);
    assert_eq!(join(&db, "dewi", &fresh).await.0, 200);
    // semua anggota melihat kode terbaru
    assert_eq!(code(&detail(&db, "nadia", &id(&v)).await.1), fresh);
}

#[sqlx::test]
async fn vlt_005_only_the_owner_may_regenerate_and_not_when_archived(db: PgPool) {
    let v = create(&db, "raka", "Liburan", 5_000_000).await;
    join(&db, "nadia", &code(&v)).await;
    let (st, e) = post(&db, "nadia", &id(&v), "invite-code").await;
    assert_eq!((st, e["code"].clone()), (403, json!("NOT_VAULT_OWNER")));
    assert_eq!(
        post(&db, "orang-asing", &id(&v), "invite-code").await.0,
        404
    );
    post(&db, "raka", &id(&v), "archive").await;
    let (st, e) = post(&db, "raka", &id(&v), "invite-code").await;
    assert_eq!((st, e["code"].clone()), (409, json!("VAULT_ARCHIVED")));
}

#[sqlx::test]
async fn vlt_005_a_join_racing_a_regeneration_never_uses_a_stale_code(db: PgPool) {
    let v = create(&db, "raka", "Liburan", 5_000_000).await;
    let old = code(&v);
    let regen = {
        let (db, vid) = (db.clone(), id(&v));
        tokio::spawn(async move { post(&db, "raka", &vid, "invite-code").await })
    };
    let joins: Vec<_> = (0..6)
        .map(|i| {
            let (db, old) = (db.clone(), old.clone());
            tokio::spawn(async move { join(&db, &format!("j{i}"), &old).await.0 })
        })
        .collect();
    let (_, new) = regen.await.unwrap();
    let mut joined = 0;
    for j in joins {
        match j.await.unwrap() {
            200 => joined += 1,
            404 => {}
            s => panic!("{s}"),
        }
    }
    // yang berhasil masuk memang masuk sebelum kode diganti; sesudahnya kode lama pasti ditolak
    let (_, d) = detail(&db, "raka", &id(&v)).await;
    assert_eq!(d["member_count"], 1 + joined);
    assert_eq!(code(&d), code(&new));
    assert_eq!(join(&db, "terlambat", &old).await.0, 404);
}

#[sqlx::test]
async fn vlt_006_a_member_can_leave_and_their_deposits_stay_in_the_total(db: PgPool) {
    let v = create(&db, "raka", "Liburan", 1_000_000).await;
    join(&db, "nadia", &code(&v)).await;
    let (raka, nadia) = (user_id(&db, "raka").await, user_id(&db, "nadia").await);
    ledger(&db, &id(&v), Some(raka), "deposit", 100_000, None).await;
    ledger(&db, &id(&v), Some(nadia), "deposit", 250_000, None).await;

    assert_eq!(post(&db, "nadia", &id(&v), "leave").await.0, 204);
    assert_eq!(
        detail(&db, "nadia", &id(&v)).await.0,
        404,
        "bukan anggota lagi"
    );
    assert_eq!(
        post(&db, "nadia", &id(&v), "leave").await.0,
        404,
        "keluar dua kali"
    );
    let (_, d) = detail(&db, "raka", &id(&v)).await;
    assert_eq!(
        (
            d["member_count"].clone(),
            d["total"].clone(),
            d["others_contribution"].clone()
        ),
        (json!(1), json!(350_000), json!(250_000))
    );
    assert_eq!(d["members"][0]["contribution"], 100_000);
}

#[sqlx::test]
async fn vlt_006_the_owner_cannot_leave_and_strangers_get_404(db: PgPool) {
    let v = create(&db, "raka", "Liburan", 1_000_000).await;
    let (st, e) = post(&db, "raka", &id(&v), "leave").await;
    assert_eq!((st, e["code"].clone()), (409, json!("OWNER_CANNOT_LEAVE")));
    assert_eq!(post(&db, "orang-asing", &id(&v), "leave").await.0, 404);
    assert_eq!(detail(&db, "raka", &id(&v)).await.1["member_count"], 1);
}

#[sqlx::test]
async fn vlt_007_owner_archives_and_the_vault_becomes_read_only_for_everyone(db: PgPool) {
    let v = create(&db, "raka", "Liburan", 1_000_000).await;
    join(&db, "nadia", &code(&v)).await;
    let (st, e) = post(&db, "nadia", &id(&v), "archive").await;
    assert_eq!((st, e["code"].clone()), (403, json!("NOT_VAULT_OWNER")));
    assert_eq!(post(&db, "orang-asing", &id(&v), "archive").await.0, 404);

    assert_eq!(post(&db, "raka", &id(&v), "archive").await.0, 204);
    assert_eq!(
        post(&db, "raka", &id(&v), "archive").await.0,
        204,
        "idempoten"
    );
    // masih bisa dibaca oleh semua anggota, tetapi keluar dari daftar aktif
    for u in ["raka", "nadia"] {
        let (st, d) = detail(&db, u, &id(&v)).await;
        assert_eq!((st, d["archived"].clone()), (200, json!(true)));
        let (_, list) = send(&db, Method::GET, "/v1/vaults", Some(u), None).await;
        assert_eq!(list, json!([]), "{u}");
    }
    // anggota masih boleh keluar dari brankas yang diarsipkan
    assert_eq!(post(&db, "nadia", &id(&v), "leave").await.0, 204);
}

#[sqlx::test]
async fn vlt_008_non_members_and_bad_ids_get_404_for_every_vault_endpoint(db: PgPool) {
    let v = create(&db, "raka", "Rahasia", 1_000_000).await;
    let vid = id(&v);
    assert_eq!(detail(&db, "orang-asing", &vid).await.0, 404);
    for action in ["invite-code", "leave", "archive"] {
        assert_eq!(
            post(&db, "orang-asing", &vid, action).await.0,
            404,
            "{action}"
        );
    }
    let missing = Uuid::now_v7().to_string();
    assert_eq!(detail(&db, "raka", &missing).await.0, 404);
    assert_eq!(detail(&db, "raka", "bukan-uuid").await.0, 404);
    // tanpa token → 401
    assert_eq!(
        send(&db, Method::GET, &format!("/v1/vaults/{vid}"), None, None)
            .await
            .0,
        401
    );
    assert_eq!(
        send(&db, Method::GET, "/v1/vaults", None, None).await.0,
        401
    );
    // daftar milik orang asing kosong
    let (_, list) = send(&db, Method::GET, "/v1/vaults", Some("orang-asing"), None).await;
    assert_eq!(list, json!([]));
}

#[sqlx::test]
async fn vlt_020_total_is_the_net_ledger_and_percent_is_capped_at_100(db: PgPool) {
    let v = create(&db, "raka", "Laptop", 1_000_000).await;
    let raka = user_id(&db, "raka").await;
    let a = ledger(&db, &id(&v), Some(raka), "deposit", 400_000, None).await;
    ledger(&db, &id(&v), Some(raka), "deposit", 333_000, None).await;
    let (_, d) = detail(&db, "raka", &id(&v)).await;
    assert_eq!(
        (
            d["total"].clone(),
            d["percent"].clone(),
            d["my_contribution"].clone()
        ),
        (json!(733_000), json!(73), json!(733_000))
    );
    ledger(&db, &id(&v), Some(raka), "reversal", 400_000, Some(a)).await;
    assert_eq!(
        detail(&db, "raka", &id(&v)).await.1["total"],
        333_000,
        "pembatalan mengurangi total"
    );
    ledger(&db, &id(&v), Some(raka), "deposit", 5_000_000, None).await;
    let (_, d) = detail(&db, "raka", &id(&v)).await;
    assert_eq!(
        (d["total"].clone(), d["percent"].clone()),
        (json!(5_333_000), json!(100))
    );
}

#[sqlx::test]
async fn vlt_021_each_member_has_a_net_contribution_and_the_rest_goes_to_others(db: PgPool) {
    let v = create(&db, "raka", "Liburan", 10_000_000).await;
    join(&db, "nadia", &code(&v)).await;
    join(&db, "dewi", &code(&v)).await;
    let (raka, nadia, dewi) = (
        user_id(&db, "raka").await,
        user_id(&db, "nadia").await,
        user_id(&db, "dewi").await,
    );
    ledger(&db, &id(&v), Some(raka), "deposit", 1_000_000, None).await;
    let n = ledger(&db, &id(&v), Some(nadia), "deposit", 650_000, None).await;
    ledger(&db, &id(&v), Some(nadia), "reversal", 650_000, Some(n)).await;
    ledger(&db, &id(&v), Some(nadia), "deposit", 200_000, None).await;
    ledger(&db, &id(&v), Some(dewi), "deposit", 500_000, None).await;
    // anggota terhapus (user_id NULL) dan mantan anggota
    ledger(&db, &id(&v), None, "deposit", 70_000, None).await;
    assert_eq!(post(&db, "dewi", &id(&v), "leave").await.0, 204);

    let (_, d) = detail(&db, "nadia", &id(&v)).await;
    let by_name = |name: &str| {
        d["members"]
            .as_array()
            .unwrap()
            .iter()
            .find(|m| {
                m["user_id"]
                    == json!(match name {
                        "raka" => raka,
                        "nadia" => nadia,
                        _ => dewi,
                    })
            })
            .cloned()
    };
    assert_eq!(by_name("raka").unwrap()["contribution"], 1_000_000);
    assert_eq!(by_name("nadia").unwrap()["contribution"], 200_000);
    assert!(by_name("dewi").is_none());
    assert_eq!(
        d["others_contribution"], 570_000,
        "dewi 500.000 + terhapus 70.000"
    );
    assert_eq!(d["total"], 1_770_000);
    assert_eq!(d["my_contribution"], 200_000);
    // jumlah bagian selalu sama dengan total
    let parts: i64 = d["members"]
        .as_array()
        .unwrap()
        .iter()
        .map(|m| m["contribution"].as_i64().unwrap())
        .sum::<i64>()
        + d["others_contribution"].as_i64().unwrap();
    assert_eq!(parts, d["total"].as_i64().unwrap());
}

#[sqlx::test]
async fn vlt_001_list_shows_only_my_active_vaults_with_my_contribution(db: PgPool) {
    let a = create(&db, "raka", "A", 1_000_000).await;
    create(&db, "nadia", "B", 1_000_000).await;
    join(&db, "nadia", &code(&a)).await;
    let nadia = user_id(&db, "nadia").await;
    ledger(&db, &id(&a), Some(nadia), "deposit", 125_000, None).await;
    let (st, list) = send(&db, Method::GET, "/v1/vaults", Some("nadia"), None).await;
    assert_eq!(st, 200);
    let names: Vec<_> = list
        .as_array()
        .unwrap()
        .iter()
        .map(|v| v["name"].as_str().unwrap())
        .collect();
    assert_eq!(names, ["A", "B"]);
    assert_eq!(
        (
            list[0]["my_contribution"].clone(),
            list[0]["total"].clone(),
            list[0]["member_count"].clone()
        ),
        (json!(125_000), json!(125_000), json!(2))
    );
    assert!(
        list[0].get("invite_code").is_none() && list[0].get("members").is_none(),
        "ringkasan tidak memuat detail"
    );
    let (_, raka) = send(&db, Method::GET, "/v1/vaults", Some("raka"), None).await;
    assert_eq!(raka.as_array().unwrap().len(), 1);
}
