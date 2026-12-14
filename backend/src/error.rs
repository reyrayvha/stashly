//! Bentuk error seragam `{"code", "message", "fields?"}` — AUTH-030.

use std::collections::BTreeMap;

use axum::{
    Json,
    http::StatusCode,
    response::{IntoResponse, Response},
};
use serde::Serialize;
use utoipa::ToSchema;

#[derive(Debug, Serialize, ToSchema)]
pub struct ErrorBody {
    /// Kode stabil untuk klien, mis. `NOT_FOUND`.
    #[schema(value_type = ErrorCode)]
    pub code: &'static str,
    /// Pesan berbahasa Indonesia untuk ditampilkan.
    pub message: String,
    /// Field → pesan, hanya untuk `VALIDATION_FAILED`.
    #[serde(skip_serializing_if = "Option::is_none")]
    #[schema(nullable = false)]
    pub fields: Option<BTreeMap<String, String>>,
}

/// Hanya untuk dokumentasi OpenAPI: daftar kode yang dijanjikan kontrak (`Error.code`).
#[derive(ToSchema)]
#[schema(rename_all = "SCREAMING_SNAKE_CASE")]
#[allow(dead_code)]
pub enum ErrorCode {
    Unauthenticated,
    NotFound,
    ValidationFailed,
    InsufficientSaved,
    AlreadyReversed,
    EntryIsReversal,
    GoalArchived,
    PaymentLabelLooksSensitive,
    InviteNotFound,
    VaultFull,
    VaultArchived,
    OwnerCannotLeave,
    NotEntryOwner,
    NotVaultOwner,
    PlanFull,
    HostSlot,
    SlotsInUse,
    SubscriptionAlreadyLinked,
    HostAlwaysPaid,
    PeriodNotCurrent,
    Unavailable,
    Internal,
}

#[derive(Debug, thiserror::Error)]
pub enum AppError {
    #[error("unauthenticated")]
    Unauthenticated,
    /// Tidak ada, atau bukan milik pengguna (AUTH-031).
    #[error("not found")]
    NotFound,
    #[error("validation failed")]
    Validation(BTreeMap<String, String>),
    /// Konflik status bisnis, mis. `INSUFFICIENT_SAVED`, `VAULT_FULL`.
    #[error("{code}")]
    Conflict {
        status: StatusCode,
        code: &'static str,
        message: String,
    },
    #[error("database unavailable")]
    Unavailable,
    #[error("{0}")]
    Internal(String),
}

impl From<sqlx::Error> for AppError {
    fn from(e: sqlx::Error) -> Self {
        match e {
            sqlx::Error::RowNotFound => AppError::NotFound,
            other => AppError::Internal(other.to_string()),
        }
    }
}

impl AppError {
    fn parts(self) -> (StatusCode, ErrorBody) {
        let body = |code, message: &str| ErrorBody {
            code,
            message: message.to_string(),
            fields: None,
        };
        match self {
            AppError::Unauthenticated => (
                StatusCode::UNAUTHORIZED,
                body("UNAUTHENTICATED", "Sesi berakhir. Silakan masuk lagi."),
            ),
            AppError::NotFound => (
                StatusCode::NOT_FOUND,
                body("NOT_FOUND", "Data tidak ditemukan."),
            ),
            AppError::Validation(fields) => (
                StatusCode::UNPROCESSABLE_ENTITY,
                ErrorBody {
                    code: "VALIDATION_FAILED",
                    message: "Periksa kembali isian Anda.".into(),
                    fields: Some(fields),
                },
            ),
            AppError::Conflict {
                status,
                code,
                message,
            } => (status, body(code, &message)),
            AppError::Unavailable => (
                StatusCode::SERVICE_UNAVAILABLE,
                body(
                    "UNAVAILABLE",
                    "Layanan sedang tidak tersedia. Coba lagi sebentar.",
                ),
            ),
            AppError::Internal(e) => {
                tracing::error!(error = %e, "internal error");
                (
                    StatusCode::INTERNAL_SERVER_ERROR,
                    body("INTERNAL", "Terjadi kesalahan. Coba lagi."),
                )
            }
        }
    }
}

impl IntoResponse for AppError {
    fn into_response(self) -> Response {
        let (status, body) = self.parts();
        (status, Json(body)).into_response()
    }
}

pub type AppResult<T> = Result<T, AppError>;
