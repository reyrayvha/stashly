//! FAM-001..003, 005 (batas slot), 007, dan pembacaan FAM-010..012/020/024: plan, tautan ke
//! langganan Radar, dan sinkron harga.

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
use stashly_api::{
    app,
    subscriptions::rollover::run_once_at,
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

fn date_in(days: i64) -> String {
    (today_in(DEFAULT_TZ, Utc::now()) + Duration::days(days)).to_string()
}

async fn plan(db: &PgPool, uid: &str, body: Value) -> (u16, Value) {
    send(db, Method::POST, "/v1/family-plans", Some(uid), Some(body)).await
}

async fn netflix(db: &PgPool, uid: &str, amount: i64, cycle: &str) -> String {
    let body = json!({ "name": "Netflix", "amount": amount, "cycle": cycle, "next_due_date": date_in(10), "accent": "red" });
    let (st, s) = send(db, Method::POST, "/v1/subscriptions", Some(uid), Some(body)).await;
    assert_eq!(st, 201, "{s}");
    s["id"].as_str().unwrap().to_string()
}

fn id(v: &Value) -> String {
    v["id"].as_str().unwrap().to_string()
}

async fn patch(db: &PgPool, uid: &str, plan: &str, body: Value) -> (u16, Value) {
    send(
        db,
        Method::PATCH,
        &format!("/v1/family-plans/{plan}"),
        Some(uid),
        Some(body),
    )
    .await
}

async fn get(db: &PgPool, uid: &str, plan: &str) -> (u16, Value) {
    send(
        db,
        Method::GET,
        &format!("/v1/family-plans/{plan}"),
        Some(uid),
        None,
    )
    .await
}

/// Isi slot langsung lewat SQL (endpoint anggota baru ada di T004-03).
async fn add_member(db: &PgPool, plan: &str, slot: i16, name: &str) -> Uuid {
    let mid = Uuid::now_v7();
    sqlx::query("INSERT INTO family_plan_members (id, plan_id, slot_no, display_name) VALUES ($1, $2, $3, $4)")
        .bind(mid)
        .bind(plan.parse::<Uuid>().unwrap())
        .bind(slot)
        .bind(name)
        .execute(db)
        .await
        .unwrap();
    mid
}

#[sqlx::test]
async fn fam_001_creating_a_plan_puts_the_host_in_slot_one(db: PgPool) {
    send(
        &db,
        Method::PATCH,
        "/v1/me",
        Some("raka"),
        Some(json!({ "display_name": "Raka" })),
    )
    .await;
    let (st, p) = plan(
        &db,
        "raka",
        json!({ "name": "  Netflix Premium ", "price": 186_000, "total_slots": 4 }),
    )
    .await;
    assert_eq!(st, 201, "{p}");
    assert_eq!(
        (
            p["name"].clone(),
            p["price"].clone(),
            p["total_slots"].clone(),
            p["filled_slots"].clone()
        ),
        (json!("Netflix Premium"), json!(186_000), json!(4), json!(1))
    );
    assert_eq!(
        (
            p["share_per_slot"].clone(),
            p["host_net_cost"].clone(),
            p["unpaid_count"].clone()
        ),
        (json!(46_500), json!(186_000), json!(0))
    );
    assert_eq!(p["subscription_id"], Value::Null);
    let m = &p["members"][0];
    assert_eq!(
        (
            m["slot_no"].clone(),
            m["is_host"].clone(),
            m["display_name"].clone(),
            m["status"].clone()
        ),
        (json!(1), json!(true), json!("Raka"), json!("paid"))
    );
    assert_eq!(p["members"].as_array().unwrap().len(), 1);
    assert!(p["period"].as_str().unwrap().len() == 7);
}

#[sqlx::test]
async fn fam_001_boundaries_and_validation(db: PgPool) {
    for (price, slots) in [(1_000, 2), (10_000_000, 10)] {
        assert_eq!(
            plan(
                &db,
                "raka",
                json!({ "name": "x".repeat(40), "price": price, "total_slots": slots })
            )
            .await
            .0,
            201
        );
    }
    let (st, e) = plan(
        &db,
        "raka",
        json!({ "name": " ", "price": 999, "total_slots": 1 }),
    )
    .await;
    assert_eq!((st, e["code"].clone()), (422, json!("VALIDATION_FAILED")));
    for f in ["name", "price", "total_slots"] {
        assert!(e["fields"][f].is_string(), "{f}: {e}");
    }
    for bad in [
        json!({ "name": "A", "price": 10_000_001, "total_slots": 4 }),
        json!({ "name": "A", "price": 5000, "total_slots": 11 }),
        json!({ "name": "A", "total_slots": 4 }),
        json!({}),
    ] {
        assert_eq!(plan(&db, "raka", bad.clone()).await.0, 422, "{bad}");
    }
    let (_, list) = send(&db, Method::GET, "/v1/family-plans", Some("raka"), None).await;
    assert_eq!(
        list.as_array().unwrap().len(),
        2,
        "yang ditolak tidak membuat baris"
    );
}

#[sqlx::test]
async fn fam_001_the_host_name_follows_the_account_name(db: PgPool) {
    let (_, p) = plan(
        &db,
        "raka",
        json!({ "name": "A", "price": 50_000, "total_slots": 2 }),
    )
    .await;
    send(
        &db,
        Method::PATCH,
        "/v1/me",
        Some("raka"),
        Some(json!({ "display_name": "Raka Baru" })),
    )
    .await;
    let (_, p) = get(&db, "raka", &id(&p)).await;
    assert_eq!(p["members"][0]["display_name"], "Raka Baru");
}

#[sqlx::test]
async fn fam_002_a_linked_plan_takes_its_price_from_the_subscription(db: PgPool) {
    let sub = netflix(&db, "raka", 186_000, "monthly").await;
    let (st, p) = plan(
        &db,
        "raka",
        json!({ "name": "Netflix", "price": 5_000, "total_slots": 4, "subscription_id": sub }),
    )
    .await;
    assert_eq!(st, 201, "{p}");
    assert_eq!(
        (
            p["price"].clone(),
            p["subscription_id"].clone(),
            p["share_per_slot"].clone()
        ),
        (json!(186_000), json!(sub), json!(46_500))
    );
    // harga tidak wajib bila tertaut
    let sub2 = netflix(&db, "raka", 300_000, "yearly").await;
    let (st, p2) = plan(
        &db,
        "raka",
        json!({ "name": "Domain", "total_slots": 2, "subscription_id": sub2 }),
    )
    .await;
    assert_eq!(
        (st, p2["price"].clone()),
        (201, json!(25_000)),
        "ekuivalen bulanan tahunan"
    );
    // Radar menampilkan plan yang terhubung (SUB-032)
    let (_, list) = send(&db, Method::GET, "/v1/subscriptions", Some("raka"), None).await;
    let linked: Vec<_> = list["items"]
        .as_array()
        .unwrap()
        .iter()
        .filter(|s| !s["family_plan_id"].is_null())
        .collect();
    assert_eq!(linked.len(), 2);
}

#[sqlx::test]
async fn fam_002_link_rules_foreign_archived_taken_and_out_of_range(db: PgPool) {
    let mine = netflix(&db, "raka", 186_000, "monthly").await;
    let foreign = netflix(&db, "orang-lain", 186_000, "monthly").await;
    let ok = |s: &str| json!({ "name": "P", "total_slots": 3, "subscription_id": s });
    let (st, e) = plan(&db, "raka", ok(&foreign)).await;
    assert_eq!(
        (st, e["code"].clone()),
        (404, json!("NOT_FOUND")),
        "bukan milik host"
    );
    assert_eq!(
        plan(&db, "raka", ok(&Uuid::now_v7().to_string())).await.0,
        404
    );
    assert_eq!(plan(&db, "raka", ok(&mine)).await.0, 201);
    let (st, e) = plan(&db, "raka", ok(&mine)).await;
    assert_eq!(
        (st, e["code"].clone()),
        (409, json!("SUBSCRIPTION_ALREADY_LINKED"))
    );
    // diarsipkan → 422
    let arch = netflix(&db, "raka", 50_000, "monthly").await;
    send(
        &db,
        Method::POST,
        &format!("/v1/subscriptions/{arch}/archive"),
        Some("raka"),
        None,
    )
    .await;
    let (st, e) = plan(&db, "raka", ok(&arch)).await;
    assert_eq!(st, 422);
    assert!(e["fields"]["subscription_id"].is_string());
    // ekuivalen di luar rentang → 422 (50 juta/bulan dan Rp 6.000/tahun = Rp 500/bulan)
    for (amount, cycle) in [(50_000_000, "monthly"), (6_000, "yearly")] {
        let s = netflix(&db, "raka", amount, cycle).await;
        let (st, e) = plan(&db, "raka", ok(&s)).await;
        assert_eq!(st, 422, "{amount} {cycle}");
        assert!(e["fields"]["subscription_id"].is_string());
    }
    let (_, list) = send(&db, Method::GET, "/v1/family-plans", Some("raka"), None).await;
    assert_eq!(
        list.as_array().unwrap().len(),
        1,
        "penolakan tidak meninggalkan plan"
    );
}

#[sqlx::test]
async fn fam_002_two_plans_racing_for_one_subscription_only_one_wins(db: PgPool) {
    let sub = netflix(&db, "raka", 186_000, "monthly").await;
    let tasks: Vec<_> = (0..6)
        .map(|i| {
            let (db, sub) = (db.clone(), sub.clone());
            tokio::spawn(async move {
                plan(
                    &db,
                    "raka",
                    json!({ "name": format!("P{i}"), "total_slots": 3, "subscription_id": sub }),
                )
                .await
                .0
            })
        })
        .collect();
    let mut codes = Vec::new();
    for t in tasks {
        codes.push(t.await.unwrap());
    }
    codes.sort();
    assert_eq!(codes, [201, 409, 409, 409, 409, 409]);
}

#[sqlx::test]
async fn fam_003_changing_the_subscription_amount_or_cycle_updates_the_plan_price(db: PgPool) {
    let sub = netflix(&db, "raka", 186_000, "monthly").await;
    let (_, p) = plan(
        &db,
        "raka",
        json!({ "name": "N", "total_slots": 4, "subscription_id": sub }),
    )
    .await;
    let pid = id(&p);
    let sp = |b: Value| {
        let (db, uri) = (db.clone(), format!("/v1/subscriptions/{sub}"));
        async move { send(&db, Method::PATCH, &uri, Some("raka"), Some(b)).await }
    };
    assert_eq!(sp(json!({ "amount": 200_000 })).await.0, 200);
    assert_eq!(get(&db, "raka", &pid).await.1["price"], 200_000);
    assert_eq!(get(&db, "raka", &pid).await.1["share_per_slot"], 50_000);
    // pindah ke tahunan: 240.000 / 12 = 20.000
    assert_eq!(
        sp(json!({ "amount": 240_000, "cycle": "yearly" })).await.0,
        200
    );
    assert_eq!(get(&db, "raka", &pid).await.1["price"], 20_000);
    // perubahan lain tidak menyentuh harga
    assert_eq!(sp(json!({ "name": "Netflix 4K" })).await.0, 200);
    assert_eq!(get(&db, "raka", &pid).await.1["price"], 20_000);
}

#[sqlx::test]
async fn fam_003_a_change_that_would_leave_the_plan_range_is_refused_atomically(db: PgPool) {
    let sub = netflix(&db, "raka", 186_000, "monthly").await;
    let (_, p) = plan(
        &db,
        "raka",
        json!({ "name": "N", "total_slots": 4, "subscription_id": sub }),
    )
    .await;
    let (st, e) = send(
        &db,
        Method::PATCH,
        &format!("/v1/subscriptions/{sub}"),
        Some("raka"),
        Some(json!({ "amount": 50_000_000, "name": "Berubah" })),
    )
    .await;
    assert_eq!(st, 422);
    assert!(e["fields"]["amount"].is_string(), "{e}");
    // langganan dan plan sama-sama utuh (tidak setengah tersimpan)
    let (_, list) = send(&db, Method::GET, "/v1/subscriptions", Some("raka"), None).await;
    assert_eq!(
        (
            list["items"][0]["amount"].clone(),
            list["items"][0]["name"].clone()
        ),
        (json!(186_000), json!("Netflix"))
    );
    assert_eq!(get(&db, "raka", &id(&p)).await.1["price"], 186_000);
    // setelah tautan dilepas, langganan bebas diubah
    assert_eq!(
        patch(&db, "raka", &id(&p), json!({ "subscription_id": null }))
            .await
            .0,
        200
    );
    assert_eq!(
        send(
            &db,
            Method::PATCH,
            &format!("/v1/subscriptions/{sub}"),
            Some("raka"),
            Some(json!({ "amount": 50_000_000 }))
        )
        .await
        .0,
        200
    );
    assert_eq!(
        get(&db, "raka", &id(&p)).await.1["price"],
        186_000,
        "plan tidak lagi mengikuti"
    );
}

#[sqlx::test]
async fn fam_003_subscription_edits_and_plan_edits_in_parallel_do_not_deadlock(db: PgPool) {
    let sub = netflix(&db, "raka", 100_000, "monthly").await;
    let (_, p) = plan(
        &db,
        "raka",
        json!({ "name": "N", "total_slots": 4, "subscription_id": sub }),
    )
    .await;
    let pid = id(&p);
    let mut tasks = Vec::new();
    for i in 0..10 {
        let (d, s, pid) = (db.clone(), sub.clone(), pid.clone());
        tasks.push(tokio::spawn(async move {
            if i % 2 == 0 {
                send(
                    &d,
                    Method::PATCH,
                    &format!("/v1/subscriptions/{s}"),
                    Some("raka"),
                    Some(json!({ "amount": 100_000 + i * 1_000 })),
                )
                .await
                .0
            } else {
                patch(
                    &d,
                    "raka",
                    &pid,
                    json!({ "subscription_id": s, "name": format!("N{i}") }),
                )
                .await
                .0
            }
        }));
    }
    for t in tasks {
        assert_eq!(t.await.unwrap(), 200);
    }
    // harga plan akhirnya sama dengan nominal langganan
    let (_, list) = send(&db, Method::GET, "/v1/subscriptions", Some("raka"), None).await;
    assert_eq!(
        get(&db, "raka", &pid).await.1["price"],
        list["items"][0]["amount"]
    );
}

#[sqlx::test]
async fn fam_002_archiving_the_subscription_detaches_the_plan_but_keeps_it(db: PgPool) {
    let sub = netflix(&db, "raka", 186_000, "monthly").await;
    let (_, p) = plan(
        &db,
        "raka",
        json!({ "name": "N", "total_slots": 4, "subscription_id": sub }),
    )
    .await;
    send(
        &db,
        Method::POST,
        &format!("/v1/subscriptions/{sub}/archive"),
        Some("raka"),
        None,
    )
    .await;
    let (st, p) = get(&db, "raka", &id(&p)).await;
    assert_eq!(
        (st, p["subscription_id"].clone(), p["price"].clone()),
        (200, Value::Null, json!(186_000))
    );
}

#[sqlx::test]
async fn fam_002_the_automatic_archive_after_the_due_date_also_detaches(db: PgPool) {
    let body = json!({ "name": "Sekali", "amount": 60_000, "cycle": "monthly", "next_due_date": date_in(2), "accent": "red", "auto_renew": false });
    let (_, s) = send(
        &db,
        Method::POST,
        "/v1/subscriptions",
        Some("raka"),
        Some(body),
    )
    .await;
    let sub = id(&s);
    let (_, p) = plan(
        &db,
        "raka",
        json!({ "name": "N", "total_slots": 2, "subscription_id": sub }),
    )
    .await;
    run_once_at(&db, Utc::now() + Duration::days(5))
        .await
        .unwrap();
    let (_, p) = get(&db, "raka", &id(&p)).await;
    assert_eq!(
        (p["subscription_id"].clone(), p["price"].clone()),
        (Value::Null, json!(60_000))
    );
}

#[sqlx::test]
async fn fam_005_slots_cannot_drop_below_the_filled_count(db: PgPool) {
    let (_, p) = plan(
        &db,
        "raka",
        json!({ "name": "S", "price": 86_900, "total_slots": 6 }),
    )
    .await;
    let pid = id(&p);
    for (slot, name) in [(2, "A"), (3, "B"), (4, "C")] {
        add_member(&db, &pid, slot, name).await;
    }
    let (st, e) = patch(&db, "raka", &pid, json!({ "total_slots": 3 })).await;
    assert_eq!((st, e["code"].clone()), (409, json!("SLOTS_IN_USE")));
    assert_eq!(
        get(&db, "raka", &pid).await.1["total_slots"],
        6,
        "tidak berubah"
    );
    // tepat sama dengan terisi boleh; ke atas boleh
    let (st, p) = patch(&db, "raka", &pid, json!({ "total_slots": 4 })).await;
    assert_eq!(
        (
            st,
            p["filled_slots"].clone(),
            p["share_per_slot"].clone(),
            p["host_net_cost"].clone()
        ),
        (200, json!(4), json!(21_800), json!(86_900 - 21_800 * 3))
    );
    assert_eq!(
        patch(&db, "raka", &pid, json!({ "total_slots": 10 }))
            .await
            .0,
        200
    );
    for bad in [1, 11, 0] {
        assert_eq!(
            patch(&db, "raka", &pid, json!({ "total_slots": bad }))
                .await
                .0,
            422,
            "{bad}"
        );
    }
}

#[sqlx::test]
async fn fam_002_patch_link_relink_unlink_and_price_rules(db: PgPool) {
    let a = netflix(&db, "raka", 100_000, "monthly").await;
    let b = netflix(&db, "raka", 200_000, "monthly").await;
    let (_, p) = plan(
        &db,
        "raka",
        json!({ "name": "P", "price": 80_000, "total_slots": 4 }),
    )
    .await;
    let pid = id(&p);
    // harga bebas selagi tidak tertaut
    assert_eq!(
        patch(
            &db,
            "raka",
            &pid,
            json!({ "price": 90_000, "name": "Baru" })
        )
        .await
        .1["price"],
        90_000
    );
    // tautkan → harga mengikuti langganan
    let (st, p) = patch(&db, "raka", &pid, json!({ "subscription_id": a })).await;
    assert_eq!((st, p["price"].clone()), (200, json!(100_000)));
    // selagi tertaut, harga kiriman diabaikan
    assert_eq!(
        patch(&db, "raka", &pid, json!({ "price": 1_234 })).await.1["price"],
        100_000
    );
    // menautkan ulang ke langganan yang sama idempoten; ke langganan lain mengganti harga
    assert_eq!(
        patch(&db, "raka", &pid, json!({ "subscription_id": a }))
            .await
            .0,
        200
    );
    assert_eq!(
        patch(&db, "raka", &pid, json!({ "subscription_id": b }))
            .await
            .1["price"],
        200_000
    );
    // langganan yang sudah dipakai plan lain → 409
    let (_, other) = plan(
        &db,
        "raka",
        json!({ "name": "Q", "price": 50_000, "total_slots": 2 }),
    )
    .await;
    let (st, e) = patch(&db, "raka", &id(&other), json!({ "subscription_id": b })).await;
    assert_eq!(
        (st, e["code"].clone()),
        (409, json!("SUBSCRIPTION_ALREADY_LINKED"))
    );
    // lepas: harga tetap, lalu bebas diubah
    let (_, p) = patch(&db, "raka", &pid, json!({ "subscription_id": null })).await;
    assert_eq!(
        (p["subscription_id"].clone(), p["price"].clone()),
        (Value::Null, json!(200_000))
    );
    assert_eq!(
        patch(&db, "raka", &pid, json!({ "price": 70_000 })).await.1["price"],
        70_000
    );
    // dilepas dan harga diubah dalam satu permintaan
    patch(&db, "raka", &pid, json!({ "subscription_id": a })).await;
    let (_, p) = patch(
        &db,
        "raka",
        &pid,
        json!({ "subscription_id": null, "price": 33_000 }),
    )
    .await;
    assert_eq!(p["price"], 33_000);
    // bekas tautan boleh dipakai plan lain
    assert_eq!(
        patch(&db, "raka", &id(&other), json!({ "subscription_id": a }))
            .await
            .0,
        200
    );
    // bukan milik host / tidak ada → 404; validasi → 422
    let foreign = netflix(&db, "orang-lain", 100_000, "monthly").await;
    assert_eq!(
        patch(&db, "raka", &pid, json!({ "subscription_id": foreign }))
            .await
            .0,
        404
    );
    assert_eq!(patch(&db, "raka", &pid, json!({ "name": "" })).await.0, 422);
    assert_eq!(
        patch(&db, "raka", &pid, json!({})).await.0,
        200,
        "patch kosong tidak mengubah"
    );
}

#[sqlx::test]
async fn fam_007_deleting_a_plan_removes_members_and_statuses_but_not_the_subscription(db: PgPool) {
    let sub = netflix(&db, "raka", 186_000, "monthly").await;
    let (_, p) = plan(
        &db,
        "raka",
        json!({ "name": "N", "total_slots": 4, "subscription_id": sub }),
    )
    .await;
    let pid = id(&p);
    let m = add_member(&db, &pid, 2, "Dewi").await;
    sqlx::query("INSERT INTO family_plan_payments (member_id, period, status) VALUES ($1, '2026-12', 'paid')").bind(m).execute(&db).await.unwrap();
    let del = |u: &'static str| {
        let (db, uri) = (db.clone(), format!("/v1/family-plans/{pid}"));
        async move { send(&db, Method::DELETE, &uri, Some(u), None).await }
    };
    assert_eq!(del("orang-lain").await.0, 404, "milik host lain");
    assert_eq!(
        get(&db, "raka", &pid).await.0,
        200,
        "tidak terhapus oleh orang lain"
    );
    assert_eq!(del("raka").await.0, 204);
    assert_eq!(del("raka").await.0, 404);
    let counts: [i64; 3] = [
        sqlx::query_scalar("SELECT count(*) FROM family_plan_members")
            .fetch_one(&db)
            .await
            .unwrap(),
        sqlx::query_scalar("SELECT count(*) FROM family_plan_payments")
            .fetch_one(&db)
            .await
            .unwrap(),
        sqlx::query_scalar("SELECT count(*) FROM family_plans")
            .fetch_one(&db)
            .await
            .unwrap(),
    ];
    assert_eq!(counts, [0, 0, 0]);
    let (_, list) = send(&db, Method::GET, "/v1/subscriptions", Some("raka"), None).await;
    assert_eq!(
        list["items"].as_array().unwrap().len(),
        1,
        "langganan tetap ada"
    );
    assert_eq!(list["items"][0]["family_plan_id"], Value::Null);
}

#[sqlx::test]
async fn fam_020_024_status_is_read_for_the_current_period_only(db: PgPool) {
    let (_, p) = plan(
        &db,
        "raka",
        json!({ "name": "S", "price": 86_900, "total_slots": 6 }),
    )
    .await;
    let pid = id(&p);
    let period = p["period"].as_str().unwrap().to_string();
    let paid = add_member(&db, &pid, 2, "Lunas").await;
    let old = add_member(&db, &pid, 3, "Bulan lalu").await;
    add_member(&db, &pid, 4, "Belum").await;
    for (m, per) in [(paid, period.as_str()), (old, "2020-01")] {
        sqlx::query(
            "INSERT INTO family_plan_payments (member_id, period, status) VALUES ($1, $2, 'paid')",
        )
        .bind(m)
        .bind(per)
        .execute(&db)
        .await
        .unwrap();
    }
    let (_, p) = get(&db, "raka", &pid).await;
    let status: Vec<_> = p["members"]
        .as_array()
        .unwrap()
        .iter()
        .map(|m| {
            (
                m["display_name"].as_str().unwrap().to_string(),
                m["status"].as_str().unwrap().to_string(),
            )
        })
        .collect();
    assert_eq!(
        status[1..],
        [
            ("Lunas".to_string(), "paid".to_string()),
            ("Bulan lalu".to_string(), "unpaid".to_string()),
            ("Belum".to_string(), "unpaid".to_string())
        ]
    );
    assert_eq!(status[0].1, "paid", "host selalu paid");
    assert_eq!(
        (
            p["unpaid_count"].clone(),
            p["filled_slots"].clone(),
            p["host_net_cost"].clone()
        ),
        (json!(2), json!(4), json!(86_900 - 14_500 * 3))
    );
    // host_net 43.400
    assert_eq!(p["host_net_cost"], 43_400);
}

#[sqlx::test]
async fn fam_012_list_returns_only_my_plans_in_creation_order(db: PgPool) {
    plan(
        &db,
        "raka",
        json!({ "name": "A", "price": 50_000, "total_slots": 2 }),
    )
    .await;
    plan(
        &db,
        "raka",
        json!({ "name": "B", "price": 60_000, "total_slots": 3 }),
    )
    .await;
    plan(
        &db,
        "nadia",
        json!({ "name": "C", "price": 70_000, "total_slots": 4 }),
    )
    .await;
    let names = |l: &Value| {
        l.as_array()
            .unwrap()
            .iter()
            .map(|p| p["name"].as_str().unwrap().to_string())
            .collect::<Vec<_>>()
    };
    let (_, l) = send(&db, Method::GET, "/v1/family-plans", Some("raka"), None).await;
    assert_eq!(names(&l), ["A", "B"]);
    let (_, l) = send(&db, Method::GET, "/v1/family-plans", Some("nadia"), None).await;
    assert_eq!(names(&l), ["C"]);
    assert_eq!(
        send(&db, Method::GET, "/v1/family-plans", None, None)
            .await
            .0,
        401
    );
}
