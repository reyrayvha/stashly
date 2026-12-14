//! Anggota slot family plan: isi, ganti nama, kosongkan. FAM-004..006.
//!
//! Anggota hanya nama (tanpa akun Stashly). Semua perubahan mengunci baris plan, sehingga dua
//! pengisian bersamaan tidak memperebutkan slot yang sama dan tidak melewati jumlah slot.

use axum::{
    Json, Router,
    extract::State,
    http::StatusCode,
    routing::{patch, post},
};
use serde::Deserialize;
use utoipa::ToSchema;
use uuid::Uuid;

use super::{FamilyPlan, conflict, field, one, service};
use crate::{
    AppState,
    auth::CurrentUser,
    authz::ApiPath,
    error::{AppError, AppResult, ErrorBody},
    extract::ApiJson,
};

pub fn routes() -> Router<AppState> {
    Router::new()
        .route("/family-plans/{plan_id}/members", post(add_member))
        .route(
            "/family-plans/{plan_id}/members/{member_id}",
            patch(rename_member).delete(remove_member),
        )
}

/// Body isi slot dan ganti nama. Divalidasi manual supaya salahnya per field.
#[derive(Debug, Deserialize, ToSchema)]
pub struct MemberName {
    #[schema(required = true, nullable = false, min_length = 1, max_length = 24)]
    pub display_name: Option<String>,
}

/// Kunci plan milik `user`; 404 bila bukan miliknya. Mengembalikan `total_slots`.
pub(super) async fn lock_plan(
    tx: &mut sqlx::PgConnection,
    user: &CurrentUser,
    plan_id: Uuid,
) -> AppResult<i64> {
    let total: Option<i16> = sqlx::query_scalar(
        "SELECT total_slots FROM family_plans WHERE id = $1 AND host_id = $2 FOR UPDATE",
    )
    .bind(plan_id)
    .bind(user.id)
    .fetch_optional(&mut *tx)
    .await?;
    total.map(i64::from).ok_or(AppError::NotFound)
}

#[utoipa::path(
    post, path = "/family-plans/{plan_id}/members", tag = "family-plans", operation_id = "addFamilyPlanMember",
    params(("plan_id" = Uuid, Path, description = "ID plan")),
    request_body = MemberName,
    responses(
        (status = 201, description = "Slot terkecil yang kosong terisi", body = FamilyPlan),
        (status = 401, body = ErrorBody, description = "Token tidak ada/tidak valid (AUTH-003)"),
        (status = 404, body = ErrorBody, description = "Tidak ada atau bukan milik Anda (AUTH-031)"),
        (status = 409, body = ErrorBody, description = "PLAN_FULL: semua slot terisi"),
        (status = 422, body = ErrorBody, description = "VALIDATION_FAILED"),
    )
)]
pub async fn add_member(
    State(state): State<AppState>,
    user: CurrentUser,
    ApiPath(plan_id): ApiPath<Uuid>,
    ApiJson(input): ApiJson<MemberName>,
) -> AppResult<(StatusCode, Json<FamilyPlan>)> {
    let mut tx = state.db.begin().await?;
    let total = lock_plan(&mut tx, &user, plan_id).await?;
    let name = service::validate_member_name(input.display_name).map_err(AppError::Validation)?;
    let taken: Vec<i16> =
        sqlx::query_scalar("SELECT slot_no FROM family_plan_members WHERE plan_id = $1")
            .bind(plan_id)
            .fetch_all(&mut *tx)
            .await?;
    let slot = service::first_free_slot(&taken, total)
        .ok_or_else(|| conflict("PLAN_FULL", "Semua slot sudah terisi."))?;
    sqlx::query(
        "INSERT INTO family_plan_members (id, plan_id, slot_no, display_name) VALUES ($1, $2, $3, $4)",
    )
    .bind(Uuid::now_v7())
    .bind(plan_id)
    .bind(slot)
    .bind(name)
    .execute(&mut *tx)
    .await?;
    tx.commit().await?;
    Ok((
        StatusCode::CREATED,
        Json(one(&state.db, &user, plan_id).await?),
    ))
}

/// Baris anggota milik plan ini (`(id, plan)` sekaligus: anggota plan lain → 404). `is_host` dikembalikan.
pub(super) async fn member(
    tx: &mut sqlx::PgConnection,
    plan_id: Uuid,
    member_id: Uuid,
) -> AppResult<bool> {
    sqlx::query_scalar("SELECT is_host FROM family_plan_members WHERE id = $1 AND plan_id = $2")
        .bind(member_id)
        .bind(plan_id)
        .fetch_optional(&mut *tx)
        .await?
        .ok_or(AppError::NotFound)
}

#[utoipa::path(
    patch, path = "/family-plans/{plan_id}/members/{member_id}", tag = "family-plans",
    operation_id = "renameFamilyPlanMember",
    params(("plan_id" = Uuid, Path, description = "ID plan"), ("member_id" = Uuid, Path, description = "ID anggota")),
    request_body = MemberName,
    responses(
        (status = 200, description = "Nama diubah", body = FamilyPlan),
        (status = 401, body = ErrorBody, description = "Token tidak ada/tidak valid (AUTH-003)"),
        (status = 404, body = ErrorBody, description = "Plan atau anggota tidak ada / bukan milik Anda"),
        (status = 422, body = ErrorBody, description = "VALIDATION_FAILED; nama host mengikuti nama akun"),
    )
)]
pub async fn rename_member(
    State(state): State<AppState>,
    user: CurrentUser,
    ApiPath((plan_id, member_id)): ApiPath<(Uuid, Uuid)>,
    ApiJson(input): ApiJson<MemberName>,
) -> AppResult<Json<FamilyPlan>> {
    let mut tx = state.db.begin().await?;
    lock_plan(&mut tx, &user, plan_id).await?;
    let is_host = member(&mut tx, plan_id, member_id).await?;
    let name = service::validate_member_name(input.display_name).map_err(AppError::Validation)?;
    if is_host {
        return Err(field(
            "display_name",
            "Nama host mengikuti nama akun. Ubah lewat profil.",
        ));
    }
    sqlx::query("UPDATE family_plan_members SET display_name = $2 WHERE id = $1")
        .bind(member_id)
        .bind(name)
        .execute(&mut *tx)
        .await?;
    tx.commit().await?;
    Ok(Json(one(&state.db, &user, plan_id).await?))
}

#[utoipa::path(
    delete, path = "/family-plans/{plan_id}/members/{member_id}", tag = "family-plans",
    operation_id = "removeFamilyPlanMember",
    params(("plan_id" = Uuid, Path, description = "ID plan"), ("member_id" = Uuid, Path, description = "ID anggota")),
    responses(
        (status = 204, description = "Slot dikosongkan; status bayarnya ikut terhapus"),
        (status = 401, body = ErrorBody, description = "Token tidak ada/tidak valid (AUTH-003)"),
        (status = 404, body = ErrorBody, description = "Plan atau anggota tidak ada / bukan milik Anda"),
        (status = 409, body = ErrorBody, description = "HOST_SLOT: slot host tidak bisa dikosongkan"),
    )
)]
pub async fn remove_member(
    State(state): State<AppState>,
    user: CurrentUser,
    ApiPath((plan_id, member_id)): ApiPath<(Uuid, Uuid)>,
) -> AppResult<StatusCode> {
    let mut tx = state.db.begin().await?;
    lock_plan(&mut tx, &user, plan_id).await?;
    if member(&mut tx, plan_id, member_id).await? {
        return Err(conflict(
            "HOST_SLOT",
            "Slot host tidak bisa dikosongkan. Hapus plan bila tidak dipakai lagi.",
        ));
    }
    // family_plan_payments ikut terhapus lewat ON DELETE CASCADE (FAM-006).
    sqlx::query("DELETE FROM family_plan_members WHERE id = $1")
        .bind(member_id)
        .execute(&mut *tx)
        .await?;
    tx.commit().await?;
    Ok(StatusCode::NO_CONTENT)
}
