//! Status bayar anggota untuk periode berjalan. FAM-021, FAM-022.
//!
//! Klien mengirim status tujuan (idempoten). Baris `family_plan_payments` hanya dibuat saat host
//! mengetuk; periode baru tidak butuh job karena anggota tanpa baris dihitung `unpaid` (FAM-023).

use axum::{Json, Router, extract::State, routing::put};
use chrono::Utc;
use serde::Deserialize;
use utoipa::ToSchema;
use uuid::Uuid;

use super::{
    FamilyPlan, conflict,
    members::{lock_plan, member},
    one, service,
};
use crate::{
    AppState,
    auth::CurrentUser,
    authz::ApiPath,
    error::{AppError, AppResult, ErrorBody},
    extract::ApiJson,
};

pub fn routes() -> Router<AppState> {
    Router::new().route(
        "/family-plans/{plan_id}/members/{member_id}/payments/{period}",
        put(set_payment_status),
    )
}

/// Body ubah status. Divalidasi manual supaya salahnya per field.
#[derive(Debug, Deserialize, ToSchema)]
pub struct PaymentInput {
    /// `paid` atau `unpaid`.
    #[schema(required = true, nullable = false, example = "paid")]
    pub status: Option<String>,
}

#[utoipa::path(
    put, path = "/family-plans/{plan_id}/members/{member_id}/payments/{period}", tag = "family-plans",
    operation_id = "setPaymentStatus",
    params(
        ("plan_id" = Uuid, Path, description = "ID plan"),
        ("member_id" = Uuid, Path, description = "ID anggota"),
        ("period" = String, Path, description = "Periode YYYY-MM; harus periode berjalan di zona host"),
    ),
    request_body = PaymentInput,
    responses(
        (status = 200, description = "Status diatur; plan terbaru", body = FamilyPlan),
        (status = 401, body = ErrorBody, description = "Token tidak ada/tidak valid (AUTH-003)"),
        (status = 404, body = ErrorBody, description = "Plan atau anggota tidak ada / bukan milik Anda"),
        (status = 409, body = ErrorBody, description = "HOST_ALWAYS_PAID: status host tidak bisa diubah"),
        (status = 422, body = ErrorBody, description = "VALIDATION_FAILED: status salah, atau periode bukan yang berjalan"),
    )
)]
pub async fn set_payment_status(
    State(state): State<AppState>,
    user: CurrentUser,
    ApiPath((plan_id, member_id, period)): ApiPath<(Uuid, Uuid, String)>,
    ApiJson(input): ApiJson<PaymentInput>,
) -> AppResult<Json<FamilyPlan>> {
    let mut tx = state.db.begin().await?;
    lock_plan(&mut tx, &user, plan_id).await?;
    let is_host = member(&mut tx, plan_id, member_id).await?;
    let status = service::parse_status(input.status.as_deref()).map_err(AppError::Validation)?;
    // Periode berjalan dihitung di dalam transaksi, setelah kunci, supaya pergantian bulan
    // di tengah permintaan tidak menulis ke periode yang sudah lewat.
    service::check_period(&period, &service::current_period(user.tz, Utc::now()))
        .map_err(AppError::Validation)?;
    if is_host {
        return Err(conflict(
            "HOST_ALWAYS_PAID",
            "Host selalu berstatus lunas dan tidak bisa diubah.",
        ));
    }
    sqlx::query(
        "INSERT INTO family_plan_payments (member_id, period, status) VALUES ($1, $2, $3)
         ON CONFLICT (member_id, period) DO UPDATE SET status = EXCLUDED.status, updated_at = now()",
    )
    .bind(member_id)
    .bind(&period)
    .bind(status)
    .execute(&mut *tx)
    .await?;
    tx.commit().await?;
    Ok(Json(one(&state.db, &user, plan_id).await?))
}
