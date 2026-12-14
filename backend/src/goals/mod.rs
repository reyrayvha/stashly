//! Target tabungan: `/v1/goals` (fitur 001). Logika murni ada di [`service`].
//!
//! Entri setoran/penarikan/reversal dan riwayatnya ada di PR berikutnya (T001-04/05);
//! `saved` sudah dihitung dari ledger lewat view `goal_saved`.

pub mod entries;
pub mod service;

use axum::{
    Json, Router,
    extract::State,
    http::StatusCode,
    routing::{get, post},
};
use chrono::{DateTime, NaiveDate, Utc};
use serde::{Deserialize, Serialize};
use utoipa::ToSchema;
use uuid::Uuid;

use crate::{
    AppState,
    auth::CurrentUser,
    authz::ApiPath,
    error::{AppError, AppResult, ErrorBody},
    extract::ApiJson,
    time::today_in,
};
use service::{Fields, Simulation, derive, validate};

pub fn routes() -> Router<AppState> {
    Router::new()
        .route("/goals", get(list_goals).post(create_goal))
        .route("/goals/{goal_id}", get(get_goal).patch(update_goal))
        .route("/goals/{goal_id}/archive", post(archive_goal))
        .merge(entries::routes())
}

/// Target beserta nilai turunannya (dihitung di server, GOAL-003).
#[derive(Debug, Serialize, ToSchema)]
pub struct Goal {
    pub id: Uuid,
    pub name: String,
    #[schema(minimum = 1000, maximum = 10_000_000_000_i64)]
    pub target_amount: i64,
    pub target_date: NaiveDate,
    #[schema(value_type = crate::style::Accent)]
    pub accent: String,
    #[schema(value_type = crate::style::Shape)]
    pub shape: String,
    pub saved: i64,
    pub remaining: i64,
    #[schema(minimum = 0, maximum = 100)]
    pub percent: i64,
    /// Inklusif hari ini; ≤ 0 bila lewat.
    pub days_left: i64,
    pub simulation: Simulation,
}

/// Body `POST /goals`. Semua field wajib; divalidasi manual supaya kekurangannya
/// dilaporkan per field (`fields`), bukan sebagai error JSON umum.
#[derive(Debug, Deserialize, ToSchema)]
pub struct GoalInput {
    #[schema(required = true, nullable = false, min_length = 1, max_length = 40)]
    pub name: Option<String>,
    #[schema(
        required = true,
        nullable = false,
        minimum = 1000,
        maximum = 10_000_000_000_i64
    )]
    pub target_amount: Option<i64>,
    #[schema(required = true, nullable = false)]
    pub target_date: Option<NaiveDate>,
    #[schema(required = true, nullable = false, value_type = Option<crate::style::Accent>)]
    pub accent: Option<String>,
    #[schema(required = true, nullable = false, value_type = Option<crate::style::Shape>)]
    pub shape: Option<String>,
}

/// Body `PATCH /goals/{id}`: hanya field yang dikirim yang diubah.
#[derive(Debug, Default, Deserialize, ToSchema)]
pub struct GoalPatch {
    #[schema(nullable = false, min_length = 1, max_length = 40)]
    pub name: Option<String>,
    #[schema(nullable = false, minimum = 1000, maximum = 10_000_000_000_i64)]
    pub target_amount: Option<i64>,
    #[schema(nullable = false)]
    pub target_date: Option<NaiveDate>,
    #[schema(nullable = false, value_type = Option<crate::style::Accent>)]
    pub accent: Option<String>,
    #[schema(nullable = false, value_type = Option<crate::style::Shape>)]
    pub shape: Option<String>,
}

#[derive(sqlx::FromRow)]
pub(super) struct GoalRow {
    id: Uuid,
    name: String,
    target_amount: i64,
    target_date: NaiveDate,
    accent: String,
    shape: String,
    saved: i64,
}

impl GoalRow {
    pub(super) fn into_goal(self, today: NaiveDate) -> Goal {
        let d = derive(self.target_amount, self.saved, today, self.target_date);
        Goal {
            id: self.id,
            name: self.name,
            target_amount: self.target_amount,
            target_date: self.target_date,
            accent: self.accent,
            shape: self.shape,
            saved: self.saved,
            remaining: d.remaining,
            percent: d.percent,
            days_left: d.days_left,
            simulation: d.simulation,
        }
    }
}

const SELECT_GOAL: &str = "SELECT g.id, g.name, g.target_amount, g.target_date, g.accent, g.shape,
        COALESCE(s.saved, 0)::bigint AS saved
     FROM goals g
     LEFT JOIN LATERAL (SELECT saved FROM goal_saved WHERE goal_id = g.id) s ON true";

pub(super) fn archived() -> AppError {
    AppError::Conflict {
        status: StatusCode::CONFLICT,
        code: "GOAL_ARCHIVED",
        message: "Target ini sudah diarsipkan.".into(),
    }
}

/// Satu target milik pengguna (termasuk yang diarsipkan). Milik orang lain atau tidak ada → 404.
pub(super) async fn fetch(
    db: impl sqlx::PgExecutor<'_>,
    user: &CurrentUser,
    id: Uuid,
) -> AppResult<GoalRow> {
    let sql = format!("{SELECT_GOAL} WHERE g.id = $1 AND g.user_id = $2");
    sqlx::query_as::<_, GoalRow>(sqlx::AssertSqlSafe(sql))
        .bind(id)
        .bind(user.id)
        .fetch_optional(db)
        .await?
        .ok_or(AppError::NotFound)
}

pub(super) fn today(user: &CurrentUser) -> NaiveDate {
    today_in(user.tz, Utc::now())
}

#[utoipa::path(
    get, path = "/goals", tag = "goals", operation_id = "listGoals",
    responses(
        (status = 200, description = "Target aktif, urut target_date naik", body = Vec<Goal>),
        (status = 401, body = ErrorBody, description = "Token tidak ada/tidak valid (AUTH-003)"),
    )
)]
pub async fn list_goals(
    State(state): State<AppState>,
    user: CurrentUser,
) -> AppResult<Json<Vec<Goal>>> {
    Ok(Json(active(&state.db, &user).await?))
}

/// Target aktif milik `user`, urut `target_date` naik (dipakai juga oleh dashboard).
pub(crate) async fn active(db: &sqlx::PgPool, user: &CurrentUser) -> AppResult<Vec<Goal>> {
    let sql = format!(
        "{SELECT_GOAL} WHERE g.user_id = $1 AND g.archived_at IS NULL
         ORDER BY g.target_date, g.created_at, g.id"
    );
    let rows = sqlx::query_as::<_, GoalRow>(sqlx::AssertSqlSafe(sql))
        .bind(user.id)
        .fetch_all(db)
        .await?;
    let today = today(user);
    Ok(rows.into_iter().map(|r| r.into_goal(today)).collect())
}

#[utoipa::path(
    post, path = "/goals", tag = "goals", operation_id = "createGoal",
    request_body = GoalInput,
    responses(
        (status = 201, description = "Dibuat", body = Goal),
        (status = 401, body = ErrorBody, description = "Token tidak ada/tidak valid (AUTH-003)"),
        (status = 422, body = ErrorBody, description = "Input tidak valid"),
    )
)]
pub async fn create_goal(
    State(state): State<AppState>,
    user: CurrentUser,
    ApiJson(input): ApiJson<GoalInput>,
) -> AppResult<(StatusCode, Json<Goal>)> {
    let today = today(&user);
    let f = validate(
        Fields {
            name: input.name,
            target_amount: input.target_amount,
            target_date: input.target_date,
            accent: input.accent,
            shape: input.shape,
        },
        today,
        true,
    )
    .map_err(AppError::Validation)?;

    let id = Uuid::now_v7();
    sqlx::query(
        "INSERT INTO goals (id, user_id, name, target_amount, target_date, accent, shape)
         VALUES ($1, $2, $3, $4, $5, $6, $7)",
    )
    .bind(id)
    .bind(user.id)
    .bind(f.name)
    .bind(f.target_amount)
    .bind(f.target_date)
    .bind(f.accent)
    .bind(f.shape)
    .execute(&state.db)
    .await?;
    let row = fetch(&state.db, &user, id).await?;
    Ok((StatusCode::CREATED, Json(row.into_goal(today))))
}

#[utoipa::path(
    get, path = "/goals/{goal_id}", tag = "goals", operation_id = "getGoal",
    params(("goal_id" = Uuid, Path)),
    responses(
        (status = 200, body = Goal),
        (status = 401, body = ErrorBody, description = "Token tidak ada/tidak valid (AUTH-003)"),
        (status = 404, body = ErrorBody, description = "Tidak ada atau bukan milik Anda (AUTH-031)"),
    )
)]
pub async fn get_goal(
    State(state): State<AppState>,
    user: CurrentUser,
    ApiPath(goal_id): ApiPath<Uuid>,
) -> AppResult<Json<Goal>> {
    let row = fetch(&state.db, &user, goal_id).await?;
    Ok(Json(row.into_goal(today(&user))))
}

#[utoipa::path(
    patch, path = "/goals/{goal_id}", tag = "goals", operation_id = "updateGoal",
    params(("goal_id" = Uuid, Path)),
    request_body = GoalPatch,
    responses(
        (status = 200, body = Goal),
        (status = 401, body = ErrorBody, description = "Token tidak ada/tidak valid (AUTH-003)"),
        (status = 404, body = ErrorBody, description = "Tidak ada atau bukan milik Anda (AUTH-031)"),
        (status = 409, body = ErrorBody, description = "GOAL_ARCHIVED"),
        (status = 422, body = ErrorBody, description = "Input tidak valid"),
    )
)]
pub async fn update_goal(
    State(state): State<AppState>,
    user: CurrentUser,
    ApiPath(goal_id): ApiPath<Uuid>,
    ApiJson(input): ApiJson<GoalPatch>,
) -> AppResult<Json<Goal>> {
    let today = today(&user);
    let mut tx = state.db.begin().await?;
    // Kunci baris supaya arsip dan edit yang bersamaan tidak saling menimpa.
    let locked: Option<Option<DateTime<Utc>>> = sqlx::query_scalar(
        "SELECT archived_at FROM goals WHERE id = $1 AND user_id = $2 FOR UPDATE",
    )
    .bind(goal_id)
    .bind(user.id)
    .fetch_optional(&mut *tx)
    .await?;
    match locked {
        None => return Err(AppError::NotFound),
        Some(Some(_)) => return Err(archived()),
        Some(None) => {}
    }

    let f = validate(
        Fields {
            name: input.name,
            target_amount: input.target_amount,
            target_date: input.target_date,
            accent: input.accent,
            shape: input.shape,
        },
        today,
        false,
    )
    .map_err(AppError::Validation)?;

    sqlx::query(
        "UPDATE goals SET
             name          = COALESCE($2, name),
             target_amount = COALESCE($3, target_amount),
             target_date   = COALESCE($4, target_date),
             accent        = COALESCE($5, accent),
             shape         = COALESCE($6, shape)
         WHERE id = $1",
    )
    .bind(goal_id)
    .bind(f.name)
    .bind(f.target_amount)
    .bind(f.target_date)
    .bind(f.accent)
    .bind(f.shape)
    .execute(&mut *tx)
    .await?;
    let row = fetch(&mut *tx, &user, goal_id).await?;
    tx.commit().await?;
    Ok(Json(row.into_goal(today)))
}

#[utoipa::path(
    post, path = "/goals/{goal_id}/archive", tag = "goals", operation_id = "archiveGoal",
    params(("goal_id" = Uuid, Path)),
    responses(
        (status = 204, description = "Diarsipkan (idempoten)"),
        (status = 401, body = ErrorBody, description = "Token tidak ada/tidak valid (AUTH-003)"),
        (status = 404, body = ErrorBody, description = "Tidak ada atau bukan milik Anda (AUTH-031)"),
    )
)]
pub async fn archive_goal(
    State(state): State<AppState>,
    user: CurrentUser,
    ApiPath(goal_id): ApiPath<Uuid>,
) -> AppResult<StatusCode> {
    // Riwayat setoran tetap disimpan (GOAL-005); arsip kedua tidak mengubah waktu arsip.
    let result = sqlx::query(
        "UPDATE goals SET archived_at = COALESCE(archived_at, now()) WHERE id = $1 AND user_id = $2",
    )
    .bind(goal_id)
    .bind(user.id)
    .execute(&state.db)
    .await?;
    if result.rows_affected() == 0 {
        return Err(AppError::NotFound);
    }
    Ok(StatusCode::NO_CONTENT)
}
