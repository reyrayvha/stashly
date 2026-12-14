//! Setoran, penarikan, dan pembatalan (reversal) pada target. GOAL-010..012.
//!
//! Ledger append-only (constitution): koreksi = baris `reversal` baru, tidak pernah UPDATE/DELETE.
//! Tiap penulisan berjalan dalam satu transaksi dengan `SELECT … FOR UPDATE` pada baris goal,
//! sehingga pemeriksaan saldo dan penulisan tidak bisa saling menyalip.

use axum::{
    Json, Router,
    extract::{Query, State},
    http::StatusCode,
    routing::{get, post},
};
use chrono::{DateTime, Utc};
use serde::{Deserialize, Serialize};
use utoipa::ToSchema;
use uuid::Uuid;

use super::{GoalRow, archived, fetch, service, today};
use crate::{
    AppState,
    auth::CurrentUser,
    authz::ApiPath,
    error::{AppError, AppResult, ErrorBody},
    extract::ApiJson,
};

pub fn routes() -> Router<AppState> {
    Router::new()
        .route(
            "/goals/{goal_id}/entries",
            get(list_entries).post(create_entry),
        )
        .route(
            "/goals/{goal_id}/entries/{entry_id}/reverse",
            post(reverse_entry),
        )
}

/// Body `POST /goals/{id}/entries`. Divalidasi manual supaya salahnya per field (`fields`).
#[derive(Debug, Deserialize, ToSchema)]
pub struct EntryInput {
    /// `deposit` atau `withdrawal`.
    #[schema(required = true, nullable = false)]
    pub kind: Option<String>,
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

fn insufficient(message: &str) -> AppError {
    AppError::Conflict {
        status: StatusCode::UNPROCESSABLE_ENTITY,
        code: "INSUFFICIENT_SAVED",
        message: message.into(),
    }
}

fn conflict(code: &'static str, message: &str) -> AppError {
    AppError::Conflict {
        status: StatusCode::CONFLICT,
        code,
        message: message.into(),
    }
}

/// Kunci baris goal milik pengguna. 404 bila bukan miliknya, 409 bila diarsipkan.
async fn lock_active(
    tx: &mut sqlx::PgConnection,
    user: &CurrentUser,
    goal_id: Uuid,
) -> AppResult<()> {
    let state: Option<bool> = sqlx::query_scalar(
        "SELECT archived_at IS NOT NULL FROM goals WHERE id = $1 AND user_id = $2 FOR UPDATE",
    )
    .bind(goal_id)
    .bind(user.id)
    .fetch_optional(&mut *tx)
    .await?;
    match state {
        None => Err(AppError::NotFound),
        Some(true) => Err(archived()),
        Some(false) => Ok(()),
    }
}

async fn saved(tx: &mut sqlx::PgConnection, goal_id: Uuid) -> AppResult<i64> {
    Ok(sqlx::query_scalar(
        "SELECT COALESCE((SELECT saved FROM goal_saved WHERE goal_id = $1), 0)::bigint",
    )
    .bind(goal_id)
    .fetch_one(&mut *tx)
    .await?)
}

async fn insert(
    tx: &mut sqlx::PgConnection,
    goal_id: Uuid,
    user: &CurrentUser,
    kind: &str,
    amount: i64,
    reverses: Option<Uuid>,
    note: Option<&str>,
) -> AppResult<()> {
    sqlx::query(
        "INSERT INTO goal_deposits (id, goal_id, user_id, kind, amount, reverses_id, note)
         VALUES ($1, $2, $3, $4, $5, $6, $7)",
    )
    .bind(Uuid::now_v7())
    .bind(goal_id)
    .bind(user.id)
    .bind(kind)
    .bind(amount)
    .bind(reverses)
    .bind(note)
    .execute(&mut *tx)
    .await?;
    Ok(())
}

#[utoipa::path(
    post, path = "/goals/{goal_id}/entries", tag = "goals", operation_id = "createGoalEntry",
    params(("goal_id" = Uuid, Path)),
    request_body = EntryInput,
    responses(
        (status = 201, description = "Tercatat; mengembalikan target terbaru", body = super::Goal),
        (status = 401, body = ErrorBody, description = "Token tidak ada/tidak valid (AUTH-003)"),
        (status = 404, body = ErrorBody, description = "Tidak ada atau bukan milik Anda (AUTH-031)"),
        (status = 409, body = ErrorBody, description = "GOAL_ARCHIVED"),
        (status = 422, body = ErrorBody, description = "VALIDATION_FAILED atau INSUFFICIENT_SAVED"),
    )
)]
pub async fn create_entry(
    State(state): State<AppState>,
    user: CurrentUser,
    ApiPath(goal_id): ApiPath<Uuid>,
    ApiJson(input): ApiJson<EntryInput>,
) -> AppResult<(StatusCode, Json<super::Goal>)> {
    let mut tx = state.db.begin().await?;
    lock_active(&mut tx, &user, goal_id).await?;
    let entry = service::validate_entry(input.kind.as_deref(), input.amount, input.note)
        .map_err(AppError::Validation)?;

    if entry.kind == service::EntryKind::Withdrawal
        && entry.amount > saved(&mut tx, goal_id).await?
    {
        return Err(insufficient("Penarikan melebihi saldo target."));
    }
    insert(
        &mut tx,
        goal_id,
        &user,
        entry.kind.as_str(),
        entry.amount,
        None,
        entry.note.as_deref(),
    )
    .await?;
    let row: GoalRow = fetch(&mut *tx, &user, goal_id).await?;
    tx.commit().await?;
    Ok((StatusCode::CREATED, Json(row.into_goal(today(&user)))))
}

#[utoipa::path(
    post, path = "/goals/{goal_id}/entries/{entry_id}/reverse", tag = "goals",
    operation_id = "reverseGoalEntry",
    params(("goal_id" = Uuid, Path), ("entry_id" = Uuid, Path)),
    responses(
        (status = 201, description = "Dibatalkan; mengembalikan target terbaru", body = super::Goal),
        (status = 401, body = ErrorBody, description = "Token tidak ada/tidak valid (AUTH-003)"),
        (status = 404, body = ErrorBody, description = "Target atau entri tidak ada / bukan milik Anda"),
        (status = 409, body = ErrorBody, description = "Sudah dibatalkan, entri itu sendiri reversal, atau GOAL_ARCHIVED"),
        (status = 422, body = ErrorBody, description = "INSUFFICIENT_SAVED: membatalkan setoran yang sudah terpakai penarikan"),
    )
)]
pub async fn reverse_entry(
    State(state): State<AppState>,
    user: CurrentUser,
    ApiPath((goal_id, entry_id)): ApiPath<(Uuid, Uuid)>,
) -> AppResult<(StatusCode, Json<super::Goal>)> {
    let mut tx = state.db.begin().await?;
    lock_active(&mut tx, &user, goal_id).await?;

    let entry: Option<(String, i64)> =
        sqlx::query_as("SELECT kind, amount FROM goal_deposits WHERE id = $1 AND goal_id = $2")
            .bind(entry_id)
            .bind(goal_id)
            .fetch_optional(&mut *tx)
            .await?;
    let (kind, amount) = entry.ok_or(AppError::NotFound)?;
    if kind == "reversal" {
        return Err(conflict(
            "ENTRY_IS_REVERSAL",
            "Pembatalan tidak bisa dibatalkan lagi.",
        ));
    }
    let already: bool =
        sqlx::query_scalar("SELECT EXISTS (SELECT 1 FROM goal_deposits WHERE reverses_id = $1)")
            .bind(entry_id)
            .fetch_one(&mut *tx)
            .await?;
    if already {
        return Err(conflict("ALREADY_REVERSED", "Entri ini sudah dibatalkan."));
    }
    // Membatalkan setoran mengurangi saldo; saldo tidak boleh jadi negatif.
    if kind == "deposit" && amount > saved(&mut tx, goal_id).await? {
        return Err(insufficient(
            "Setoran ini sudah terpakai oleh penarikan, jadi tidak bisa dibatalkan.",
        ));
    }
    insert(
        &mut tx,
        goal_id,
        &user,
        "reversal",
        amount,
        Some(entry_id),
        None,
    )
    .await?;
    let row: GoalRow = fetch(&mut *tx, &user, goal_id).await?;
    tx.commit().await?;
    Ok((StatusCode::CREATED, Json(row.into_goal(today(&user)))))
}

/// Hanya untuk dokumentasi OpenAPI: nilai `LedgerEntry.kind` di kontrak.
#[derive(ToSchema)]
#[schema(rename_all = "lowercase")]
#[allow(dead_code)]
pub enum EntryKindDoc {
    Deposit,
    Withdrawal,
    Reversal,
}

/// Satu baris riwayat (`LedgerEntry` di kontrak). `author_name` hanya dipakai ledger brankas.
#[derive(Debug, Serialize, ToSchema)]
pub struct LedgerEntry {
    pub id: Uuid,
    #[schema(value_type = EntryKindDoc)]
    pub kind: String,
    pub amount: i64,
    pub note: Option<String>,
    pub occurred_at: DateTime<Utc>,
    /// `true` bila entri ini sudah dibatalkan oleh sebuah reversal.
    pub reversed: bool,
    pub reverses_id: Option<Uuid>,
    pub author_name: Option<String>,
    pub is_mine: bool,
}

#[derive(Debug, Serialize, ToSchema)]
pub struct LedgerPage {
    pub items: Vec<LedgerEntry>,
    /// Kirim balik sebagai `?cursor=` untuk halaman berikutnya; `null` bila sudah habis.
    pub next_cursor: Option<String>,
}

#[derive(Debug, Deserialize)]
pub struct PageQuery {
    cursor: Option<String>,
}

#[derive(sqlx::FromRow)]
struct EntryRow {
    id: Uuid,
    kind: String,
    amount: i64,
    note: Option<String>,
    occurred_at: DateTime<Utc>,
    reversed: bool,
    reverses_id: Option<Uuid>,
    user_id: Uuid,
}

#[utoipa::path(
    get, path = "/goals/{goal_id}/entries", tag = "goals", operation_id = "listGoalEntries",
    params(("goal_id" = Uuid, Path), ("cursor" = Option<String>, Query, description = "Dari `next_cursor` halaman sebelumnya")),
    responses(
        (status = 200, description = "Terbaru dulu, 20 per halaman", body = LedgerPage),
        (status = 401, body = ErrorBody, description = "Token tidak ada/tidak valid (AUTH-003)"),
        (status = 404, body = ErrorBody, description = "Tidak ada atau bukan milik Anda (AUTH-031)"),
        (status = 422, body = ErrorBody, description = "Cursor tidak valid"),
    )
)]
pub async fn list_entries(
    State(state): State<AppState>,
    user: CurrentUser,
    ApiPath(goal_id): ApiPath<Uuid>,
    Query(q): Query<PageQuery>,
) -> AppResult<Json<LedgerPage>> {
    // Riwayat target terarsip tetap bisa dibaca (GOAL-005); milik orang lain → 404.
    fetch(&state.db, &user, goal_id).await?;

    let after = match q.cursor.as_deref() {
        None => None,
        Some(c) => Some(
            service::decode_cursor(c)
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

    // Keyset (occurred_at, id) menurun: stabil walau ada entri baru masuk di antara halaman.
    // Ambil satu baris ekstra untuk tahu masih ada halaman berikutnya.
    let mut rows: Vec<EntryRow> = sqlx::query_as(
        "SELECT d.id, d.kind, d.amount, d.note, d.occurred_at, d.reverses_id, d.user_id,
                EXISTS (SELECT 1 FROM goal_deposits r WHERE r.reverses_id = d.id) AS reversed
         FROM goal_deposits d
         WHERE d.goal_id = $1
           AND ($2::timestamptz IS NULL OR (d.occurred_at, d.id) < ($2, $3))
         ORDER BY d.occurred_at DESC, d.id DESC
         LIMIT $4",
    )
    .bind(goal_id)
    .bind(after_at)
    .bind(after_id)
    .bind(service::PAGE_SIZE + 1)
    .fetch_all(&state.db)
    .await?;

    let more = rows.len() as i64 > service::PAGE_SIZE;
    rows.truncate(service::PAGE_SIZE as usize);
    let next_cursor = match (more, rows.last()) {
        (true, Some(last)) => Some(service::encode_cursor(
            last.occurred_at.timestamp_micros(),
            last.id,
        )),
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
            author_name: None,
            is_mine: r.user_id == user.id,
        })
        .collect();
    Ok(Json(LedgerPage { items, next_cursor }))
}
