//! `GET/PATCH /v1/me` — profil pengguna (AUTH-004, AUTH-006, AUTH-007).

use std::collections::BTreeMap;

use axum::{Json, Router, extract::State, routing::get};
use serde::{Deserialize, Serialize};
use utoipa::ToSchema;
use uuid::Uuid;

use crate::{
    AppState,
    auth::CurrentUser,
    error::{AppError, AppResult, ErrorBody},
    extract::ApiJson,
    time::parse_tz,
};

pub const DISPLAY_NAME_MAX: usize = 24;

#[derive(Debug, Serialize, ToSchema, sqlx::FromRow)]
pub struct Me {
    pub id: Uuid,
    pub display_name: String,
    pub email: Option<String>,
    /// Nama zona IANA, mis. `Asia/Jakarta`.
    pub tz: String,
    pub notify_enabled: bool,
}

/// Semua field opsional; yang tidak dikirim (atau `null`) tidak diubah.
#[derive(Debug, Default, Deserialize, ToSchema)]
pub struct MeUpdate {
    #[schema(min_length = 1, max_length = 24, nullable = false)]
    pub display_name: Option<String>,
    #[schema(nullable = false)]
    pub tz: Option<String>,
    #[schema(nullable = false)]
    pub notify_enabled: Option<bool>,
}

pub fn routes() -> Router<AppState> {
    Router::new().route(
        "/me",
        get(get_me)
            .patch(update_me)
            .delete(crate::account::delete_me),
    )
}

#[utoipa::path(
    get, path = "/me", tag = "me", operation_id = "getMe",
    responses(
        (status = 200, body = Me),
        (status = 401, body = ErrorBody, description = "Token tidak ada/tidak valid (AUTH-003)"),
    )
)]
pub async fn get_me(State(state): State<AppState>, user: CurrentUser) -> AppResult<Json<Me>> {
    let me = sqlx::query_as::<_, Me>(
        "SELECT id, display_name, email, tz, notify_enabled FROM users WHERE id = $1",
    )
    .bind(user.id)
    .fetch_one(&state.db)
    .await?;
    Ok(Json(me))
}

#[utoipa::path(
    patch, path = "/me", tag = "me", operation_id = "updateMe",
    request_body = MeUpdate,
    responses(
        (status = 200, body = Me),
        (status = 401, body = ErrorBody, description = "Token tidak ada/tidak valid (AUTH-003)"),
        (status = 422, body = ErrorBody, description = "Input tidak valid"),
    )
)]
pub async fn update_me(
    State(state): State<AppState>,
    user: CurrentUser,
    ApiJson(input): ApiJson<MeUpdate>,
) -> AppResult<Json<Me>> {
    let input = validate(input)?;
    let mut tx = state.db.begin().await?;
    let me = sqlx::query_as::<_, Me>(
        "UPDATE users SET
             display_name   = COALESCE($2, display_name),
             tz             = COALESCE($3, tz),
             notify_enabled = COALESCE($4, notify_enabled)
         WHERE id = $1
         RETURNING id, display_name, email, tz, notify_enabled",
    )
    .bind(user.id)
    .bind(input.display_name)
    .bind(input.tz)
    .bind(input.notify_enabled)
    .fetch_one(&mut *tx)
    .await?;
    // SUB-027: pengingat yang belum terkirim mengikuti zona baru.
    if let Some(tz) = parse_tz(&me.tz)
        && tz != user.tz
    {
        crate::subscriptions::reschedule_for_tz(&mut tx, user.id, tz, chrono::Utc::now()).await?;
    }
    tx.commit().await?;
    Ok(Json(me))
}

/// AUTH-006: `display_name` 1–24 karakter (setelah spasi di tepi dibuang), `tz` nama IANA valid.
pub fn validate(mut input: MeUpdate) -> Result<MeUpdate, AppError> {
    let mut errors = BTreeMap::new();
    if let Some(name) = input.display_name.take() {
        let name = name.trim().to_string();
        match name.chars().count() {
            0 => {
                errors.insert("display_name".into(), "Nama tidak boleh kosong.".into());
            }
            n if n > DISPLAY_NAME_MAX => {
                errors.insert(
                    "display_name".into(),
                    format!("Nama maksimal {DISPLAY_NAME_MAX} karakter."),
                );
            }
            _ => input.display_name = Some(name),
        }
    }
    if let Some(tz) = &input.tz
        && parse_tz(tz).is_none()
    {
        errors.insert("tz".into(), "Zona waktu tidak dikenal.".into());
    }
    if errors.is_empty() {
        Ok(input)
    } else {
        Err(AppError::Validation(errors))
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn fields(input: MeUpdate) -> Vec<String> {
        match validate(input) {
            Err(AppError::Validation(f)) => f.into_keys().collect(),
            other => panic!("harus gagal validasi: {other:?}"),
        }
    }

    #[test]
    fn auth_006_display_name_is_trimmed_and_limited_to_24_chars() {
        let ok = validate(MeUpdate {
            display_name: Some("  Nadia  ".into()),
            ..Default::default()
        })
        .unwrap();
        assert_eq!(ok.display_name.as_deref(), Some("Nadia"));

        let exactly_24 = "a".repeat(24);
        assert!(
            validate(MeUpdate {
                display_name: Some(exactly_24),
                ..Default::default()
            })
            .is_ok()
        );

        for bad in ["", "   ", &"a".repeat(25)] {
            let input = MeUpdate {
                display_name: Some(bad.into()),
                ..Default::default()
            };
            assert_eq!(fields(input), ["display_name"], "{bad:?}");
        }
    }

    #[test]
    fn auth_006_display_name_counts_characters_not_bytes() {
        // 24 karakter beraksen = >24 byte, tetap valid.
        let name = "é".repeat(24);
        assert!(
            validate(MeUpdate {
                display_name: Some(name),
                ..Default::default()
            })
            .is_ok()
        );
    }

    #[test]
    fn auth_006_tz_must_be_iana_name() {
        assert!(
            validate(MeUpdate {
                tz: Some("Asia/Makassar".into()),
                ..Default::default()
            })
            .is_ok()
        );
        let input = MeUpdate {
            tz: Some("WITA".into()),
            display_name: Some(String::new()),
            ..Default::default()
        };
        assert_eq!(fields(input), ["display_name", "tz"]);
    }
}
