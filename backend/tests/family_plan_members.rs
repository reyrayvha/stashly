//! FAM-004..006: mengisi, mengganti nama, dan mengosongkan slot anggota.

mod common;

use axum::{
    body::Body,
    http::{Method, Request, header},
};
use common::*;
use http_body_util::BodyExt;
use serde_json::{Value, json};
use sqlx::PgPool;
use stashly_api::app;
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

async fn mk_plan(db: &PgPool, uid: &str, slots: i64) -> String {
    let (st, p) = send(
        db,
        Method::POST,
        "/v1/family-plans",
        Some(uid),
        Some(json!({ "name": "Netflix", "price": 186_000, "total_slots": slots })),
    )
    .await;
    assert_eq!(st, 201, "{p}");
    p["id"].as_str().unwrap().to_string()
}

async fn add(db: &PgPool, uid: &str, plan: &str, name: &str) -> (u16, Value) {
    send(
        db,
        Method::POST,
        &format!("/v1/family-plans/{plan}/members"),
        Some(uid),
        Some(json!({ "display_name": name })),
    )
    .await
}

async fn rename(db: &PgPool, uid: &str, plan: &str, member: &str, name: &str) -> (u16, Value) {
    send(
        db,
        Method::PATCH,
        &format!("/v1/family-plans/{plan}/members/{member}"),
        Some(uid),
        Some(json!({ "display_name": name })),
    )
    .await
}

async fn remove(db: &PgPool, uid: &str, plan: &str, member: &str) -> (u16, Value) {
    send(
        db,
        Method::DELETE,
        &format!("/v1/family-plans/{plan}/members/{member}"),
        Some(uid),
        None,
    )
    .await
}

async fn get(db: &PgPool, uid: &str, plan: &str) -> Value {
    send(
        db,
        Method::GET,
        &format!("/v1/family-plans/{plan}"),
        Some(uid),
        None,
    )
    .await
    .1
}

fn slots(p: &Value) -> Vec<(i64, String)> {
    p["members"]
        .as_array()
        .unwrap()
        .iter()
        .map(|m| {
            (
                m["slot_no"].as_i64().unwrap(),
                m["display_name"].as_str().unwrap().to_string(),
            )
        })
        .collect()
}

fn member_id(p: &Value, name: &str) -> String {
    p["members"]
        .as_array()
        .unwrap()
        .iter()
        .find(|m| m["display_name"] == name)
        .unwrap()["id"]
        .as_str()
        .unwrap()
        .to_string()
}

#[sqlx::test]
async fn fam_004_a_new_member_takes_the_smallest_free_slot_unpaid(db: PgPool) {
    let pid = mk_plan(&db, "raka", 4).await;
    let (st, p) = add(&db, "raka", &pid, "  Dewi ").await;
    assert_eq!(st, 201, "{p}");
    let (st, p) = add(&db, "raka", &pid, "Budi").await;
    assert_eq!(st, 201);
    assert_eq!(
        slots(&p)[1..],
        [(2, "Dewi".to_string()), (3, "Budi".to_string())]
    );
    assert_eq!(
        (
            p["filled_slots"].clone(),
            p["unpaid_count"].clone(),
            p["share_per_slot"].clone(),
            p["host_net_cost"].clone()
        ),
        (
            json!(3),
            json!(2),
            json!(46_500),
            json!(186_000 - 46_500 * 2)
        )
    );
    let dewi = p["members"]
        .as_array()
        .unwrap()
        .iter()
        .find(|m| m["display_name"] == "Dewi")
        .unwrap();
    assert_eq!(
        (dewi["is_host"].clone(), dewi["status"].clone()),
        (json!(false), json!("unpaid"))
    );
}

#[sqlx::test]
async fn fam_004_a_vacated_slot_is_reused_before_a_higher_one(db: PgPool) {
    let pid = mk_plan(&db, "raka", 5).await;
    for n in ["A", "B", "C"] {
        add(&db, "raka", &pid, n).await;
    }
    let p = get(&db, "raka", &pid).await;
    assert_eq!(remove(&db, "raka", &pid, &member_id(&p, "B")).await.0, 204);
    let (_, p) = add(&db, "raka", &pid, "Baru").await;
    assert_eq!(
        slots(&p)[1..],
        [
            (2, "A".to_string()),
            (3, "Baru".to_string()),
            (4, "C".to_string())
        ]
    );
}

#[sqlx::test]
async fn fam_005_a_full_plan_refuses_with_plan_full_and_changes_nothing(db: PgPool) {
    let pid = mk_plan(&db, "raka", 3).await;
    assert_eq!(add(&db, "raka", &pid, "A").await.0, 201);
    assert_eq!(add(&db, "raka", &pid, "B").await.0, 201);
    let (st, e) = add(&db, "raka", &pid, "C").await;
    assert_eq!((st, e["code"].clone()), (409, json!("PLAN_FULL")));
    assert_eq!(get(&db, "raka", &pid).await["filled_slots"], 3);
    // menambah slot membuka tempat; mengosongkan juga
    send(
        &db,
        Method::PATCH,
        &format!("/v1/family-plans/{pid}"),
        Some("raka"),
        Some(json!({ "total_slots": 4 })),
    )
    .await;
    assert_eq!(add(&db, "raka", &pid, "C").await.0, 201);
}

#[sqlx::test]
async fn fam_005_parallel_fills_never_exceed_the_slots_or_share_a_slot(db: PgPool) {
    let pid = mk_plan(&db, "raka", 6).await;
    let tasks: Vec<_> = (0..12)
        .map(|i| {
            let (db, pid) = (db.clone(), pid.clone());
            tokio::spawn(async move { add(&db, "raka", &pid, &format!("M{i}")).await.0 })
        })
        .collect();
    let mut codes = Vec::new();
    for t in tasks {
        codes.push(t.await.unwrap());
    }
    codes.sort();
    assert_eq!(
        codes.iter().filter(|c| **c == 201).count(),
        5,
        "slot 1 sudah host"
    );
    assert_eq!(codes.iter().filter(|c| **c == 409).count(), 7);
    let p = get(&db, "raka", &pid).await;
    let numbers: Vec<i64> = slots(&p).iter().map(|s| s.0).collect();
    assert_eq!(numbers, [1, 2, 3, 4, 5, 6]);
}

#[sqlx::test]
async fn fam_004_name_rules(db: PgPool) {
    let pid = mk_plan(&db, "raka", 4).await;
    assert_eq!(add(&db, "raka", &pid, &"x".repeat(24)).await.0, 201);
    for bad in ["", "   ", &"x".repeat(25)] {
        let (st, e) = add(&db, "raka", &pid, bad).await;
        assert_eq!(
            (st, e["code"].clone()),
            (422, json!("VALIDATION_FAILED")),
            "{bad:?}"
        );
        assert!(e["fields"]["display_name"].is_string());
    }
    let (st, _) = send(
        &db,
        Method::POST,
        &format!("/v1/family-plans/{pid}/members"),
        Some("raka"),
        Some(json!({})),
    )
    .await;
    assert_eq!(st, 422);
    assert_eq!(
        get(&db, "raka", &pid).await["filled_slots"],
        2,
        "yang ditolak tidak mengisi slot"
    );
}

#[sqlx::test]
async fn fam_006_rename_a_member(db: PgPool) {
    let pid = mk_plan(&db, "raka", 4).await;
    let (_, p) = add(&db, "raka", &pid, "Dewi").await;
    let mid = member_id(&p, "Dewi");
    let (st, p) = rename(&db, "raka", &pid, &mid, "  Dewi Putri ").await;
    assert_eq!(st, 200, "{p}");
    assert_eq!(slots(&p)[1], (2, "Dewi Putri".to_string()));
    let (st, e) = rename(&db, "raka", &pid, &mid, "").await;
    assert_eq!((st, e["code"].clone()), (422, json!("VALIDATION_FAILED")));
    assert_eq!(slots(&get(&db, "raka", &pid).await)[1].1, "Dewi Putri");
}

#[sqlx::test]
async fn fam_006_the_host_slot_cannot_be_renamed_or_vacated(db: PgPool) {
    let pid = mk_plan(&db, "raka", 4).await;
    let p = get(&db, "raka", &pid).await;
    let host = p["members"][0]["id"].as_str().unwrap().to_string();
    let (st, e) = rename(&db, "raka", &pid, &host, "Lain").await;
    assert_eq!((st, e["code"].clone()), (422, json!("VALIDATION_FAILED")));
    assert!(e["fields"]["display_name"].is_string());
    let (st, e) = remove(&db, "raka", &pid, &host).await;
    assert_eq!((st, e["code"].clone()), (409, json!("HOST_SLOT")));
    assert_eq!(get(&db, "raka", &pid).await["filled_slots"], 1);
}

#[sqlx::test]
async fn fam_006_vacating_a_slot_deletes_the_members_payment_history(db: PgPool) {
    let pid = mk_plan(&db, "raka", 4).await;
    let (_, p) = add(&db, "raka", &pid, "Dewi").await;
    let (_, p2) = add(&db, "raka", &pid, "Budi").await;
    let _ = p2;
    let mid: Uuid = member_id(&p, "Dewi").parse().unwrap();
    for period in ["2026-10", "2026-11", "2026-12"] {
        sqlx::query(
            "INSERT INTO family_plan_payments (member_id, period, status) VALUES ($1, $2, 'paid')",
        )
        .bind(mid)
        .bind(period)
        .execute(&db)
        .await
        .unwrap();
    }
    let budi: Uuid = member_id(&get(&db, "raka", &pid).await, "Budi")
        .parse()
        .unwrap();
    sqlx::query("INSERT INTO family_plan_payments (member_id, period, status) VALUES ($1, '2026-12', 'paid')").bind(budi).execute(&db).await.unwrap();
    assert_eq!(remove(&db, "raka", &pid, &mid.to_string()).await.0, 204);
    let left: Vec<(Uuid,)> = sqlx::query_as("SELECT member_id FROM family_plan_payments")
        .fetch_all(&db)
        .await
        .unwrap();
    assert_eq!(
        left,
        [(budi,)],
        "hanya riwayat anggota yang dihapus yang ikut hilang"
    );
    let p = get(&db, "raka", &pid).await;
    assert_eq!(slots(&p).len(), 2);
    assert_eq!(
        remove(&db, "raka", &pid, &mid.to_string()).await.0,
        404,
        "sudah kosong"
    );
}

#[sqlx::test]
async fn fam_004_006_other_hosts_and_other_plans_are_404(db: PgPool) {
    let mine = mk_plan(&db, "raka", 4).await;
    let other = mk_plan(&db, "nadia", 4).await;
    let (_, p) = add(&db, "raka", &mine, "Dewi").await;
    let (_, q) = add(&db, "nadia", &other, "Eko").await;
    let (dewi, eko) = (member_id(&p, "Dewi"), member_id(&q, "Eko"));
    // plan orang lain
    assert_eq!(add(&db, "nadia", &mine, "X").await.0, 404);
    assert_eq!(rename(&db, "nadia", &mine, &dewi, "X").await.0, 404);
    assert_eq!(remove(&db, "nadia", &mine, &dewi).await.0, 404);
    // anggota milik plan lain lewat plan sendiri
    assert_eq!(rename(&db, "raka", &mine, &eko, "X").await.0, 404);
    assert_eq!(remove(&db, "raka", &mine, &eko).await.0, 404);
    assert_eq!(
        add(&db, "raka", &Uuid::now_v7().to_string(), "X").await.0,
        404
    );
    assert_eq!(remove(&db, "raka", &mine, "bukan-uuid").await.0, 404);
    // tidak ada yang berubah
    assert_eq!(
        slots(&get(&db, "raka", &mine).await)[1],
        (2, "Dewi".to_string())
    );
    assert_eq!(
        slots(&get(&db, "nadia", &other).await)[1],
        (2, "Eko".to_string())
    );
    // tanpa token
    let (st, _) = send(
        &db,
        Method::POST,
        &format!("/v1/family-plans/{mine}/members"),
        None,
        Some(json!({ "display_name": "X" })),
    )
    .await;
    assert_eq!(st, 401);
}

#[sqlx::test]
async fn fam_005_slots_in_use_also_counts_the_highest_occupied_slot_number(db: PgPool) {
    // Slot 2 dikosongkan, slot 5 tetap terisi: jumlah terisi 3 tetapi nomor tertinggi 5.
    let pid = mk_plan(&db, "raka", 6).await;
    for n in ["A", "B", "C", "D"] {
        add(&db, "raka", &pid, n).await;
    }
    let p = get(&db, "raka", &pid).await;
    remove(&db, "raka", &pid, &member_id(&p, "A")).await;
    let shrink = |n: i64| {
        let (db, uri) = (db.clone(), format!("/v1/family-plans/{pid}"));
        async move {
            send(
                &db,
                Method::PATCH,
                &uri,
                Some("raka"),
                Some(json!({ "total_slots": n })),
            )
            .await
        }
    };
    let (st, e) = shrink(3).await;
    assert_eq!(
        (st, e["code"].clone()),
        (409, json!("SLOTS_IN_USE")),
        "slot 5 terisi, jadi tidak boleh jadi 3 slot"
    );
    assert_eq!(shrink(5).await.0, 200);
    assert_eq!(get(&db, "raka", &pid).await["total_slots"], 5);
}
