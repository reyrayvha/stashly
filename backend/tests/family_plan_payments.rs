//! FAM-020..024: status bayar anggota untuk periode berjalan.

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

fn period(p: &Value) -> String {
    p["period"].as_str().unwrap().to_string()
}

async fn put(
    db: &PgPool,
    uid: &str,
    plan: &str,
    member: &str,
    per: &str,
    body: Value,
) -> (u16, Value) {
    send(
        db,
        Method::PUT,
        &format!("/v1/family-plans/{plan}/members/{member}/payments/{per}"),
        Some(uid),
        Some(body),
    )
    .await
}

fn statuses(p: &Value) -> Vec<String> {
    p["members"]
        .as_array()
        .unwrap()
        .iter()
        .map(|m| m["status"].as_str().unwrap().to_string())
        .collect()
}

async fn setup(db: &PgPool) -> (String, String, String, String) {
    let pid = mk_plan(db, "raka", 5).await;
    add(db, "raka", &pid, "Dewi").await;
    let (_, p) = add(db, "raka", &pid, "Budi").await;
    let (dewi, budi, host) = (
        member_id(&p, "Dewi"),
        member_id(&p, "Budi"),
        p["members"][0]["id"].as_str().unwrap().to_string(),
    );
    (pid, dewi, budi, host)
}

#[sqlx::test]
async fn fam_021_marking_paid_and_back_is_idempotent_and_updates_the_counts(db: PgPool) {
    let (pid, dewi, _, _) = setup(&db).await;
    let p = get(&db, "raka", &pid).await;
    assert_eq!(
        (p["unpaid_count"].clone(), statuses(&p)),
        (
            json!(2),
            vec!["paid".to_string(), "unpaid".into(), "unpaid".into()]
        )
    );
    let per = period(&p);
    let (st, p) = put(&db, "raka", &pid, &dewi, &per, json!({ "status": "paid" })).await;
    assert_eq!(st, 200, "{p}");
    assert_eq!(
        (p["unpaid_count"].clone(), statuses(&p)),
        (
            json!(1),
            vec!["paid".to_string(), "paid".into(), "unpaid".into()]
        )
    );
    // idempoten: mengirim status yang sama lagi tidak mengubah apa pun
    let (st, p) = put(&db, "raka", &pid, &dewi, &per, json!({ "status": "paid" })).await;
    assert_eq!((st, p["unpaid_count"].clone()), (200, json!(1)));
    let (_, p) = put(
        &db,
        "raka",
        &pid,
        &dewi,
        &per,
        json!({ "status": "unpaid" }),
    )
    .await;
    assert_eq!(
        (p["unpaid_count"].clone(), statuses(&p)[1].clone()),
        (json!(2), "unpaid".to_string())
    );
    // iuran dan beban host tidak bergantung pada status bayar
    assert_eq!(
        (p["share_per_slot"].clone(), p["host_net_cost"].clone()),
        (json!(37_200), json!(186_000 - 37_200 * 2))
    );
    let rows: i64 = sqlx::query_scalar("SELECT count(*) FROM family_plan_payments")
        .fetch_one(&db)
        .await
        .unwrap();
    assert_eq!(rows, 1, "satu baris per anggota per periode");
    // daftar plan menampilkan hitungan yang sama
    let (_, l) = send(&db, Method::GET, "/v1/family-plans", Some("raka"), None).await;
    assert_eq!(l[0]["unpaid_count"], 2);
}

#[sqlx::test]
async fn fam_022_the_host_is_always_paid_and_cannot_be_changed(db: PgPool) {
    let (pid, _, _, host) = setup(&db).await;
    let per = period(&get(&db, "raka", &pid).await);
    for s in ["unpaid", "paid"] {
        let (st, e) = put(&db, "raka", &pid, &host, &per, json!({ "status": s })).await;
        assert_eq!(
            (st, e["code"].clone()),
            (409, json!("HOST_ALWAYS_PAID")),
            "{s}"
        );
    }
    let rows: i64 = sqlx::query_scalar("SELECT count(*) FROM family_plan_payments")
        .fetch_one(&db)
        .await
        .unwrap();
    assert_eq!(rows, 0);
    assert_eq!(statuses(&get(&db, "raka", &pid).await)[0], "paid");
}

#[sqlx::test]
async fn fam_021_only_the_current_period_can_be_changed(db: PgPool) {
    let (pid, dewi, _, _) = setup(&db).await;
    let per = period(&get(&db, "raka", &pid).await);
    let (y, m): (i32, u32) = (per[..4].parse().unwrap(), per[5..].parse().unwrap());
    let (py, pm) = if m == 1 { (y - 1, 12) } else { (y, m - 1) };
    let (ny, nm) = if m == 12 { (y + 1, 1) } else { (y, m + 1) };
    for bad in [
        format!("{py}-{pm:02}"),
        format!("{ny}-{nm:02}"),
        "2026-13".into(),
        "2026-00".into(),
        "202612".into(),
        "abc".into(),
    ] {
        let (st, e) = put(&db, "raka", &pid, &dewi, &bad, json!({ "status": "paid" })).await;
        assert_eq!(
            (st, e["code"].clone()),
            (422, json!("VALIDATION_FAILED")),
            "{bad}"
        );
        assert!(e["fields"]["period"].is_string(), "{bad}: {e}");
    }
    let rows: i64 = sqlx::query_scalar("SELECT count(*) FROM family_plan_payments")
        .fetch_one(&db)
        .await
        .unwrap();
    assert_eq!(rows, 0, "yang ditolak tidak menulis");
}

#[sqlx::test]
async fn fam_021_the_status_must_be_paid_or_unpaid(db: PgPool) {
    let (pid, dewi, _, _) = setup(&db).await;
    let per = period(&get(&db, "raka", &pid).await);
    for bad in [
        json!({}),
        json!({ "status": "lunas" }),
        json!({ "status": "PAID" }),
        json!({ "status": null }),
        json!({ "status": "" }),
    ] {
        let (st, e) = put(&db, "raka", &pid, &dewi, &per, bad.clone()).await;
        assert_eq!(st, 422, "{bad}");
        assert!(e["fields"]["status"].is_string(), "{bad}: {e}");
    }
    assert_eq!(get(&db, "raka", &pid).await["unpaid_count"], 2);
}

#[sqlx::test]
async fn fam_023_an_old_period_stays_stored_and_the_new_one_starts_unpaid(db: PgPool) {
    let (pid, dewi, _, _) = setup(&db).await;
    let per = period(&get(&db, "raka", &pid).await);
    put(&db, "raka", &pid, &dewi, &per, json!({ "status": "paid" })).await;
    // Mensimulasikan bulan berganti: baris dipindah ke periode lama, periode berjalan kosong lagi.
    sqlx::query("UPDATE family_plan_payments SET period = '2020-01'")
        .execute(&db)
        .await
        .unwrap();
    let p = get(&db, "raka", &pid).await;
    assert_eq!(
        (p["unpaid_count"].clone(), statuses(&p)[1].clone()),
        (json!(2), "unpaid".to_string())
    );
    let old: String =
        sqlx::query_scalar("SELECT status FROM family_plan_payments WHERE period = '2020-01'")
            .fetch_one(&db)
            .await
            .unwrap();
    assert_eq!(old, "paid", "data periode lama tidak hilang");
    // menandai periode berjalan tidak menyentuh periode lama
    put(&db, "raka", &pid, &dewi, &per, json!({ "status": "paid" })).await;
    let n: i64 = sqlx::query_scalar("SELECT count(*) FROM family_plan_payments")
        .fetch_one(&db)
        .await
        .unwrap();
    assert_eq!(n, 2);
}

#[sqlx::test]
async fn fam_024_a_refilled_slot_starts_unpaid_and_the_old_history_is_gone(db: PgPool) {
    let (pid, dewi, _, _) = setup(&db).await;
    let per = period(&get(&db, "raka", &pid).await);
    put(&db, "raka", &pid, &dewi, &per, json!({ "status": "paid" })).await;
    assert_eq!(remove(&db, "raka", &pid, &dewi).await.0, 204);
    let (_, p) = add(&db, "raka", &pid, "Pengganti").await;
    assert_eq!(
        slots(&p)[1],
        (2, "Pengganti".to_string()),
        "slot yang sama dipakai lagi"
    );
    assert_eq!(
        (p["unpaid_count"].clone(), statuses(&p)[1].clone()),
        (json!(2), "unpaid".to_string())
    );
}

#[sqlx::test]
async fn fam_021_other_hosts_plans_and_members_are_404(db: PgPool) {
    let (pid, dewi, _, _) = setup(&db).await;
    let other = mk_plan(&db, "nadia", 4).await;
    let (_, q) = add(&db, "nadia", &other, "Eko").await;
    let eko = member_id(&q, "Eko");
    let per = period(&get(&db, "raka", &pid).await);
    let ok = json!({ "status": "paid" });
    assert_eq!(
        put(&db, "nadia", &pid, &dewi, &per, ok.clone()).await.0,
        404,
        "plan orang lain"
    );
    assert_eq!(
        put(&db, "raka", &pid, &eko, &per, ok.clone()).await.0,
        404,
        "anggota plan lain"
    );
    assert_eq!(
        put(
            &db,
            "raka",
            &Uuid::now_v7().to_string(),
            &dewi,
            &per,
            ok.clone()
        )
        .await
        .0,
        404
    );
    assert_eq!(
        put(&db, "raka", &pid, "bukan-uuid", &per, ok.clone())
            .await
            .0,
        404
    );
    // 404 didahulukan atas 422: tidak membocorkan keberadaan lewat validasi
    assert_eq!(
        put(&db, "nadia", &pid, &dewi, "2020-01", json!({})).await.0,
        404
    );
    let (st, _) = send(
        &db,
        Method::PUT,
        &format!("/v1/family-plans/{pid}/members/{dewi}/payments/{per}"),
        None,
        Some(ok),
    )
    .await;
    assert_eq!(st, 401);
    assert_eq!(get(&db, "raka", &pid).await["unpaid_count"], 2);
}

#[sqlx::test]
async fn fam_021_parallel_taps_on_one_member_all_succeed_and_leave_one_row(db: PgPool) {
    let (pid, dewi, _, _) = setup(&db).await;
    let per = period(&get(&db, "raka", &pid).await);
    let tasks: Vec<_> = (0..10)
        .map(|i| {
            let (db, pid, dewi, per) = (db.clone(), pid.clone(), dewi.clone(), per.clone());
            tokio::spawn(async move {
                put(
                    &db,
                    "raka",
                    &pid,
                    &dewi,
                    &per,
                    json!({ "status": if i % 2 == 0 { "paid" } else { "unpaid" } }),
                )
                .await
                .0
            })
        })
        .collect();
    for t in tasks {
        assert_eq!(t.await.unwrap(), 200);
    }
    let n: i64 = sqlx::query_scalar("SELECT count(*) FROM family_plan_payments")
        .fetch_one(&db)
        .await
        .unwrap();
    assert_eq!(n, 1);
    let p = get(&db, "raka", &pid).await;
    assert_eq!(
        p["unpaid_count"].as_i64().unwrap(),
        2 - (statuses(&p)[1] == "paid") as i64
    );
}
