//! `POST /v1/me/devices`, `DELETE /v1/me/devices/{fcm_token}` — AUTH-010, AUTH-011.

use std::collections::BTreeMap;

use axum::{
    Router,
    extract::State,
    http::StatusCode,
    routing::{delete, post},
};
use serde::Deserialize;
use utoipa::ToSchema;
use uuid::Uuid;

use crate::{
    AppState,
    auth::CurrentUser,
    authz::ApiPath,
    error::{AppError, AppResult, ErrorBody},
    extract::ApiJson,
};

pub const TOKEN_MIN: usize = 10;
/// Token FCM asli ±160 karakter; batas ini hanya mencegah string raksasa.
pub const TOKEN_MAX: usize = 4096;
pub const PLATFORMS: [&str; 2] = ["android", "ios"];

#[derive(Debug, Deserialize, ToSchema)]
pub struct DeviceRegister {
    #[schema(min_length = 10, max_length = 4096)]
    pub fcm_token: String,
    /// Divalidasi manual (bukan enum serde) supaya salah isi tetap jadi `fields.platform`.
    #[schema(value_type = Platform)]
    pub platform: String,
}

/// Hanya untuk dokumentasi OpenAPI (`enum: [android, ios]`).
#[derive(ToSchema)]
#[schema(rename_all = "lowercase")]
#[allow(dead_code)]
pub enum Platform {
    Android,
    Ios,
}

pub fn routes() -> Router<AppState> {
    Router::new()
        .route("/me/devices", post(register_device))
        .route("/me/devices/{fcm_token}", delete(unregister_device))
}

#[utoipa::path(
    post, path = "/me/devices", tag = "me", operation_id = "registerDevice",
    request_body = DeviceRegister,
    responses(
        (status = 204, description = "Tersimpan"),
        (status = 401, body = ErrorBody, description = "Token tidak ada/tidak valid (AUTH-003)"),
        (status = 422, body = ErrorBody, description = "Input tidak valid"),
    )
)]
pub async fn register_device(
    State(state): State<AppState>,
    user: CurrentUser,
    ApiJson(input): ApiJson<DeviceRegister>,
) -> AppResult<StatusCode> {
    validate(&input)?;
    // Token unik global: HP yang dipakai login akun lain memindahkan tokennya ke akun itu,
    // supaya push akun lama tidak lagi sampai ke HP ini (AUTH-010).
    sqlx::query(
        "INSERT INTO devices (id, user_id, fcm_token, platform) VALUES ($1, $2, $3, $4)
         ON CONFLICT (fcm_token) DO UPDATE
             SET user_id = EXCLUDED.user_id, platform = EXCLUDED.platform, last_seen_at = now()",
    )
    .bind(Uuid::now_v7())
    .bind(user.id)
    .bind(&input.fcm_token)
    .bind(&input.platform)
    .execute(&state.db)
    .await?;
    Ok(StatusCode::NO_CONTENT)
}

#[utoipa::path(
    delete, path = "/me/devices/{fcm_token}", tag = "me", operation_id = "unregisterDevice",
    params(("fcm_token" = String, Path)),
    responses(
        (status = 204, description = "Terhapus (idempoten)"),
        (status = 401, body = ErrorBody, description = "Token tidak ada/tidak valid (AUTH-003)"),
    )
)]
pub async fn unregister_device(
    State(state): State<AppState>,
    user: CurrentUser,
    ApiPath(fcm_token): ApiPath<String>,
) -> AppResult<StatusCode> {
    // Hanya token milik pengguna ini yang dihapus. Token milik akun lain atau yang tidak ada
    // tetap dibalas 204, supaya keberadaannya tidak terbaca (AUTH-011, AUTH-031).
    sqlx::query("DELETE FROM devices WHERE fcm_token = $1 AND user_id = $2")
        .bind(&fcm_token)
        .bind(user.id)
        .execute(&state.db)
        .await?;
    Ok(StatusCode::NO_CONTENT)
}

pub fn validate(input: &DeviceRegister) -> Result<(), AppError> {
    let mut errors = BTreeMap::new();
    let len = input.fcm_token.chars().count();
    if !(TOKEN_MIN..=TOKEN_MAX).contains(&len) || input.fcm_token.trim() != input.fcm_token {
        errors.insert("fcm_token".into(), "Token perangkat tidak valid.".into());
    }
    if !PLATFORMS.contains(&input.platform.as_str()) {
        errors.insert("platform".into(), "Platform harus android atau ios.".into());
    }
    if errors.is_empty() {
        Ok(())
    } else {
        Err(AppError::Validation(errors))
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn dev(token: &str, platform: &str) -> DeviceRegister {
        DeviceRegister {
            fcm_token: token.into(),
            platform: platform.into(),
        }
    }

    fn fields(input: DeviceRegister) -> Vec<String> {
        match validate(&input) {
            Err(AppError::Validation(f)) => f.into_keys().collect(),
            other => panic!("harus gagal: {other:?}"),
        }
    }

    #[test]
    fn auth_010_accepts_real_looking_tokens() {
        let token = "dQw4w9WgXcQ:APA91bH-x_Yz0123456789abcdef";
        assert!(validate(&dev(token, "android")).is_ok());
        assert!(validate(&dev(token, "ios")).is_ok());
        assert!(validate(&dev(&"a".repeat(TOKEN_MAX), "android")).is_ok());
    }

    #[test]
    fn auth_010_rejects_bad_token_and_platform() {
        assert_eq!(fields(dev("pendek", "android")), ["fcm_token"]);
        assert_eq!(
            fields(dev(&"a".repeat(TOKEN_MAX + 1), "android")),
            ["fcm_token"]
        );
        assert_eq!(fields(dev(" tokenberspasi123 ", "android")), ["fcm_token"]);
        assert_eq!(fields(dev("token-valid-123", "Android")), ["platform"]);
        assert_eq!(fields(dev("x", "web")), ["fcm_token", "platform"]);
    }
}
