//! Setoran brankas, pembatalan milik sendiri, dan ledger transparan. VLT-010..013.
//!
//! Ledger append-only: koreksi = baris `reversal`, tidak pernah UPDATE/DELETE, dan hanya
//! pemilik setoran yang boleh membatalkan (owner brankas pun tidak, VLT-013). Setiap penulisan
//! mengunci baris `vaults` supaya tidak berbalapan dengan arsip, keluar, atau pembatalan ganda.

use axum::{
    Json, Router,
    extract::{Query, State},
    http::StatusCode,
    routing::{get, post},
};
use chrono::{DateTime, Utc};
use serde::Deserialize;
use utoipa::ToSchema;
use uuid::Uuid;

use super::service::validate_deposit;
use super::{VaultDetail, detail, err, lock_member, push};
use crate::{
    AppState,
    auth::CurrentUser,
    authz::ApiPath,
    error::{AppError, AppResult, ErrorBody},
    extract::ApiJson,
    goals::{
        entries::{LedgerEntry, LedgerPage},
        service::{PAGE_SIZE, decode_cursor, encode_cursor},
    },
};

pub fn routes() -> Router<AppState> {
    Router::new()
        .route(
            "/vaults/{vault_id}/entries",
            get(list_entries).post(create_entry),
        )
        .route(
            "/vaults/{vault_id}/entries/{entry_id}/reverse",
            post(reverse_entry),
        )
}

/// Body `POST /vaults/{id}/entries`. Divalidasi manual supaya salahnya per field (`fields`).
#[derive(Debug, Deserialize, ToSchema)]
pub struct VaultEntryInput {
    #[schema(
        required = true,
        nullable = false,
        minimum = 1,
        maximum = 1_000_000_000_i64
    )]
    pub amount: Option<i64>,
    #[schema(max_length = 80)]
    pub note: Option<String>,
}

fn archived() -> AppError {
    err(
        StatusCode::CONFLICT,
        "VAULT_ARCHIVED",
        "Brankas sudah diarsipkan dan hanya bisa dibaca.",
    )
}

#[utoipa::path(
    post, path = "/vaults/{vault_id}/entries", tag = "vaults", operation_id = "createVaultEntry",
    params(("vault_id" = Uuid, Path, description = "ID brankas")),
    request_body = VaultEntryInput,
    responses(
        (status = 201, description = "Tercatat atas nama saya; mengembalikan brankas terbaru", body = VaultDetail),
        (status = 401, body = ErrorBody, description = "Token tidak ada/tidak valid (AUTH-003)"),
        (status = 404, body = ErrorBody, description = "Tidak ada atau bukan anggota"),
        (status = 409, body = ErrorBody, description = "VAULT_ARCHIVED"),
        (status = 422, body = ErrorBody, description = "VALIDATION_FAILED"),
    )
)]
pub async fn create_entry(
    State(state): State<AppState>,
    user: CurrentUser,
    ApiPath(vault_id): ApiPath<Uuid>,
    ApiJson(input): ApiJson<VaultEntryInput>,
) -> AppResult<(StatusCode, Json<VaultDetail>)> {
    let mut tx = state.db.begin().await?;
    let (_, is_archived) = lock_member(&mut tx, vault_id, &user).await?;
    if is_archived {
        return Err(archived());
    }
    let (amount, note) =
        validate_deposit(input.amount, input.note).map_err(AppError::Validation)?;
    let deposit_id = Uuid::now_v7();
    sqlx::query(
        "INSERT INTO vault_deposits (id, vault_id, user_id, kind, amount, note)
         VALUES ($1, $2, $3, 'deposit', $4, $5)",
    )
    .bind(deposit_id)
    .bind(vault_id)
    .bind(user.id)
    .bind(amount)
    .bind(note)
    .execute(&mut *tx)
    .await?;
    // Outbox satu transaksi dengan setoran (ADR-0004): tercatat bersama atau tidak sama sekali.
    push::enqueue_deposit(&mut tx, vault_id, deposit_id, user.id).await?;
    push::enqueue_reached_if_needed(&mut tx, vault_id).await?;
    tx.commit().await?;
    Ok((
        StatusCode::CREATED,
        Json(detail(&state.db, &user, vault_id).await?),
    ))
}

#[utoipa::path(
    post, path = "/vaults/{vault_id}/entries/{entry_id}/reverse", tag = "vaults",
    operation_id = "reverseVaultEntry",
    params(("vault_id" = Uuid, Path, description = "ID brankas"), ("entry_id" = Uuid, Path, description = "ID entri ledger")),
    responses(
        (status = 201, description = "Dibatalkan; mengembalikan brankas terbaru", body = VaultDetail),
        (status = 401, body = ErrorBody, description = "Token tidak ada/tidak valid (AUTH-003)"),
        (status = 403, body = ErrorBody, description = "NOT_ENTRY_OWNER: setoran milik anggota lain (VLT-011)"),
        (status = 404, body = ErrorBody, description = "Brankas atau entri tidak ada / bukan anggota"),
        (status = 409, body = ErrorBody, description = "ALREADY_REVERSED, ENTRY_IS_REVERSAL, atau VAULT_ARCHIVED"),
    )
)]
pub async fn reverse_entry(
    State(state): State<AppState>,
    user: CurrentUser,
    ApiPath((vault_id, entry_id)): ApiPath<(Uuid, Uuid)>,
) -> AppResult<(StatusCode, Json<VaultDetail>)> {
    let mut tx = state.db.begin().await?;
    let (_, is_archived) = lock_member(&mut tx, vault_id, &user).await?;
    if is_archived {
        return Err(archived());
    }
    // Entri dicari dengan vault_id juga: entri brankas lain → 404.
    let entry: Option<(String, i64, Option<Uuid>)> = sqlx::query_as(
        "SELECT kind, amount, user_id FROM vault_deposits WHERE id = $1 AND vault_id = $2",
    )
    .bind(entry_id)
    .bind(vault_id)
    .fetch_optional(&mut *tx)
    .await?;
    let (kind, amount, owner) = entry.ok_or(AppError::NotFound)?;
    if owner != Some(user.id) {
        return Err(err(
            StatusCode::FORBIDDEN,
            "NOT_ENTRY_OWNER",
            "Hanya penyetor yang bisa membatalkan setorannya.",
        ));
    }
    if kind == "reversal" {
        return Err(err(
            StatusCode::CONFLICT,
            "ENTRY_IS_REVERSAL",
            "Pembatalan tidak bisa dibatalkan lagi.",
        ));
    }
    let already: bool =
        sqlx::query_scalar("SELECT EXISTS (SELECT 1 FROM vault_deposits WHERE reverses_id = $1)")
            .bind(entry_id)
            .fetch_one(&mut *tx)
            .await?;
    if already {
        return Err(err(
            StatusCode::CONFLICT,
            "ALREADY_REVERSED",
            "Setoran ini sudah dibatalkan.",
        ));
    }
    sqlx::query(
        "INSERT INTO vault_deposits (id, vault_id, user_id, kind, amount, reverses_id)
         VALUES ($1, $2, $3, 'reversal', $4, $5)",
    )
    .bind(Uuid::now_v7())
    .bind(vault_id)
    .bind(user.id)
    .bind(amount)
    .bind(entry_id)
    .execute(&mut *tx)
    .await?;
    tx.commit().await?;
    Ok((
        StatusCode::CREATED,
        Json(detail(&state.db, &user, vault_id).await?),
    ))
}

#[derive(Debug, Deserialize)]
pub struct PageQuery {
    cursor: Option<String>,
}

#[derive(sqlx::FromRow)]
struct Row {
    id: Uuid,
    kind: String,
    amount: i64,
    note: Option<String>,
    occurred_at: DateTime<Utc>,
    reversed: bool,
    reverses_id: Option<Uuid>,
    user_id: Option<Uuid>,
    author_name: Option<String>,
}

#[utoipa::path(
    get, path = "/vaults/{vault_id}/entries", tag = "vaults", operation_id = "listVaultEntries",
    params(("vault_id" = Uuid, Path, description = "ID brankas"), ("cursor" = Option<String>, Query, description = "Dari `next_cursor` halaman sebelumnya")),
    responses(
        (status = 200, description = "Terbaru dulu, 20 per halaman; `author_name` null = Anggota terhapus", body = LedgerPage),
        (status = 401, body = ErrorBody, description = "Token tidak ada/tidak valid (AUTH-003)"),
        (status = 404, body = ErrorBody, description = "Tidak ada atau bukan anggota (VLT-008)"),
        (status = 422, body = ErrorBody, description = "Cursor tidak valid"),
    )
)]
pub async fn list_entries(
    State(state): State<AppState>,
    user: CurrentUser,
    ApiPath(vault_id): ApiPath<Uuid>,
    Query(q): Query<PageQuery>,
) -> AppResult<Json<LedgerPage>> {
    // Anggota boleh membaca ledger brankas yang diarsipkan; bukan anggota → 404.
    crate::authz::vault_role(&state.db, vault_id, &user).await?;

    let after = match q.cursor.as_deref() {
        None => None,
        Some(c) => Some(
            decode_cursor(c)
                .and_then(|(micros, id)| {
                    Some((DateTime::<Utc>::from_timestamp_micros(micros)?, id))
                })
                .ok_or_else(|| {
                    AppError::Validation(
                        [("cursor".to_string(), "Cursor tidak valid.".to_string())].into(),
                    )
                })?,
        ),
    };
    let (after_at, after_id) = after.unzip();

    // Dijoin ke users (bukan vault_members) supaya mantan anggota tetap bernama; akun terhapus → NULL.
    let mut rows: Vec<Row> = sqlx::query_as(
        "SELECT d.id, d.kind, d.amount, d.note, d.occurred_at, d.reverses_id, d.user_id,
                u.display_name AS author_name,
                EXISTS (SELECT 1 FROM vault_deposits r WHERE r.reverses_id = d.id) AS reversed
         FROM vault_deposits d LEFT JOIN users u ON u.id = d.user_id
         WHERE d.vault_id = $1
           AND ($2::timestamptz IS NULL OR (d.occurred_at, d.id) < ($2, $3))
         ORDER BY d.occurred_at DESC, d.id DESC
         LIMIT $4",
    )
    .bind(vault_id)
    .bind(after_at)
    .bind(after_id)
    .bind(PAGE_SIZE + 1)
    .fetch_all(&state.db)
    .await?;

    let more = rows.len() as i64 > PAGE_SIZE;
    rows.truncate(PAGE_SIZE as usize);
    let next_cursor = match (more, rows.last()) {
        (true, Some(last)) => Some(encode_cursor(last.occurred_at.timestamp_micros(), last.id)),
        _ => None,
    };
    let items = rows
        .into_iter()
        .map(|r| LedgerEntry {
            id: r.id,
            kind: r.kind,
            amount: r.amount,
            note: r.note,
            occurred_at: r.occurred_at,
            reversed: r.reversed,
            reverses_id: r.reverses_id,
            author_name: r.author_name,
            is_mine: r.user_id == Some(user.id),
        })
        .collect();
    Ok(Json(LedgerPage { items, next_cursor }))
}
