//! GOAL-010 (setoran), GOAL-011 (penarikan), GOAL-012 (reversal), GOAL-013 (riwayat dengan cursor), dan AUTH-031 untuk endpoint entri.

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
use stashly_api::{app, time::today_in};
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
    let today = today_in(stashly_api::time::DEFAULT_TZ, Utc::now());
    (today + Duration::days(days)).to_string()
}

async fn new_goal(db: &PgPool, uid: &str, amount: i64) -> String {
    let body = json!({
        "name": "Laptop", "target_amount": amount, "target_date": date_in(99),
        "accent": "red", "shape": "circle",
    });
    let (status, g) = send(db, Method::POST, "/v1/goals", Some(uid), Some(body)).await;
    assert_eq!(status, 201, "{g}");
    g["id"].as_str().unwrap().to_string()
}

async fn entry(db: &PgPool, uid: &str, goal: &str, kind: &str, amount: i64) -> (u16, Value) {
    let body = json!({ "kind": kind, "amount": amount });
    send(
        db,
        Method::POST,
        &format!("/v1/goals/{goal}/entries"),
        Some(uid),
        Some(body),
    )
    .await
}

async fn rows(db: &PgPool, goal: &str) -> Vec<(String, i64, Option<Uuid>)> {
    sqlx::query_as(
        "SELECT kind, amount, reverses_id FROM goal_deposits WHERE goal_id = $1 ORDER BY id",
    )
    .bind(goal.parse::<Uuid>().unwrap())
    .fetch_all(db)
    .await
    .unwrap()
}

async fn first_entry_id(db: &PgPool, goal: &str) -> Uuid {
    sqlx::query_scalar("SELECT id FROM goal_deposits WHERE goal_id = $1 ORDER BY id LIMIT 1")
        .bind(goal.parse::<Uuid>().unwrap())
        .fetch_one(db)
        .await
        .unwrap()
}

#[sqlx::test]
async fn goal_010_deposit_adds_ledger_row_and_returns_updated_goal(db: PgPool) {
    let g = new_goal(&db, "u1", 4_200_000).await;
    let body = json!({ "kind": "deposit", "amount": 1_500_000, "note": "  gaji  " });
    let (status, goal) = send(
        &db,
        Method::POST,
        &format!("/v1/goals/{g}/entries"),
        Some("u1"),
        Some(body),
    )
    .await;
    assert_eq!(status, 201, "{goal}");
    assert_eq!(
        (
            goal["saved"].clone(),
            goal["remaining"].clone(),
            goal["percent"].clone()
        ),
        (json!(1_500_000), json!(2_700_000), json!(35))
    );
    let note: Option<String> =
        sqlx::query_scalar("SELECT note FROM goal_deposits WHERE goal_id = $1")
            .bind(g.parse::<Uuid>().unwrap())
            .fetch_one(&db)
            .await
            .unwrap();
    assert_eq!(note.as_deref(), Some("gaji"));
    assert_eq!(rows(&db, &g).await.len(), 1);
}

#[sqlx::test]
async fn goal_010_amount_bounds(db: PgPool) {
    let g = new_goal(&db, "u1", 4_200_000).await;
    assert_eq!(entry(&db, "u1", &g, "deposit", 1).await.0, 201);
    assert_eq!(entry(&db, "u1", &g, "deposit", 1_000_000_000).await.0, 201);
    for bad in [0, -5, 1_000_000_001] {
        let (status, err) = entry(&db, "u1", &g, "deposit", bad).await;
        assert_eq!(
            (status, err["code"].as_str()),
            (422, Some("VALIDATION_FAILED")),
            "{bad}"
        );
        assert!(err["fields"]["amount"].is_string());
    }
    assert_eq!(rows(&db, &g).await.len(), 2, "yang ditolak tidak tersimpan");
}

#[sqlx::test]
async fn goal_010_validation_lists_every_wrong_field(db: PgPool) {
    let g = new_goal(&db, "u1", 4_200_000).await;
    let body = json!({ "kind": "reversal", "amount": 0, "note": "a".repeat(81) });
    let (status, err) = send(
        &db,
        Method::POST,
        &format!("/v1/goals/{g}/entries"),
        Some("u1"),
        Some(body),
    )
    .await;
    assert_eq!(status, 422);
    let mut keys: Vec<_> = err["fields"].as_object().unwrap().keys().cloned().collect();
    keys.sort();
    assert_eq!(keys, ["amount", "kind", "note"]);
    let (status, err) = send(
        &db,
        Method::POST,
        &format!("/v1/goals/{g}/entries"),
        Some("u1"),
        Some(json!({})),
    )
    .await;
    assert_eq!((status, err["fields"].as_object().unwrap().len()), (422, 2));
}

#[sqlx::test]
async fn goal_011_withdrawal_reduces_saved_and_cannot_exceed_it(db: PgPool) {
    let g = new_goal(&db, "u1", 4_200_000).await;
    entry(&db, "u1", &g, "deposit", 1_000_000).await;
    let (status, goal) = entry(&db, "u1", &g, "withdrawal", 400_000).await;
    assert_eq!((status, goal["saved"].clone()), (201, json!(600_000)));
    // tepat sebesar saldo boleh, lebih dari saldo tidak
    let (status, err) = entry(&db, "u1", &g, "withdrawal", 600_001).await;
    assert_eq!(
        (status, err["code"].as_str()),
        (422, Some("INSUFFICIENT_SAVED"))
    );
    let (status, goal) = entry(&db, "u1", &g, "withdrawal", 600_000).await;
    assert_eq!((status, goal["saved"].clone()), (201, json!(0)));
    assert_eq!(rows(&db, &g).await.len(), 3);
}

#[sqlx::test]
async fn goal_011_withdrawal_from_empty_goal_is_rejected(db: PgPool) {
    let g = new_goal(&db, "u1", 4_200_000).await;
    let (status, err) = entry(&db, "u1", &g, "withdrawal", 1).await;
    assert_eq!(
        (status, err["code"].as_str()),
        (422, Some("INSUFFICIENT_SAVED"))
    );
    assert!(rows(&db, &g).await.is_empty());
}

#[sqlx::test]
async fn goal_011_concurrent_withdrawals_cannot_overdraw(db: PgPool) {
    let g = new_goal(&db, "u1", 4_200_000).await;
    entry(&db, "u1", &g, "deposit", 100_000).await;
    // 8 penarikan bersamaan @60.000 dari saldo 100.000: hanya satu yang boleh lolos.
    let tasks: Vec<_> = (0..8)
        .map(|_| {
            let (db, g) = (db.clone(), g.clone());
            tokio::spawn(async move { entry(&db, "u1", &g, "withdrawal", 60_000).await.0 })
        })
        .collect();
    let mut statuses = Vec::new();
    for t in tasks {
        statuses.push(t.await.unwrap());
    }
    assert_eq!(
        statuses.iter().filter(|s| **s == 201).count(),
        1,
        "{statuses:?}"
    );
    assert_eq!(
        statuses.iter().filter(|s| **s == 422).count(),
        7,
        "{statuses:?}"
    );
    let (_, goal) = send(
        &db,
        Method::GET,
        &format!("/v1/goals/{g}"),
        Some("u1"),
        None,
    )
    .await;
    assert_eq!(goal["saved"], 40_000);
}

#[sqlx::test]
async fn goal_012_reverse_deposit_appends_reversal_row(db: PgPool) {
    let g = new_goal(&db, "u1", 4_200_000).await;
    entry(&db, "u1", &g, "deposit", 500_000).await;
    let id = first_entry_id(&db, &g).await;
    let (status, goal) = send(
        &db,
        Method::POST,
        &format!("/v1/goals/{g}/entries/{id}/reverse"),
        Some("u1"),
        None,
    )
    .await;
    assert_eq!((status, goal["saved"].clone()), (201, json!(0)));
    // append-only: baris asli utuh, ada baris reversal yang merujuknya
    let r = rows(&db, &g).await;
    assert_eq!(r.len(), 2);
    assert!(r.contains(&("deposit".into(), 500_000, None)));
    assert!(r.contains(&("reversal".into(), 500_000, Some(id))));
}

#[sqlx::test]
async fn goal_012_reverse_withdrawal_gives_money_back(db: PgPool) {
    let g = new_goal(&db, "u1", 4_200_000).await;
    entry(&db, "u1", &g, "deposit", 800_000).await;
    entry(&db, "u1", &g, "withdrawal", 300_000).await;
    let w: Uuid = sqlx::query_scalar("SELECT id FROM goal_deposits WHERE kind = 'withdrawal'")
        .fetch_one(&db)
        .await
        .unwrap();
    let (status, goal) = send(
        &db,
        Method::POST,
        &format!("/v1/goals/{g}/entries/{w}/reverse"),
        Some("u1"),
        None,
    )
    .await;
    assert_eq!((status, goal["saved"].clone()), (201, json!(800_000)));
}

#[sqlx::test]
async fn goal_012_second_reversal_and_reversing_a_reversal_are_409(db: PgPool) {
    let g = new_goal(&db, "u1", 4_200_000).await;
    entry(&db, "u1", &g, "deposit", 500_000).await;
    let id = first_entry_id(&db, &g).await;
    let uri = format!("/v1/goals/{g}/entries/{id}/reverse");
    assert_eq!(send(&db, Method::POST, &uri, Some("u1"), None).await.0, 201);
    let (status, err) = send(&db, Method::POST, &uri, Some("u1"), None).await;
    assert_eq!(
        (status, err["code"].as_str()),
        (409, Some("ALREADY_REVERSED"))
    );
    let rev: Uuid = sqlx::query_scalar("SELECT id FROM goal_deposits WHERE kind = 'reversal'")
        .fetch_one(&db)
        .await
        .unwrap();
    let (status, err) = send(
        &db,
        Method::POST,
        &format!("/v1/goals/{g}/entries/{rev}/reverse"),
        Some("u1"),
        None,
    )
    .await;
    assert_eq!(
        (status, err["code"].as_str()),
        (409, Some("ENTRY_IS_REVERSAL"))
    );
    assert_eq!(rows(&db, &g).await.len(), 2, "tidak ada baris tambahan");
}

#[sqlx::test]
async fn goal_012_concurrent_reversals_create_exactly_one_row(db: PgPool) {
    let g = new_goal(&db, "u1", 4_200_000).await;
    entry(&db, "u1", &g, "deposit", 500_000).await;
    let id = first_entry_id(&db, &g).await;
    let tasks: Vec<_> = (0..6)
        .map(|_| {
            let (db, g) = (db.clone(), g.clone());
            tokio::spawn(async move {
                send(
                    &db,
                    Method::POST,
                    &format!("/v1/goals/{g}/entries/{id}/reverse"),
                    Some("u1"),
                    None,
                )
                .await
                .0
            })
        })
        .collect();
    let mut ok = 0;
    for t in tasks {
        match t.await.unwrap() {
            201 => ok += 1,
            409 => {}
            other => panic!("status tak terduga {other}"),
        }
    }
    assert_eq!(ok, 1);
    let (_, goal) = send(
        &db,
        Method::GET,
        &format!("/v1/goals/{g}"),
        Some("u1"),
        None,
    )
    .await;
    assert_eq!(goal["saved"], 0);
}

#[sqlx::test]
async fn goal_012_cannot_reverse_a_deposit_already_spent_by_withdrawal(db: PgPool) {
    let g = new_goal(&db, "u1", 4_200_000).await;
    entry(&db, "u1", &g, "deposit", 500_000).await;
    let id = first_entry_id(&db, &g).await;
    entry(&db, "u1", &g, "withdrawal", 400_000).await;
    let (status, err) = send(
        &db,
        Method::POST,
        &format!("/v1/goals/{g}/entries/{id}/reverse"),
        Some("u1"),
        None,
    )
    .await;
    assert_eq!(
        (status, err["code"].as_str()),
        (422, Some("INSUFFICIENT_SAVED"))
    );
    let (_, goal) = send(
        &db,
        Method::GET,
        &format!("/v1/goals/{g}"),
        Some("u1"),
        None,
    )
    .await;
    assert_eq!(goal["saved"], 100_000, "saldo tidak pernah negatif");
}

#[sqlx::test]
async fn goal_012_entry_of_another_goal_is_404(db: PgPool) {
    let a = new_goal(&db, "u1", 4_200_000).await;
    let b = new_goal(&db, "u1", 4_200_000).await;
    entry(&db, "u1", &a, "deposit", 500_000).await;
    let id = first_entry_id(&db, &a).await;
    let (status, err) = send(
        &db,
        Method::POST,
        &format!("/v1/goals/{b}/entries/{id}/reverse"),
        Some("u1"),
        None,
    )
    .await;
    assert_eq!((status, err["code"].as_str()), (404, Some("NOT_FOUND")));
    let (status, _) = send(
        &db,
        Method::POST,
        &format!("/v1/goals/{a}/entries/{}/reverse", Uuid::now_v7()),
        Some("u1"),
        None,
    )
    .await;
    assert_eq!(status, 404);
}

#[sqlx::test]
async fn entries_on_archived_goal_are_409_goal_archived(db: PgPool) {
    let g = new_goal(&db, "u1", 4_200_000).await;
    entry(&db, "u1", &g, "deposit", 500_000).await;
    let id = first_entry_id(&db, &g).await;
    send(
        &db,
        Method::POST,
        &format!("/v1/goals/{g}/archive"),
        Some("u1"),
        None,
    )
    .await;
    let (status, err) = entry(&db, "u1", &g, "deposit", 1_000).await;
    assert_eq!((status, err["code"].as_str()), (409, Some("GOAL_ARCHIVED")));
    let (status, err) = send(
        &db,
        Method::POST,
        &format!("/v1/goals/{g}/entries/{id}/reverse"),
        Some("u1"),
        None,
    )
    .await;
    assert_eq!((status, err["code"].as_str()), (409, Some("GOAL_ARCHIVED")));
    assert_eq!(rows(&db, &g).await.len(), 1);
}

#[sqlx::test]
async fn auth_031_other_users_goal_entries_are_404_and_untouched(db: PgPool) {
    let g = new_goal(&db, "owner", 4_200_000).await;
    entry(&db, "owner", &g, "deposit", 500_000).await;
    let id = first_entry_id(&db, &g).await;
    send(&db, Method::GET, "/v1/goals", Some("intruder"), None).await;
    for (uri, body) in [
        (
            format!("/v1/goals/{g}/entries"),
            Some(json!({ "kind": "deposit", "amount": 1_000 })),
        ),
        (format!("/v1/goals/{g}/entries"), Some(json!({}))),
        (format!("/v1/goals/{g}/entries/{id}/reverse"), None),
    ] {
        let (status, err) = send(&db, Method::POST, &uri, Some("intruder"), body).await;
        assert_eq!(
            (status, err["code"].as_str()),
            (404, Some("NOT_FOUND")),
            "{uri}"
        );
    }
    assert_eq!(rows(&db, &g).await.len(), 1);
}

#[sqlx::test]
async fn auth_003_entry_endpoints_require_login(db: PgPool) {
    let g = "00000000-0000-0000-0000-000000000000";
    for path in [
        format!("/v1/goals/{g}/entries"),
        format!("/v1/goals/{g}/entries/{g}/reverse"),
    ] {
        let (status, err) = send(&db, Method::POST, &path, None, None).await;
        assert_eq!(
            (status, err["code"].as_str()),
            (401, Some("UNAUTHENTICATED")),
            "{path}"
        );
    }
}

/// Isi `n` setoran dengan waktu yang berbeda-beda (satu detik terpisah), nominal = urutan 1..=n.
async fn seed(db: &PgPool, goal: &str, n: i64) {
    sqlx::query(
        "INSERT INTO goal_deposits (id, goal_id, user_id, kind, amount, occurred_at)
         SELECT gen_random_uuid(), $1, (SELECT id FROM users LIMIT 1), 'deposit', i,
                now() - make_interval(secs => ($2 - i)::int)
         FROM generate_series(1, $2::int) AS i",
    )
    .bind(goal.parse::<Uuid>().unwrap())
    .bind(n)
    .execute(db)
    .await
    .unwrap();
}

async fn page(db: &PgPool, uid: &str, goal: &str, cursor: Option<&str>) -> (u16, Value) {
    let uri = match cursor {
        Some(c) => format!("/v1/goals/{goal}/entries?cursor={c}"),
        None => format!("/v1/goals/{goal}/entries"),
    };
    send(db, Method::GET, &uri, Some(uid), None).await
}

fn amounts(p: &Value) -> Vec<i64> {
    p["items"]
        .as_array()
        .unwrap()
        .iter()
        .map(|e| e["amount"].as_i64().unwrap())
        .collect()
}

#[sqlx::test]
async fn goal_013_empty_history(db: PgPool) {
    let g = new_goal(&db, "u1", 4_200_000).await;
    let (status, p) = page(&db, "u1", &g, None).await;
    assert_eq!(
        (status, p),
        (200, json!({ "items": [], "next_cursor": null }))
    );
}

#[sqlx::test]
async fn goal_013_pages_of_20_newest_first_without_gaps_or_repeats(db: PgPool) {
    let g = new_goal(&db, "u1", 4_200_000).await;
    entry(&db, "u1", &g, "deposit", 1).await; // memastikan user ada
    sqlx::query("DELETE FROM goal_deposits")
        .execute(&db)
        .await
        .unwrap();
    seed(&db, &g, 45).await;

    let (status, p1) = page(&db, "u1", &g, None).await;
    assert_eq!(status, 200);
    assert_eq!(
        amounts(&p1),
        (26..=45).rev().collect::<Vec<_>>(),
        "terbaru dulu"
    );
    let c1 = p1["next_cursor"].as_str().expect("masih ada halaman");

    let (_, p2) = page(&db, "u1", &g, Some(c1)).await;
    assert_eq!(amounts(&p2), (6..=25).rev().collect::<Vec<_>>());
    let c2 = p2["next_cursor"].as_str().unwrap();

    let (_, p3) = page(&db, "u1", &g, Some(c2)).await;
    assert_eq!(amounts(&p3), (1..=5).rev().collect::<Vec<_>>());
    assert_eq!(p3["next_cursor"], Value::Null);
}

#[sqlx::test]
async fn goal_013_exactly_20_entries_has_no_next_page(db: PgPool) {
    let g = new_goal(&db, "u1", 4_200_000).await;
    entry(&db, "u1", &g, "deposit", 1).await;
    sqlx::query("DELETE FROM goal_deposits")
        .execute(&db)
        .await
        .unwrap();
    seed(&db, &g, 20).await;
    let (_, p) = page(&db, "u1", &g, None).await;
    assert_eq!(
        (
            p["items"].as_array().unwrap().len(),
            p["next_cursor"].clone()
        ),
        (20, Value::Null)
    );
}

#[sqlx::test]
async fn goal_013_entries_with_identical_timestamps_are_not_lost(db: PgPool) {
    let g = new_goal(&db, "u1", 4_200_000).await;
    entry(&db, "u1", &g, "deposit", 1).await;
    sqlx::query("DELETE FROM goal_deposits")
        .execute(&db)
        .await
        .unwrap();
    // 25 baris dengan occurred_at persis sama: urutan ditentukan id, cursor harus tetap lengkap.
    sqlx::query(
        "INSERT INTO goal_deposits (id, goal_id, user_id, kind, amount, occurred_at)
         SELECT gen_random_uuid(), $1, (SELECT id FROM users LIMIT 1), 'deposit', i, '2026-01-01T00:00:00Z'
         FROM generate_series(1, 25) AS i",
    )
    .bind(g.parse::<Uuid>().unwrap())
    .execute(&db)
    .await
    .unwrap();
    let (_, p1) = page(&db, "u1", &g, None).await;
    let (_, p2) = page(&db, "u1", &g, Some(p1["next_cursor"].as_str().unwrap())).await;
    let mut all: Vec<i64> = amounts(&p1).into_iter().chain(amounts(&p2)).collect();
    assert_eq!(all.len(), 25);
    all.sort();
    assert_eq!(all, (1..=25).collect::<Vec<_>>());
    assert_eq!(p2["next_cursor"], Value::Null);
}

#[sqlx::test]
async fn goal_013_new_entry_between_pages_does_not_shift_the_next_page(db: PgPool) {
    let g = new_goal(&db, "u1", 4_200_000).await;
    entry(&db, "u1", &g, "deposit", 1).await;
    sqlx::query("DELETE FROM goal_deposits")
        .execute(&db)
        .await
        .unwrap();
    seed(&db, &g, 30).await;
    let (_, p1) = page(&db, "u1", &g, None).await;
    entry(&db, "u1", &g, "deposit", 999).await; // entri baru masuk setelah halaman 1 dibaca
    let (_, p2) = page(&db, "u1", &g, Some(p1["next_cursor"].as_str().unwrap())).await;
    assert_eq!(
        amounts(&p2),
        (1..=10).rev().collect::<Vec<_>>(),
        "tidak ada yang bergeser/terulang"
    );
}

#[sqlx::test]
async fn goal_013_reversed_flag_and_reversal_rows(db: PgPool) {
    let g = new_goal(&db, "u1", 4_200_000).await;
    entry(&db, "u1", &g, "deposit", 500_000).await;
    entry(&db, "u1", &g, "deposit", 200_000).await;
    let first = first_entry_id(&db, &g).await;
    send(
        &db,
        Method::POST,
        &format!("/v1/goals/{g}/entries/{first}/reverse"),
        Some("u1"),
        None,
    )
    .await;

    let (_, p) = page(&db, "u1", &g, None).await;
    let items = p["items"].as_array().unwrap();
    assert_eq!(items.len(), 3);
    assert_eq!(items[0]["kind"], "reversal"); // terbaru dulu
    assert_eq!(items[0]["reverses_id"], first.to_string());
    assert_eq!(
        items[0]["reversed"], false,
        "reversal sendiri tidak ditandai dibatalkan"
    );
    let orig = items.iter().find(|e| e["id"] == first.to_string()).unwrap();
    assert_eq!(orig["reversed"], true);
    let other = items.iter().find(|e| e["amount"] == 200_000).unwrap();
    assert_eq!(other["reversed"], false);
    assert_eq!(other["is_mine"], true);
    assert!(items[0]["occurred_at"].is_string());
}

#[sqlx::test]
async fn goal_013_note_is_returned(db: PgPool) {
    let g = new_goal(&db, "u1", 4_200_000).await;
    let body = json!({ "kind": "deposit", "amount": 1_000, "note": "THR" });
    send(
        &db,
        Method::POST,
        &format!("/v1/goals/{g}/entries"),
        Some("u1"),
        Some(body),
    )
    .await;
    let (_, p) = page(&db, "u1", &g, None).await;
    assert_eq!(p["items"][0]["note"], "THR");
}

#[sqlx::test]
async fn goal_013_invalid_cursor_is_422(db: PgPool) {
    let g = new_goal(&db, "u1", 4_200_000).await;
    for bad in [
        "abc",
        "123",
        "1.2",
        "-5.00000000-0000-0000-0000-000000000000",
    ] {
        let (status, err) = page(&db, "u1", &g, Some(bad)).await;
        assert_eq!(
            (status, err["code"].as_str()),
            (422, Some("VALIDATION_FAILED")),
            "{bad}"
        );
        assert!(err["fields"]["cursor"].is_string());
    }
}

#[sqlx::test]
async fn goal_013_archived_goal_history_is_still_readable(db: PgPool) {
    let g = new_goal(&db, "u1", 4_200_000).await;
    entry(&db, "u1", &g, "deposit", 500_000).await;
    send(
        &db,
        Method::POST,
        &format!("/v1/goals/{g}/archive"),
        Some("u1"),
        None,
    )
    .await;
    let (status, p) = page(&db, "u1", &g, None).await;
    assert_eq!((status, p["items"].as_array().unwrap().len()), (200, 1));
}

#[sqlx::test]
async fn auth_031_history_of_other_users_goal_is_404(db: PgPool) {
    let g = new_goal(&db, "owner", 4_200_000).await;
    entry(&db, "owner", &g, "deposit", 500_000).await;
    send(&db, Method::GET, "/v1/goals", Some("intruder"), None).await;
    let (status, err) = page(&db, "intruder", &g, None).await;
    assert_eq!((status, err["code"].as_str()), (404, Some("NOT_FOUND")));
    // bahkan dengan cursor valid
    let (status, _) = page(
        &db,
        "intruder",
        &g,
        Some("5.00000000-0000-0000-0000-000000000000"),
    )
    .await;
    assert_eq!(status, 404);
    let (status, _) = send(
        &db,
        Method::GET,
        &format!("/v1/goals/{g}/entries"),
        None,
        None,
    )
    .await;
    assert_eq!(status, 401);
}
