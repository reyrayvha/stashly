//! Family plan: `/v1/family-plans` (fitur 004). Aturan murni ada di [`service`].
//!
//! Urutan kunci baris: langganan lebih dulu, baru plan (sama dengan `subscriptions`), supaya
//! mengubah langganan dan menautkan plan tidak bisa saling menunggu (deadlock).

pub mod members;
pub mod payments;
pub mod service;

use std::collections::HashMap;

use axum::{Json, Router, extract::State, http::StatusCode, routing::get};
use chrono::Utc;
use serde::{Deserialize, Serialize};
use sqlx::{Postgres, Transaction};
use utoipa::ToSchema;
use uuid::Uuid;

use crate::{
    AppState,
    auth::CurrentUser,
    authz::{ApiPath, Owned, owned},
    error::{AppError, AppResult, ErrorBody},
    extract::ApiJson,
    subscriptions::service::{Cycle, monthly_equivalent},
};
use service::{
    FieldErrors, current_period, host_net_cost, linked_price, share_per_slot, validate_plan,
};

pub fn routes() -> Router<AppState> {
    Router::new()
        .route("/family-plans", get(list_plans).post(create_plan))
        .route(
            "/family-plans/{plan_id}",
            get(get_plan).patch(update_plan).delete(delete_plan),
        )
        .merge(members::routes())
        .merge(payments::routes())
}

/// Body `POST /family-plans`. Divalidasi manual supaya kesalahannya dilaporkan per field.
#[derive(Debug, Deserialize, ToSchema)]
pub struct FamilyPlanInput {
    #[schema(required = true, nullable = false, min_length = 1, max_length = 40)]
    pub name: Option<String>,
    /// Wajib kecuali `subscription_id` diisi; bila diisi, harga diambil dari langganan (FAM-002).
    #[schema(nullable = false, minimum = 1000, maximum = 10_000_000_i64)]
    pub price: Option<i64>,
    #[schema(required = true, nullable = false, minimum = 2, maximum = 10)]
    pub total_slots: Option<i64>,
    pub subscription_id: Option<Uuid>,
}

/// Body `PATCH`: hanya field yang dikirim yang diubah. `subscription_id: null` melepas tautan;
/// harga yang dikirim saat plan tetap tertaut diabaikan (harga mengikuti langganan).
#[derive(Debug, Default, Deserialize, ToSchema)]
pub struct FamilyPlanPatch {
    #[schema(nullable = false, min_length = 1, max_length = 40)]
    pub name: Option<String>,
    #[schema(nullable = false, minimum = 1000, maximum = 10_000_000_i64)]
    pub price: Option<i64>,
    #[schema(nullable = false, minimum = 2, maximum = 10)]
    pub total_slots: Option<i64>,
    #[serde(default, deserialize_with = "crate::subscriptions::double_option")]
    #[schema(value_type = Option<Uuid>)]
    pub subscription_id: Option<Option<Uuid>>,
}

/// Hanya untuk dokumentasi OpenAPI.
#[derive(ToSchema)]
#[schema(rename_all = "lowercase")]
#[allow(dead_code)]
pub enum PaymentStatus {
    Paid,
    Unpaid,
}

#[derive(Debug, Serialize, ToSchema)]
pub struct FamilyPlanMember {
    pub id: Uuid,
    pub slot_no: i32,
    pub display_name: String,
    pub is_host: bool,
    #[schema(value_type = PaymentStatus)]
    pub status: String,
}

#[derive(Debug, Serialize, ToSchema)]
pub struct FamilyPlan {
    pub id: Uuid,
    pub name: String,
    pub price: i64,
    pub total_slots: i64,
    pub filled_slots: i64,
    pub share_per_slot: i64,
    pub host_net_cost: i64,
    /// Periode berjalan `YYYY-MM` di zona host.
    #[schema(examples("2026-12"))]
    pub period: String,
    /// Anggota non-host yang belum lunas di periode berjalan (FAM-024).
    pub unpaid_count: i64,
    pub subscription_id: Option<Uuid>,
    pub members: Vec<FamilyPlanMember>,
}

#[derive(sqlx::FromRow)]
struct PlanRow {
    id: Uuid,
    name: String,
    price: i64,
    total_slots: i16,
    subscription_id: Option<Uuid>,
}

#[derive(sqlx::FromRow)]
struct MemberRow {
    id: Uuid,
    plan_id: Uuid,
    slot_no: i16,
    display_name: String,
    is_host: bool,
    paid: bool,
}

fn conflict(code: &'static str, message: &str) -> AppError {
    AppError::Conflict {
        status: StatusCode::CONFLICT,
        code,
        message: message.into(),
    }
}

/// Plan milik `user` (satu bila `only` diisi), lengkap dengan anggota dan status periode berjalan.
/// Nama host dibaca dari `users`, bukan salinan, supaya ikut berubah saat host mengganti namanya.
async fn load(
    db: impl sqlx::PgExecutor<'_> + Copy,
    user: &CurrentUser,
    only: Option<Uuid>,
) -> AppResult<Vec<FamilyPlan>> {
    let plans: Vec<PlanRow> = sqlx::query_as(
        "SELECT id, name, price, total_slots, subscription_id FROM family_plans
         WHERE host_id = $1 AND ($2::uuid IS NULL OR id = $2)
         ORDER BY created_at, id",
    )
    .bind(user.id)
    .bind(only)
    .fetch_all(db)
    .await?;
    let ids: Vec<Uuid> = plans.iter().map(|p| p.id).collect();
    let period = current_period(user.tz, Utc::now());
    let members: Vec<MemberRow> = sqlx::query_as(
        "SELECT m.id, m.plan_id, m.slot_no,
                CASE WHEN m.is_host THEN u.display_name ELSE m.display_name END AS display_name,
                m.is_host,
                (m.is_host OR COALESCE(pay.status = 'paid', false)) AS paid
         FROM family_plan_members m
         JOIN family_plans p ON p.id = m.plan_id
         JOIN users u ON u.id = p.host_id
         LEFT JOIN family_plan_payments pay ON pay.member_id = m.id AND pay.period = $2
         WHERE m.plan_id = ANY($1)
         ORDER BY m.plan_id, m.slot_no",
    )
    .bind(&ids)
    .bind(&period)
    .fetch_all(db)
    .await?;
    let mut by_plan: HashMap<Uuid, Vec<MemberRow>> = HashMap::new();
    for m in members {
        by_plan.entry(m.plan_id).or_default().push(m);
    }
    Ok(plans
        .into_iter()
        .map(|p| {
            let ms = by_plan.remove(&p.id).unwrap_or_default();
            let (total, filled) = (i64::from(p.total_slots), ms.len() as i64);
            FamilyPlan {
                unpaid_count: ms.iter().filter(|m| !m.paid).count() as i64,
                members: ms
                    .into_iter()
                    .map(|m| FamilyPlanMember {
                        id: m.id,
                        slot_no: i32::from(m.slot_no),
                        display_name: m.display_name,
                        is_host: m.is_host,
                        status: if m.paid { "paid" } else { "unpaid" }.into(),
                    })
                    .collect(),
                share_per_slot: share_per_slot(p.price, total),
                host_net_cost: host_net_cost(p.price, total, filled),
                id: p.id,
                name: p.name,
                price: p.price,
                total_slots: total,
                filled_slots: filled,
                period: period.clone(),
                subscription_id: p.subscription_id,
            }
        })
        .collect())
}

/// Semua plan milik `user` (dipakai juga oleh dashboard).
pub(crate) async fn all(db: &sqlx::PgPool, user: &CurrentUser) -> AppResult<Vec<FamilyPlan>> {
    load(db, user, None).await
}

async fn one(
    db: impl sqlx::PgExecutor<'_> + Copy,
    user: &CurrentUser,
    id: Uuid,
) -> AppResult<FamilyPlan> {
    load(db, user, Some(id))
        .await?
        .into_iter()
        .next()
        .ok_or(AppError::NotFound)
}

fn field(name: &str, msg: &str) -> AppError {
    let mut e = FieldErrors::new();
    e.insert(name.into(), msg.into());
    AppError::Validation(e)
}

/// Kunci langganan milik `user` dan kembalikan harga plan darinya (FAM-002). Bukan milik host →
/// 404 (AUTH-031); diarsipkan atau ekuivalen di luar rentang → 422; sudah tertaut ke plan lain
/// (selain `plan_id`) → 409.
async fn link_price(
    tx: &mut Transaction<'_, Postgres>,
    user: &CurrentUser,
    subscription_id: Uuid,
    plan_id: Option<Uuid>,
) -> AppResult<i64> {
    let sub: Option<(i64, String, bool)> = sqlx::query_as(
        "SELECT amount, cycle, archived_at IS NOT NULL FROM subscriptions
         WHERE id = $1 AND user_id = $2 FOR UPDATE",
    )
    .bind(subscription_id)
    .bind(user.id)
    .fetch_optional(&mut **tx)
    .await?;
    let (amount, cycle, archived) = sub.ok_or(AppError::NotFound)?;
    if archived {
        return Err(field("subscription_id", "Langganan ini sudah diarsipkan."));
    }
    let taken: bool = sqlx::query_scalar(
        "SELECT EXISTS (SELECT 1 FROM family_plans
                        WHERE subscription_id = $1 AND ($2::uuid IS NULL OR id <> $2))",
    )
    .bind(subscription_id)
    .bind(plan_id)
    .fetch_one(&mut **tx)
    .await?;
    if taken {
        return Err(conflict(
            "SUBSCRIPTION_ALREADY_LINKED",
            "Langganan ini sudah terhubung ke family plan lain.",
        ));
    }
    let equivalent = monthly_equivalent(amount, Cycle::parse(&cycle).unwrap_or(Cycle::Monthly));
    linked_price(equivalent).map_err(|m| field("subscription_id", m))
}

/// FAM-003: dipanggil saat nominal atau siklus langganan berubah, di transaksi yang sama. Bila
/// harga baru tidak muat di rentang plan, perubahan langganan ditolak (422 pada `amount`).
pub(crate) async fn sync_price(
    tx: &mut sqlx::PgConnection,
    subscription_id: Uuid,
    equivalent: i64,
) -> AppResult<()> {
    let plan: Option<Uuid> =
        sqlx::query_scalar("SELECT id FROM family_plans WHERE subscription_id = $1 FOR UPDATE")
            .bind(subscription_id)
            .fetch_optional(&mut *tx)
            .await?;
    let Some(plan) = plan else { return Ok(()) };
    let price = linked_price(equivalent).map_err(|_| {
        field(
            "amount",
            "Nominal ini membuat harga bulanan di luar batas family plan yang terhubung \
             (Rp 1.000 – Rp 10.000.000). Lepaskan tautan plan lebih dulu.",
        )
    })?;
    sqlx::query("UPDATE family_plans SET price = $2 WHERE id = $1")
        .bind(plan)
        .bind(price)
        .execute(&mut *tx)
        .await?;
    Ok(())
}

/// Langganan diarsipkan (manual atau otomatis): tautan dilepas, plan tetap ada (design.md).
pub(crate) async fn detach(tx: &mut sqlx::PgConnection, subscription_id: Uuid) -> AppResult<()> {
    sqlx::query("UPDATE family_plans SET subscription_id = NULL WHERE subscription_id = $1")
        .bind(subscription_id)
        .execute(&mut *tx)
        .await?;
    Ok(())
}

#[utoipa::path(
    get, path = "/family-plans", tag = "family-plans", operation_id = "listFamilyPlans",
    responses(
        (status = 200, description = "Plan milik saya, dengan anggota dan status periode berjalan", body = Vec<FamilyPlan>),
        (status = 401, body = ErrorBody, description = "Token tidak ada/tidak valid (AUTH-003)"),
    )
)]
pub async fn list_plans(
    State(state): State<AppState>,
    user: CurrentUser,
) -> AppResult<Json<Vec<FamilyPlan>>> {
    Ok(Json(load(&state.db, &user, None).await?))
}

#[utoipa::path(
    post, path = "/family-plans", tag = "family-plans", operation_id = "createFamilyPlan",
    request_body = FamilyPlanInput,
    responses(
        (status = 201, description = "Dibuat; slot 1 berisi host", body = FamilyPlan),
        (status = 401, body = ErrorBody, description = "Token tidak ada/tidak valid (AUTH-003)"),
        (status = 404, body = ErrorBody, description = "Langganan yang ditautkan tidak ada / bukan milik Anda"),
        (status = 409, body = ErrorBody, description = "SUBSCRIPTION_ALREADY_LINKED"),
        (status = 422, body = ErrorBody, description = "VALIDATION_FAILED"),
    )
)]
pub async fn create_plan(
    State(state): State<AppState>,
    user: CurrentUser,
    ApiJson(i): ApiJson<FamilyPlanInput>,
) -> AppResult<(StatusCode, Json<FamilyPlan>)> {
    let f = validate_plan(
        i.name,
        i.price,
        i.total_slots,
        true,
        i.subscription_id.is_none(),
        true,
    )
    .map_err(AppError::Validation)?;

    let id = Uuid::now_v7();
    let mut tx = state.db.begin().await?;
    let price = match i.subscription_id {
        Some(sid) => link_price(&mut tx, &user, sid, None).await?,
        None => f.price.unwrap_or_default(),
    };
    sqlx::query(
        "INSERT INTO family_plans (id, host_id, subscription_id, name, price, total_slots)
         VALUES ($1, $2, $3, $4, $5, $6)",
    )
    .bind(id)
    .bind(user.id)
    .bind(i.subscription_id)
    .bind(f.name)
    .bind(price)
    .bind(f.total_slots.unwrap_or_default() as i16)
    .execute(&mut *tx)
    .await?;
    // Slot 1 = host. Nama dibaca dari users saat tampil; salinan ini hanya memenuhi NOT NULL.
    sqlx::query(
        "INSERT INTO family_plan_members (id, plan_id, slot_no, display_name, is_host)
         SELECT $1, $2, 1, COALESCE(NULLIF(left(btrim(display_name), 24), ''), 'Host'), true
         FROM users WHERE id = $3",
    )
    .bind(Uuid::now_v7())
    .bind(id)
    .bind(user.id)
    .execute(&mut *tx)
    .await?;
    tx.commit().await?;
    Ok((StatusCode::CREATED, Json(one(&state.db, &user, id).await?)))
}

#[utoipa::path(
    get, path = "/family-plans/{plan_id}", tag = "family-plans", operation_id = "getFamilyPlan",
    params(("plan_id" = Uuid, Path, description = "ID plan")),
    responses(
        (status = 200, description = "Detail plan", body = FamilyPlan),
        (status = 401, body = ErrorBody, description = "Token tidak ada/tidak valid (AUTH-003)"),
        (status = 404, body = ErrorBody, description = "Tidak ada atau bukan milik Anda (AUTH-031)"),
    )
)]
pub async fn get_plan(
    State(state): State<AppState>,
    user: CurrentUser,
    ApiPath(id): ApiPath<Uuid>,
) -> AppResult<Json<FamilyPlan>> {
    Ok(Json(one(&state.db, &user, id).await?))
}

#[utoipa::path(
    patch, path = "/family-plans/{plan_id}", tag = "family-plans", operation_id = "updateFamilyPlan",
    params(("plan_id" = Uuid, Path, description = "ID plan")),
    request_body = FamilyPlanPatch,
    responses(
        (status = 200, description = "Diubah", body = FamilyPlan),
        (status = 401, body = ErrorBody, description = "Token tidak ada/tidak valid (AUTH-003)"),
        (status = 404, body = ErrorBody, description = "Plan atau langganan tidak ada / bukan milik Anda"),
        (status = 409, body = ErrorBody, description = "SLOTS_IN_USE atau SUBSCRIPTION_ALREADY_LINKED"),
        (status = 422, body = ErrorBody, description = "VALIDATION_FAILED"),
    )
)]
pub async fn update_plan(
    State(state): State<AppState>,
    user: CurrentUser,
    ApiPath(id): ApiPath<Uuid>,
    ApiJson(i): ApiJson<FamilyPlanPatch>,
) -> AppResult<Json<FamilyPlan>> {
    owned(&state.db, Owned::FamilyPlan, id, &user).await?;
    let f = validate_plan(i.name, i.price, i.total_slots, false, false, false)
        .map_err(AppError::Validation)?;

    let mut tx = state.db.begin().await?;
    // Langganan dikunci lebih dulu (urutan kunci), lalu plan.
    let new_price = match i.subscription_id {
        Some(Some(sid)) => Some(link_price(&mut tx, &user, sid, Some(id)).await?),
        _ => None,
    };
    let current: Option<(Option<Uuid>, i64)> = sqlx::query_as(
        "SELECT p.subscription_id,
                (SELECT COALESCE(max(m.slot_no), 0)::bigint FROM family_plan_members m
                  WHERE m.plan_id = p.id)
         FROM family_plans p WHERE p.id = $1 AND p.host_id = $2 FOR UPDATE",
    )
    .bind(id)
    .bind(user.id)
    .fetch_optional(&mut *tx)
    .await?;
    let (linked, highest_slot) = current.ok_or(AppError::NotFound)?;

    // Slot terisi = slot bernomor ≤ jumlah baru; anggota di nomor yang lebih besar harus
    // dikosongkan dulu (jumlah terisi ≤ nomor tertinggi, jadi ini juga mencakup FAM-005).
    if f.total_slots.is_some_and(|n| n < highest_slot) {
        return Err(conflict(
            "SLOTS_IN_USE",
            "Jumlah slot tidak boleh kurang dari slot yang sudah terisi.",
        ));
    }
    // Tautan sesudah patch ini: ditetapkan, dilepas, atau dibiarkan.
    let (set_link, link) = match i.subscription_id {
        Some(v) => (true, v),
        None => (false, linked),
    };
    // Plan yang (tetap) tertaut: harga mengikuti langganan, harga kiriman klien diabaikan.
    let price = match (new_price, link) {
        (Some(p), _) => Some(p),
        (None, Some(_)) => None,
        (None, None) => f.price,
    };
    sqlx::query(
        "UPDATE family_plans SET
             name            = COALESCE($2, name),
             price           = COALESCE($3, price),
             total_slots     = COALESCE($4, total_slots),
             subscription_id = CASE WHEN $5 THEN $6 ELSE subscription_id END
         WHERE id = $1",
    )
    .bind(id)
    .bind(f.name)
    .bind(price)
    .bind(f.total_slots.map(|n| n as i16))
    .bind(set_link)
    .bind(link)
    .execute(&mut *tx)
    .await?;
    tx.commit().await?;
    Ok(Json(one(&state.db, &user, id).await?))
}

#[utoipa::path(
    delete, path = "/family-plans/{plan_id}", tag = "family-plans", operation_id = "deleteFamilyPlan",
    params(("plan_id" = Uuid, Path, description = "ID plan")),
    responses(
        (status = 204, description = "Plan, anggota, dan statusnya dihapus; langganan tertaut tetap ada"),
        (status = 401, body = ErrorBody, description = "Token tidak ada/tidak valid (AUTH-003)"),
        (status = 404, body = ErrorBody, description = "Tidak ada atau bukan milik Anda (AUTH-031)"),
    )
)]
pub async fn delete_plan(
    State(state): State<AppState>,
    user: CurrentUser,
    ApiPath(id): ApiPath<Uuid>,
) -> AppResult<StatusCode> {
    let result = sqlx::query("DELETE FROM family_plans WHERE id = $1 AND host_id = $2")
        .bind(id)
        .bind(user.id)
        .execute(&state.db)
        .await?;
    if result.rows_affected() == 0 {
        return Err(AppError::NotFound);
    }
    Ok(StatusCode::NO_CONTENT)
}
