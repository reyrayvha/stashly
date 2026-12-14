//! VLT-010..013: setoran, pembatalan milik sendiri, dan ledger transparan brankas.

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

fn id(v: &Value) -> String {
    v["id"].as_str().unwrap().to_string()
}

fn code(v: &Value) -> String {
    v["invite_code"].as_str().unwrap().to_string()
}

async fn deposit(
    db: &PgPool,
    uid: &str,
    vault: &str,
    amount: i64,
    note: Option<&str>,
) -> (u16, Value) {
    let mut b = json!({ "amount": amount });
    if let Some(n) = note {
        b["note"] = json!(n);
    }
    send(
        db,
        Method::POST,
        &format!("/v1/vaults/{vault}/entries"),
        Some(uid),
        Some(b),
    )
    .await
}

async fn entries(db: &PgPool, uid: &str, vault: &str, cursor: Option<&str>) -> (u16, Value) {
    let q = cursor.map(|c| format!("?cursor={c}")).unwrap_or_default();
    send(
        db,
        Method::GET,
        &format!("/v1/vaults/{vault}/entries{q}"),
        Some(uid),
        None,
    )
    .await
}

async fn reverse(db: &PgPool, uid: &str, vault: &str, entry: &str) -> (u16, Value) {
    send(
        db,
        Method::POST,
        &format!("/v1/vaults/{vault}/entries/{entry}/reverse"),
        Some(uid),
        None,
    )
    .await
}

/// ID entri terbaru di ledger menurut API.
async fn latest(db: &PgPool, uid: &str, vault: &str) -> String {
    id(&entries(db, uid, vault, None).await.1["items"][0])
}

async fn setup(db: &PgPool) -> String {
    let v = create(db, "raka", "Liburan", 1_000_000).await;
    join(db, "nadia", &code(&v)).await;
    id(&v)
}

#[sqlx::test]
async fn vlt_010_a_member_records_a_deposit_under_their_own_name(db: PgPool) {
    let vid = setup(&db).await;
    let (st, d) = deposit(&db, "nadia", &vid, 250_000, Some("  Tiket pesawat ")).await;
    assert_eq!(st, 201, "{d}");
    assert_eq!(
        (
            d["total"].clone(),
            d["percent"].clone(),
            d["my_contribution"].clone()
        ),
        (json!(250_000), json!(25), json!(250_000))
    );
    let (_, page) = entries(&db, "raka", &vid, None).await;
    let e = &page["items"][0];
    assert_eq!(
        (e["kind"].clone(), e["amount"].clone(), e["note"].clone()),
        (json!("deposit"), json!(250_000), json!("Tiket pesawat"))
    );
    assert_eq!(
        (
            e["author_name"].is_string(),
            e["is_mine"].clone(),
            e["reversed"].clone()
        ),
        (true, json!(false), json!(false))
    );
    assert_eq!(
        entries(&db, "nadia", &vid, None).await.1["items"][0]["is_mine"],
        true
    );
    // waktu dari server, bukan klien
    let at = chrono::DateTime::parse_from_rfc3339(e["occurred_at"].as_str().unwrap()).unwrap();
    assert!((Utc::now() - at.with_timezone(&Utc)).num_seconds().abs() < 60);
}

#[sqlx::test]
async fn vlt_010_amount_and_note_limits(db: PgPool) {
    let vid = setup(&db).await;
    for ok in [1, 1_000_000_000] {
        assert_eq!(deposit(&db, "raka", &vid, ok, None).await.0, 201, "{ok}");
    }
    for bad in [0, -1, 1_000_000_001] {
        let (st, e) = deposit(&db, "raka", &vid, bad, None).await;
        assert_eq!(
            (st, e["code"].clone()),
            (422, json!("VALIDATION_FAILED")),
            "{bad}"
        );
        assert!(e["fields"]["amount"].is_string());
    }
    assert_eq!(
        deposit(&db, "raka", &vid, 5, Some(&"x".repeat(80))).await.0,
        201
    );
    let (st, e) = deposit(&db, "raka", &vid, 5, Some(&"x".repeat(81))).await;
    assert_eq!((st, e["fields"]["note"].is_string()), (422, true));
    let (st, _) = send(
        &db,
        Method::POST,
        &format!("/v1/vaults/{vid}/entries"),
        Some("raka"),
        Some(json!({})),
    )
    .await;
    assert_eq!(st, 422);
    // blank note → disimpan tanpa catatan
    let (_, _) = deposit(&db, "raka", &vid, 7, Some("   ")).await;
    assert_eq!(
        entries(&db, "raka", &vid, None).await.1["items"][0]["note"],
        Value::Null
    );
}

#[sqlx::test]
async fn vlt_010_non_members_cannot_deposit_and_archived_vaults_refuse(db: PgPool) {
    let vid = setup(&db).await;
    assert_eq!(deposit(&db, "orang-asing", &vid, 1000, None).await.0, 404);
    assert_eq!(
        send(
            &db,
            Method::POST,
            &format!("/v1/vaults/{vid}/entries"),
            None,
            Some(json!({"amount": 5}))
        )
        .await
        .0,
        401
    );
    // 404 didahulukan dari validasi: orang asing tidak bisa menebak apa pun dari 422
    assert_eq!(deposit(&db, "orang-asing", &vid, -1, None).await.0, 404);
    post(&db, "raka", &vid, "archive").await;
    let (st, e) = deposit(&db, "nadia", &vid, 1000, None).await;
    assert_eq!((st, e["code"].clone()), (409, json!("VAULT_ARCHIVED")));
    // mantan anggota juga tidak bisa
    post(&db, "nadia", &vid, "leave").await;
    assert_eq!(deposit(&db, "nadia", &vid, 1000, None).await.0, 404);
}

#[sqlx::test]
async fn vlt_011_a_member_reverses_their_own_deposit(db: PgPool) {
    let vid = setup(&db).await;
    deposit(&db, "nadia", &vid, 300_000, None).await;
    deposit(&db, "raka", &vid, 100_000, None).await;
    let (_, page) = entries(&db, "nadia", &vid, None).await;
    let mine = page["items"]
        .as_array()
        .unwrap()
        .iter()
        .find(|e| e["is_mine"] == true)
        .unwrap()
        .clone();
    let (st, d) = reverse(&db, "nadia", &vid, mine["id"].as_str().unwrap()).await;
    assert_eq!(st, 201, "{d}");
    assert_eq!(
        (d["total"].clone(), d["my_contribution"].clone()),
        (json!(100_000), json!(0))
    );

    let (_, page) = entries(&db, "raka", &vid, None).await;
    let items = page["items"].as_array().unwrap();
    assert_eq!(
        items.len(),
        3,
        "baris asli tetap ada, ditambah satu reversal"
    );
    assert_eq!(
        (
            items[0]["kind"].clone(),
            items[0]["reverses_id"].clone(),
            items[0]["amount"].clone()
        ),
        (json!("reversal"), mine["id"].clone(), json!(300_000))
    );
    assert!(
        items.iter().find(|e| e["id"] == mine["id"]).unwrap()["reversed"]
            .as_bool()
            .unwrap()
    );
}

#[sqlx::test]
async fn vlt_011_someone_elses_deposit_is_403_even_for_the_owner(db: PgPool) {
    let vid = setup(&db).await;
    deposit(&db, "nadia", &vid, 300_000, None).await;
    let entry = latest(&db, "raka", &vid).await;
    for who in ["raka", "dewi-anggota"] {
        if who != "raka" {
            // anggota lain yang bukan penyetor
            let (_, v) = detail_by_code(&db, &vid).await;
            join(&db, who, &v).await;
        }
        let (st, e) = reverse(&db, who, &vid, &entry).await;
        assert_eq!(
            (st, e["code"].clone()),
            (403, json!("NOT_ENTRY_OWNER")),
            "{who}"
        );
    }
    assert_eq!(
        entries(&db, "raka", &vid, None).await.1["items"]
            .as_array()
            .unwrap()
            .len(),
        1,
        "tidak ada yang berubah"
    );
    // orang asing (bukan anggota) → 404, bukan 403
    assert_eq!(reverse(&db, "orang-asing", &vid, &entry).await.0, 404);
}

async fn detail_by_code(db: &PgPool, vault: &str) -> (u16, String) {
    let (st, d) = send(
        db,
        Method::GET,
        &format!("/v1/vaults/{vault}"),
        Some("raka"),
        None,
    )
    .await;
    (st, code(&d))
}

#[sqlx::test]
async fn vlt_011_double_reversal_reversal_of_reversal_and_unknown_entries(db: PgPool) {
    let vid = setup(&db).await;
    deposit(&db, "nadia", &vid, 300_000, None).await;
    let entry = latest(&db, "nadia", &vid).await;
    assert_eq!(reverse(&db, "nadia", &vid, &entry).await.0, 201);
    let (st, e) = reverse(&db, "nadia", &vid, &entry).await;
    assert_eq!((st, e["code"].clone()), (409, json!("ALREADY_REVERSED")));
    let rev = latest(&db, "nadia", &vid).await;
    let (st, e) = reverse(&db, "nadia", &vid, &rev).await;
    assert_eq!((st, e["code"].clone()), (409, json!("ENTRY_IS_REVERSAL")));
    assert_eq!(
        reverse(&db, "nadia", &vid, &Uuid::now_v7().to_string())
            .await
            .0,
        404
    );
    assert_eq!(reverse(&db, "nadia", &vid, "bukan-uuid").await.0, 404);
    assert_eq!(detail(&db, "raka", &vid).await.1["total"], 0);
}

#[sqlx::test]
async fn vlt_011_an_entry_of_another_vault_is_404_and_archived_vault_refuses(db: PgPool) {
    let a = setup(&db).await;
    let b = id(&create(&db, "nadia", "Lain", 1_000_000).await);
    deposit(&db, "nadia", &b, 50_000, None).await;
    let foreign = latest(&db, "nadia", &b).await;
    assert_eq!(
        reverse(&db, "nadia", &a, &foreign).await.0,
        404,
        "entri brankas lain via brankas sendiri"
    );

    deposit(&db, "nadia", &a, 50_000, None).await;
    let mine = latest(&db, "nadia", &a).await;
    post(&db, "raka", &a, "archive").await;
    let (st, e) = reverse(&db, "nadia", &a, &mine).await;
    assert_eq!((st, e["code"].clone()), (409, json!("VAULT_ARCHIVED")));
}

#[sqlx::test]
async fn vlt_011_two_parallel_reversals_of_one_deposit_create_exactly_one_reversal(db: PgPool) {
    let vid = setup(&db).await;
    deposit(&db, "nadia", &vid, 300_000, None).await;
    let entry = latest(&db, "nadia", &vid).await;
    let tasks: Vec<_> = (0..6)
        .map(|_| {
            let (db, vid, entry) = (db.clone(), vid.clone(), entry.clone());
            tokio::spawn(async move { reverse(&db, "nadia", &vid, &entry).await.0 })
        })
        .collect();
    let mut codes = Vec::new();
    for t in tasks {
        codes.push(t.await.unwrap());
    }
    codes.sort();
    assert_eq!(codes, [201, 409, 409, 409, 409, 409]);
    assert_eq!(detail(&db, "raka", &vid).await.1["total"], 0);
}

#[sqlx::test]
async fn vlt_013_the_ledger_is_append_only_in_the_database(db: PgPool) {
    let vid = setup(&db).await;
    deposit(&db, "nadia", &vid, 300_000, None).await;
    let entry = latest(&db, "nadia", &vid).await;
    reverse(&db, "nadia", &vid, &entry).await;
    // tidak ada endpoint ubah/hapus
    for m in [Method::PATCH, Method::PUT, Method::DELETE] {
        let (st, _) = send(
            &db,
            m,
            &format!("/v1/vaults/{vid}/entries/{entry}"),
            Some("nadia"),
            Some(json!({"amount": 1})),
        )
        .await;
        assert!(st == 404 || st == 405, "{st}");
    }
    // baris asli tidak pernah berubah dan setiap reversal menunjuk tepat satu setoran
    let (amount, reversals): (i64, i64) = sqlx::query_as(
        "SELECT (SELECT amount FROM vault_deposits WHERE id = $1), (SELECT count(*) FROM vault_deposits WHERE reverses_id = $1)",
    )
    .bind(entry.parse::<Uuid>().unwrap())
    .fetch_one(&db)
    .await
    .unwrap();
    assert_eq!((amount, reversals), (300_000, 1));
}

#[sqlx::test]
async fn vlt_012_ledger_is_newest_first_with_stable_cursor_pagination(db: PgPool) {
    let vid = setup(&db).await;
    for i in 1..=45 {
        deposit(
            &db,
            if i % 2 == 0 { "raka" } else { "nadia" },
            &vid,
            i * 1000,
            None,
        )
        .await;
    }
    let mut seen = Vec::new();
    let mut cursor: Option<String> = None;
    let mut pages = 0;
    loop {
        let (st, p) = entries(&db, "raka", &vid, cursor.as_deref()).await;
        assert_eq!(st, 200);
        seen.extend(
            p["items"]
                .as_array()
                .unwrap()
                .iter()
                .map(|e| e["amount"].as_i64().unwrap()),
        );
        pages += 1;
        if pages == 1 {
            // entri baru masuk di antara halaman tidak menggeser halaman berikutnya
            deposit(&db, "raka", &vid, 999_000, None).await;
        }
        match p["next_cursor"].as_str() {
            Some(c) => cursor = Some(c.to_string()),
            None => break,
        }
    }
    assert_eq!(pages, 3);
    let want: Vec<i64> = (1..=45).rev().map(|i| i * 1000).collect();
    assert_eq!(seen, want, "terbaru dulu, tanpa duplikat atau lompatan");
    let (st, e) = entries(&db, "raka", &vid, Some("sampah")).await;
    assert_eq!((st, e["code"].clone()), (422, json!("VALIDATION_FAILED")));
}

#[sqlx::test]
async fn vlt_012_former_members_keep_their_name_and_deleted_accounts_show_as_null(db: PgPool) {
    let vid = setup(&db).await;
    deposit(&db, "nadia", &vid, 100_000, None).await;
    deposit(&db, "raka", &vid, 200_000, None).await;
    post(&db, "nadia", &vid, "leave").await;
    let (_, p) = entries(&db, "raka", &vid, None).await;
    let names: Vec<_> = p["items"]
        .as_array()
        .unwrap()
        .iter()
        .map(|e| e["author_name"].clone())
        .collect();
    assert!(
        names.iter().all(|n| n.is_string()),
        "mantan anggota tetap bernama: {names:?}"
    );
    // hapus akun nadia lewat API: setorannya tetap, nama menjadi null ("Anggota terhapus")
    let del = send(
        &db,
        Method::DELETE,
        "/v1/me",
        Some("nadia"),
        Some(json!({ "confirm": "HAPUS" })),
    )
    .await;
    assert!(del.0 == 204 || del.0 == 200, "{del:?}");
    let (_, p) = entries(&db, "raka", &vid, None).await;
    let items = p["items"].as_array().unwrap();
    assert_eq!(items.len(), 2);
    let ghost = items.iter().find(|e| e["amount"] == 100_000).unwrap();
    assert_eq!(
        (ghost["author_name"].clone(), ghost["is_mine"].clone()),
        (Value::Null, json!(false))
    );
    assert_eq!(
        detail(&db, "raka", &vid).await.1["others_contribution"],
        100_000
    );
}

#[sqlx::test]
async fn vlt_008_the_ledger_is_404_for_non_members_and_readable_when_archived(db: PgPool) {
    let vid = setup(&db).await;
    deposit(&db, "nadia", &vid, 100_000, None).await;
    assert_eq!(entries(&db, "orang-asing", &vid, None).await.0, 404);
    assert_eq!(
        entries(&db, "raka", &Uuid::now_v7().to_string(), None)
            .await
            .0,
        404
    );
    assert_eq!(
        send(
            &db,
            Method::GET,
            &format!("/v1/vaults/{vid}/entries"),
            None,
            None
        )
        .await
        .0,
        401
    );
    post(&db, "raka", &vid, "archive").await;
    assert_eq!(
        entries(&db, "nadia", &vid, None).await.1["items"]
            .as_array()
            .unwrap()
            .len(),
        1
    );
}

#[sqlx::test]
async fn vlt_010_parallel_deposits_all_land_and_sum_correctly(db: PgPool) {
    let vid = setup(&db).await;
    let tasks: Vec<_> = (0..30)
        .map(|i| {
            let (db, vid) = (db.clone(), vid.clone());
            tokio::spawn(async move {
                deposit(
                    &db,
                    if i % 2 == 0 { "raka" } else { "nadia" },
                    &vid,
                    1000,
                    None,
                )
                .await
                .0
            })
        })
        .collect();
    for t in tasks {
        assert_eq!(t.await.unwrap(), 201);
    }
    let d = detail(&db, "raka", &vid).await.1;
    assert_eq!(
        (d["total"].clone(), d["my_contribution"].clone()),
        (json!(30_000), json!(15_000))
    );
}
