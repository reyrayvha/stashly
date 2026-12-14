//! AUTH-031 (milik orang lain → 404) dan VLT-008 (bukan anggota brankas → 404).
//! Router di sini hanya untuk test: meniru pola handler fitur yang memakai helper `authz`.

mod common;

use axum::{Json, Router, extract::State, routing};
use common::*;
use serde_json::{Value, json};
use sqlx::PgPool;
use stashly_api::{
    AppState,
    auth::CurrentUser,
    authz::{ApiPath, Owned, VaultRole, owned, vault_role},
    error::{AppError, AppResult},
};
use uuid::Uuid;

const RAKA: Uuid = Uuid::from_u128(0xA);
const SITI: Uuid = Uuid::from_u128(0xB);
const BIMA: Uuid = Uuid::from_u128(0xC);
const GOAL_RAKA: Uuid = Uuid::from_u128(0x10);
const GOAL_SITI: Uuid = Uuid::from_u128(0x11);
const ENTRY_RAKA: Uuid = Uuid::from_u128(0x20);
const ENTRY_SITI: Uuid = Uuid::from_u128(0x21);
const SUB_RAKA: Uuid = Uuid::from_u128(0x30);
const PLAN_RAKA: Uuid = Uuid::from_u128(0x40);
const VAULT: Uuid = Uuid::from_u128(0x50);

fn router(state: AppState) -> Router {
    async fn goal(
        State(s): State<AppState>,
        user: CurrentUser,
        ApiPath(id): ApiPath<Uuid>,
    ) -> AppResult<Json<Value>> {
        owned(&s.db, Owned::Goal, id, &user).await?;
        Ok(Json(json!({ "ok": true })))
    }

    /// Pola resource anak: induk dicek dulu, lalu anak difilter dengan ID induk.
    async fn goal_entry(
        State(s): State<AppState>,
        user: CurrentUser,
        ApiPath((goal_id, entry_id)): ApiPath<(Uuid, Uuid)>,
    ) -> AppResult<Json<Value>> {
        owned(&s.db, Owned::Goal, goal_id, &user).await?;
        let amount: i64 =
            sqlx::query_scalar("SELECT amount FROM goal_deposits WHERE id = $1 AND goal_id = $2")
                .bind(entry_id)
                .bind(goal_id)
                .fetch_optional(&s.db)
                .await?
                .ok_or(AppError::NotFound)?;
        Ok(Json(json!({ "amount": amount })))
    }

    async fn subscription(
        State(s): State<AppState>,
        user: CurrentUser,
        ApiPath(id): ApiPath<Uuid>,
    ) -> AppResult<Json<Value>> {
        owned(&s.db, Owned::Subscription, id, &user).await?;
        Ok(Json(json!({ "ok": true })))
    }

    async fn plan(
        State(s): State<AppState>,
        user: CurrentUser,
        ApiPath(id): ApiPath<Uuid>,
    ) -> AppResult<Json<Value>> {
        owned(&s.db, Owned::FamilyPlan, id, &user).await?;
        Ok(Json(json!({ "ok": true })))
    }

    async fn vault(
        State(s): State<AppState>,
        user: CurrentUser,
        ApiPath(id): ApiPath<Uuid>,
    ) -> AppResult<Json<Value>> {
        let role = vault_role(&s.db, id, &user).await?;
        Ok(Json(
            json!({ "owner": role.is_owner(), "member": role == VaultRole::Member }),
        ))
    }

    Router::new()
        .route("/goals/{goal_id}", routing::get(goal))
        .route(
            "/goals/{goal_id}/entries/{entry_id}",
            routing::get(goal_entry),
        )
        .route("/subscriptions/{id}", routing::get(subscription))
        .route("/family-plans/{id}", routing::get(plan))
        .route("/vaults/{id}", routing::get(vault))
        .with_state(state)
}

/// Raka punya goal + setoran, langganan, family plan, dan memiliki brankas bersama Siti.
/// Siti punya goal + setoran sendiri. Bima tidak punya apa-apa.
async fn seed(db: &PgPool) {
    // Aman: hanya konstanta UUID milik test ini yang diformat ke SQL.
    sqlx::raw_sql(sqlx::AssertSqlSafe(format!(
        "INSERT INTO users (id, firebase_uid, display_name) VALUES
             ('{RAKA}', 'uid-raka', 'Raka'), ('{SITI}', 'uid-siti', 'Siti'), ('{BIMA}', 'uid-bima', 'Bima');
         INSERT INTO goals (id, user_id, name, target_amount, target_date, accent, shape) VALUES
             ('{GOAL_RAKA}', '{RAKA}', 'Laptop', 4200000, '2027-06-01', 'blue', 'square'),
             ('{GOAL_SITI}', '{SITI}', 'Liburan', 3000000, '2027-06-01', 'red', 'circle');
         INSERT INTO goal_deposits (id, goal_id, user_id, kind, amount) VALUES
             ('{ENTRY_RAKA}', '{GOAL_RAKA}', '{RAKA}', 'deposit', 50000),
             ('{ENTRY_SITI}', '{GOAL_SITI}', '{SITI}', 'deposit', 70000);
         INSERT INTO subscriptions (id, user_id, name, amount, cycle, next_due_date, due_day, accent) VALUES
             ('{SUB_RAKA}', '{RAKA}', 'Netflix', 186000, 'monthly', '2026-12-16', 16, 'red');
         INSERT INTO family_plans (id, host_id, name, price, total_slots) VALUES
             ('{PLAN_RAKA}', '{RAKA}', 'Spotify Family', 86900, 6);
         INSERT INTO vaults (id, name, target_amount, target_date, invite_code, created_by) VALUES
             ('{VAULT}', 'Bali 2027', 12000000, '2027-08-01', 'K7M2QX', '{RAKA}');
         INSERT INTO vault_members (vault_id, user_id, role, accent, shape) VALUES
             ('{VAULT}', '{RAKA}', 'owner', 'blue', 'square'),
             ('{VAULT}', '{SITI}', 'member', 'red', 'circle');"
    )))
    .execute(db)
    .await
    .unwrap();
}

async fn call(db: &PgPool, uid: &str, uri: &str) -> (u16, Value) {
    let auth = format!("Bearer {}", sign(&claims(uid)));
    get(router(state(db.clone())), uri, Some(&auth)).await
}

async fn assert_404(db: &PgPool, uid: &str, uri: &str) {
    let (status, body) = call(db, uid, uri).await;
    assert_eq!(status, 404, "{uid} {uri}: {body}");
    assert_eq!(body["code"], "NOT_FOUND", "{uid} {uri}");
}

#[sqlx::test]
async fn auth_031_owner_can_access_own_resources(db: PgPool) {
    seed(&db).await;
    for uri in [
        format!("/goals/{GOAL_RAKA}"),
        format!("/subscriptions/{SUB_RAKA}"),
        format!("/family-plans/{PLAN_RAKA}"),
    ] {
        let (status, body) = call(&db, "uid-raka", &uri).await;
        assert_eq!(status, 200, "{uri}: {body}");
    }
    let (status, body) = call(
        &db,
        "uid-raka",
        &format!("/goals/{GOAL_RAKA}/entries/{ENTRY_RAKA}"),
    )
    .await;
    assert_eq!(status, 200);
    assert_eq!(body["amount"], 50000);
}

#[sqlx::test]
async fn auth_031_other_users_resources_are_404_not_403(db: PgPool) {
    seed(&db).await;
    for uri in [
        format!("/goals/{GOAL_RAKA}"),
        format!("/goals/{GOAL_RAKA}/entries/{ENTRY_RAKA}"),
        format!("/subscriptions/{SUB_RAKA}"),
        format!("/family-plans/{PLAN_RAKA}"),
    ] {
        assert_404(&db, "uid-siti", &uri).await;
        assert_404(&db, "uid-bima", &uri).await;
    }
}

#[sqlx::test]
async fn auth_031_foreign_and_missing_ids_look_identical(db: PgPool) {
    seed(&db).await;
    let missing = Uuid::from_u128(0xDEAD);
    let (s1, foreign) = call(&db, "uid-siti", &format!("/goals/{GOAL_RAKA}")).await;
    let (s2, absent) = call(&db, "uid-siti", &format!("/goals/{missing}")).await;
    assert_eq!(
        (s1, &foreign),
        (s2, &absent),
        "respons tidak boleh membedakan"
    );
}

#[sqlx::test]
async fn auth_031_child_of_another_parent_is_404(db: PgPool) {
    seed(&db).await;
    // Raka memiliki GOAL_RAKA, tetapi ENTRY_SITI milik goal Siti → tidak boleh terbaca lewat goal Raka.
    assert_404(
        &db,
        "uid-raka",
        &format!("/goals/{GOAL_RAKA}/entries/{ENTRY_SITI}"),
    )
    .await;
}

#[sqlx::test]
async fn auth_031_malformed_id_in_path_is_json_404(db: PgPool) {
    seed(&db).await;
    assert_404(&db, "uid-raka", "/goals/bukan-uuid").await;
    assert_404(&db, "uid-raka", &format!("/goals/{GOAL_RAKA}/entries/123")).await;
}

#[sqlx::test]
async fn vlt_008_vault_roles_and_non_member_404(db: PgPool) {
    seed(&db).await;
    let uri = format!("/vaults/{VAULT}");

    let (status, body) = call(&db, "uid-raka", &uri).await;
    assert_eq!(status, 200);
    assert_eq!(body, json!({ "owner": true, "member": false }));

    let (status, body) = call(&db, "uid-siti", &uri).await;
    assert_eq!(status, 200);
    assert_eq!(body, json!({ "owner": false, "member": true }));

    assert_404(&db, "uid-bima", &uri).await;
}

#[sqlx::test]
async fn vlt_008_member_who_left_loses_access(db: PgPool) {
    seed(&db).await;
    sqlx::query("DELETE FROM vault_members WHERE vault_id = $1 AND user_id = $2")
        .bind(VAULT)
        .bind(SITI)
        .execute(&db)
        .await
        .unwrap();
    assert_404(&db, "uid-siti", &format!("/vaults/{VAULT}")).await;
}
