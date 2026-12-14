//! `GET /v1/healthz` — AUTH-032.

use axum::{Json, Router, extract::State, routing::get};
use serde::Serialize;
use utoipa::ToSchema;

use crate::{
    AppState,
    error::{AppError, AppResult},
};

#[derive(Serialize, ToSchema)]
pub struct Health {
    pub status: &'static str,
}

pub fn routes() -> Router<AppState> {
    Router::new().route("/healthz", get(healthz))
}

/// Cek server dan koneksi database. Tanpa auth.
#[utoipa::path(
    get,
    path = "/healthz",
    tag = "system",
    security(()),
    responses(
        (status = 200, description = "OK", body = Health),
        (status = 503, description = "Database tidak terjangkau", body = crate::error::ErrorBody),
    )
)]
pub async fn healthz(State(state): State<AppState>) -> AppResult<Json<Health>> {
    sqlx::query("SELECT 1")
        .execute(&state.db)
        .await
        .map_err(|e| {
            tracing::warn!(error = %e, "healthz: database tidak terjangkau");
            AppError::Unavailable
        })?;
    Ok(Json(Health { status: "ok" }))
}
