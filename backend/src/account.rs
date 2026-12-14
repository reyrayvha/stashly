//! `DELETE /v1/me` — hapus akun (AUTH-020, AUTH-021). Wajib untuk Google Play.
//!
//! Semuanya dalam SATU transaksi:
//! 1. Brankas: bila pengguna owner, owner dipindah ke anggota paling lama bergabung, atau
//!    brankas diarsipkan bila tidak ada anggota lain (AUTH-021).
//! 2. `vault_deposits.user_id` dikosongkan: ledger grup tetap utuh, tampil "Anggota terhapus".
//! 3. `firebase_uid` dicatat di `pending_firebase_deletions` (dipakai T000-31 / AUTH-022).
//! 4. `DELETE FROM users`: tabel lain ikut terhapus lewat `ON DELETE CASCADE`.
//!
//! Baris `vaults` dikunci (urut `id`) sebelum peran dibaca, supaya dua anggota yang menghapus
//! akun bersamaan tidak meninggalkan brankas berisi anggota tanpa owner.

use std::collections::BTreeMap;

use axum::{extract::State, http::StatusCode};
use serde::Deserialize;
use sqlx::{PgPool, Postgres, Transaction};
use utoipa::ToSchema;
use uuid::Uuid;

use crate::{
    AppState,
    auth::CurrentUser,
    error::{AppError, AppResult, ErrorBody},
    extract::ApiJson,
};

pub const CONFIRM_WORD: &str = "HAPUS";

#[derive(Debug, Deserialize, ToSchema)]
pub struct DeleteMe {
    /// Divalidasi manual supaya salah ketik jadi `fields.confirm`.
    #[schema(value_type = Confirm)]
    pub confirm: String,
}

/// Hanya untuk dokumentasi OpenAPI (`enum: [HAPUS]`).
#[derive(ToSchema)]
#[allow(dead_code)]
pub enum Confirm {
    #[schema(rename = "HAPUS")]
    Hapus,
}

#[utoipa::path(
    delete, path = "/me", tag = "me", operation_id = "deleteMe",
    request_body = DeleteMe,
    responses(
        (status = 204, description = "Akun dan data terhapus"),
        (status = 401, body = ErrorBody, description = "Token tidak ada/tidak valid (AUTH-003)"),
        (status = 422, body = ErrorBody, description = "Konfirmasi bukan HAPUS"),
    )
)]
pub async fn delete_me(
    State(state): State<AppState>,
    user: CurrentUser,
    ApiJson(input): ApiJson<DeleteMe>,
) -> AppResult<StatusCode> {
    if input.confirm != CONFIRM_WORD {
        return Err(AppError::Validation(BTreeMap::from([(
            "confirm".to_string(),
            format!("Ketik {CONFIRM_WORD} untuk konfirmasi."),
        )])));
    }
    delete_account(&state.db, &user).await?;
    Ok(StatusCode::NO_CONTENT)
}

pub async fn delete_account(db: &PgPool, user: &CurrentUser) -> AppResult<()> {
    let mut tx = db.begin().await?;

    let vault_ids: Vec<Uuid> = sqlx::query_scalar(
        "SELECT vault_id FROM vault_members WHERE user_id = $1 ORDER BY vault_id",
    )
    .bind(user.id)
    .fetch_all(&mut *tx)
    .await?;
    for vault_id in vault_ids {
        sqlx::query("SELECT 1 FROM vaults WHERE id = $1 FOR UPDATE")
            .bind(vault_id)
            .execute(&mut *tx)
            .await?;
        hand_over_vault(&mut tx, vault_id, user.id).await?;
    }

    sqlx::query("UPDATE vault_deposits SET user_id = NULL WHERE user_id = $1")
        .bind(user.id)
        .execute(&mut *tx)
        .await?;
    sqlx::query(
        "INSERT INTO pending_firebase_deletions (firebase_uid) VALUES ($1) ON CONFLICT DO NOTHING",
    )
    .bind(&user.firebase_uid)
    .execute(&mut *tx)
    .await?;
    sqlx::query("DELETE FROM users WHERE id = $1")
        .bind(user.id)
        .execute(&mut *tx)
        .await?;

    tx.commit().await?;
    Ok(())
}

/// AUTH-021. Peran dibaca ULANG setelah baris brankas terkunci (bisa berubah selagi menunggu).
async fn hand_over_vault(
    tx: &mut Transaction<'_, Postgres>,
    vault_id: Uuid,
    user_id: Uuid,
) -> AppResult<()> {
    let role: Option<String> =
        sqlx::query_scalar("SELECT role FROM vault_members WHERE vault_id = $1 AND user_id = $2")
            .bind(vault_id)
            .bind(user_id)
            .fetch_optional(&mut **tx)
            .await?;
    // Anggota biasa (atau sudah keluar): keanggotaannya ikut terhapus oleh CASCADE.
    if role.as_deref() != Some("owner") {
        return Ok(());
    }

    let next: Option<Uuid> = sqlx::query_scalar(
        "SELECT user_id FROM vault_members WHERE vault_id = $1 AND user_id <> $2
         ORDER BY joined_at, user_id LIMIT 1",
    )
    .bind(vault_id)
    .bind(user_id)
    .fetch_optional(&mut **tx)
    .await?;

    match next {
        Some(next) => {
            // Hapus dulu baris owner lama: indeks unik parsial hanya mengizinkan satu owner.
            sqlx::query("DELETE FROM vault_members WHERE vault_id = $1 AND user_id = $2")
                .bind(vault_id)
                .bind(user_id)
                .execute(&mut **tx)
                .await?;
            sqlx::query(
                "UPDATE vault_members SET role = 'owner' WHERE vault_id = $1 AND user_id = $2",
            )
            .bind(vault_id)
            .bind(next)
            .execute(&mut **tx)
            .await?;
        }
        None => {
            sqlx::query(
                "UPDATE vaults SET archived_at = COALESCE(archived_at, now()) WHERE id = $1",
            )
            .bind(vault_id)
            .execute(&mut **tx)
            .await?;
        }
    }
    Ok(())
}
