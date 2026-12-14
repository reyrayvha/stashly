//! Brankas bareng: `/v1/vaults` (fitur 003). Aturan murni ada di [`service`].
//!
//! Semua perubahan keanggotaan mengunci baris `vaults` (`FOR UPDATE`) lebih dulu, dengan urutan
//! kunci yang sama seperti `account.rs`. Kunci itu yang membuat dua orang yang bergabung
//! bersamaan tidak bisa melewati batas 12 anggota dan tidak mendapat gaya yang sama.

pub mod entries;
pub mod push;
pub mod service;

use std::collections::HashMap;

use axum::{
    Json, Router,
    extract::State,
    http::StatusCode,
    routing::{get, post},
};
use chrono::{NaiveDate, Utc};
use serde::{Deserialize, Serialize};
use sqlx::{Postgres, Transaction};
use utoipa::ToSchema;
use uuid::Uuid;

use crate::{
    AppState,
    auth::CurrentUser,
    authz::ApiPath,
    error::{AppError, AppResult, ErrorBody},
    extract::ApiJson,
    money::percent,
    time::today_in,
};
use service::{
    MAX_MEMBERS, generate_invite_code, is_valid_invite_code, member_style, validate_vault,
};

pub fn routes() -> Router<AppState> {
    Router::new()
        .route("/vaults", get(list_vaults).post(create_vault))
        .route("/vaults/join", post(join_vault))
        .route("/vaults/{vault_id}", get(get_vault))
        .route(
            "/vaults/{vault_id}/invite-code",
            post(regenerate_invite_code),
        )
        .route("/vaults/{vault_id}/leave", post(leave_vault))
        .route("/vaults/{vault_id}/archive", post(archive_vault))
        .merge(entries::routes())
}

/// Body `POST /vaults`. Divalidasi manual supaya kesalahannya dilaporkan per field.
#[derive(Debug, Deserialize, ToSchema)]
pub struct VaultInput {
    #[schema(required = true, nullable = false, min_length = 1, max_length = 40)]
    pub name: Option<String>,
    #[schema(
        required = true,
        nullable = false,
        minimum = 10_000,
        maximum = 10_000_000_000_i64
    )]
    pub target_amount: Option<i64>,
    #[schema(required = true, nullable = false)]
    pub target_date: Option<NaiveDate>,
}

#[derive(Debug, Deserialize, ToSchema)]
pub struct JoinInput {
    #[schema(pattern = "^[A-HJ-NP-Z2-9]{6}$")]
    pub invite_code: String,
}

#[derive(Debug, Serialize, ToSchema)]
pub struct InviteCode {
    pub invite_code: String,
}

#[derive(Debug, Serialize, ToSchema)]
pub struct Avatar {
    pub initial: String,
    #[schema(value_type = crate::style::Accent)]
    pub accent: String,
    #[schema(value_type = crate::style::Shape)]
    pub shape: String,
}

#[derive(Debug, Serialize, ToSchema)]
pub struct VaultSummary {
    pub id: Uuid,
    pub name: String,
    /// Jumlah bersih ledger (VLT-020).
    pub total: i64,
    pub target_amount: i64,
    pub target_date: NaiveDate,
    /// `min(100, total × 100 / target)` (VLT-020).
    pub percent: i64,
    pub member_count: i64,
    pub my_contribution: i64,
    /// Sampai 4 anggota pertama, urut bergabung.
    #[schema(max_items = 4)]
    pub avatars: Vec<Avatar>,
}

#[derive(Debug, Serialize, ToSchema)]
pub struct VaultMember {
    pub user_id: Uuid,
    pub display_name: String,
    #[schema(value_type = RoleDoc)]
    pub role: String,
    #[schema(value_type = crate::style::Accent)]
    pub accent: String,
    #[schema(value_type = crate::style::Shape)]
    pub shape: String,
    /// Kontribusi bersih anggota ini (VLT-021).
    pub contribution: i64,
}

#[derive(Debug, Serialize, ToSchema)]
pub struct VaultDetail {
    #[serde(flatten)]
    pub summary: VaultSummary,
    #[schema(value_type = RoleDoc)]
    pub my_role: String,
    /// Terlihat oleh semua anggota.
    pub invite_code: String,
    pub members: Vec<VaultMember>,
    /// Mantan anggota + anggota terhapus (VLT-021).
    pub others_contribution: i64,
    pub archived: bool,
}

/// Hanya untuk dokumentasi OpenAPI.
#[derive(ToSchema)]
#[schema(rename_all = "lowercase")]
#[allow(dead_code)]
pub enum RoleDoc {
    Owner,
    Member,
}

#[derive(sqlx::FromRow)]
struct VaultRow {
    id: Uuid,
    name: String,
    target_amount: i64,
    target_date: NaiveDate,
    invite_code: String,
    archived: bool,
    my_role: String,
    total: i64,
    my_contribution: i64,
    member_count: i64,
}

#[derive(sqlx::FromRow)]
struct MemberRow {
    vault_id: Uuid,
    user_id: Uuid,
    display_name: String,
    role: String,
    accent: String,
    shape: String,
    contribution: i64,
}

/// Jumlah bersih ledger: setoran positif, pembatalan negatif.
pub(super) const NET: &str =
    "COALESCE(SUM(CASE d.kind WHEN 'deposit' THEN d.amount ELSE -d.amount END), 0)::bigint";

pub(super) fn err(status: StatusCode, code: &'static str, message: &str) -> AppError {
    AppError::Conflict {
        status,
        code,
        message: message.into(),
    }
}

fn not_owner() -> AppError {
    err(
        StatusCode::FORBIDDEN,
        "NOT_VAULT_OWNER",
        "Hanya pemilik brankas yang bisa melakukan ini.",
    )
}

fn invite_not_found() -> AppError {
    err(
        StatusCode::NOT_FOUND,
        "INVITE_NOT_FOUND",
        "Kode undangan tidak ditemukan atau brankasnya sudah diarsipkan.",
    )
}

/// Brankas yang `user` ikuti (semua, termasuk diarsipkan bila `only_active` salah), lengkap
/// dengan angka turunannya. Hanya memuat brankas milik `user` (bukan anggota → tidak ada baris).
async fn load(
    db: impl sqlx::PgExecutor<'_> + Copy,
    user_id: Uuid,
    ids: &[Uuid],
    only_active: bool,
) -> AppResult<Vec<VaultDetail>> {
    let sql = format!(
        "SELECT v.id, v.name, v.target_amount, v.target_date, v.invite_code::text AS invite_code,
                (v.archived_at IS NOT NULL) AS archived, me.role AS my_role,
                (SELECT {NET} FROM vault_deposits d WHERE d.vault_id = v.id) AS total,
                (SELECT {NET} FROM vault_deposits d WHERE d.vault_id = v.id AND d.user_id = $1)
                    AS my_contribution,
                (SELECT count(*) FROM vault_members x WHERE x.vault_id = v.id) AS member_count
         FROM vaults v JOIN vault_members me ON me.vault_id = v.id AND me.user_id = $1
         WHERE ($2::uuid[] IS NULL OR v.id = ANY($2)) AND (NOT $3 OR v.archived_at IS NULL)
         ORDER BY v.created_at, v.id"
    );
    let filter: Option<&[Uuid]> = if ids.is_empty() { None } else { Some(ids) };
    let rows = sqlx::query_as::<_, VaultRow>(sqlx::AssertSqlSafe(sql))
        .bind(user_id)
        .bind(filter)
        .bind(only_active)
        .fetch_all(db)
        .await?;

    let vault_ids: Vec<Uuid> = rows.iter().map(|r| r.id).collect();
    let msql = format!(
        "SELECT m.vault_id, m.user_id, u.display_name, m.role, m.accent, m.shape,
                (SELECT {NET} FROM vault_deposits d
                  WHERE d.vault_id = m.vault_id AND d.user_id = m.user_id) AS contribution
         FROM vault_members m JOIN users u ON u.id = m.user_id
         WHERE m.vault_id = ANY($1)
         ORDER BY m.vault_id, m.joined_at, m.user_id"
    );
    let members = sqlx::query_as::<_, MemberRow>(sqlx::AssertSqlSafe(msql))
        .bind(&vault_ids)
        .fetch_all(db)
        .await?;
    let mut by_vault: HashMap<Uuid, Vec<MemberRow>> = HashMap::new();
    for m in members {
        by_vault.entry(m.vault_id).or_default().push(m);
    }

    Ok(rows
        .into_iter()
        .map(|r| {
            let ms = by_vault.remove(&r.id).unwrap_or_default();
            let avatars = ms
                .iter()
                .take(4)
                .map(|m| Avatar {
                    initial: m
                        .display_name
                        .chars()
                        .next()
                        .map(|c| c.to_uppercase().to_string())
                        .unwrap_or_default(),
                    accent: m.accent.clone(),
                    shape: m.shape.clone(),
                })
                .collect();
            let current: i64 = ms.iter().map(|m| m.contribution).sum();
            VaultDetail {
                others_contribution: r.total - current,
                members: ms
                    .into_iter()
                    .map(|m| VaultMember {
                        user_id: m.user_id,
                        display_name: m.display_name,
                        role: m.role,
                        accent: m.accent,
                        shape: m.shape,
                        contribution: m.contribution,
                    })
                    .collect(),
                summary: VaultSummary {
                    id: r.id,
                    name: r.name,
                    total: r.total,
                    target_amount: r.target_amount,
                    target_date: r.target_date,
                    percent: percent(r.total, r.target_amount),
                    member_count: r.member_count,
                    my_contribution: r.my_contribution,
                    avatars,
                },
                my_role: r.my_role,
                invite_code: r.invite_code,
                archived: r.archived,
            }
        })
        .collect())
}

pub(super) async fn detail(
    db: impl sqlx::PgExecutor<'_> + Copy,
    user: &CurrentUser,
    id: Uuid,
) -> AppResult<VaultDetail> {
    load(db, user.id, &[id], false)
        .await?
        .into_iter()
        .next()
        .ok_or(AppError::NotFound)
}

/// Kunci baris brankas lalu baca peran dan status arsip dalam transaksi yang sama. Bukan anggota
/// (atau brankas tidak ada) → `404` (VLT-008).
pub(super) async fn lock_member(
    tx: &mut Transaction<'_, Postgres>,
    vault_id: Uuid,
    user: &CurrentUser,
) -> AppResult<(bool, bool)> {
    let row: Option<(String, bool)> = sqlx::query_as(
        "SELECT m.role, (v.archived_at IS NOT NULL)
         FROM vaults v JOIN vault_members m ON m.vault_id = v.id AND m.user_id = $2
         WHERE v.id = $1
         FOR UPDATE OF v",
    )
    .bind(vault_id)
    .bind(user.id)
    .fetch_optional(&mut **tx)
    .await?;
    let (role, archived) = row.ok_or(AppError::NotFound)?;
    Ok((role == "owner", archived))
}

/// Ganti kode undangan dengan yang baru dan unik, maksimal 5 percobaan (design.md). Tiap percobaan
/// di savepoint sendiri supaya pelanggaran UNIQUE tidak menggagalkan transaksi.
async fn replace_code(tx: &mut Transaction<'_, Postgres>, id: Uuid) -> AppResult<String> {
    for _ in 0..5 {
        let code = generate_invite_code();
        let mut sp = sqlx::Connection::begin(&mut **tx).await?;
        let res = sqlx::query("UPDATE vaults SET invite_code = $2 WHERE id = $1")
            .bind(id)
            .bind(&code)
            .execute(&mut *sp)
            .await;
        match res {
            Ok(_) => {
                sp.commit().await?;
                return Ok(code);
            }
            Err(sqlx::Error::Database(e)) if e.is_unique_violation() => sp.rollback().await?,
            Err(e) => return Err(e.into()),
        }
    }
    Err(unique_code_exhausted())
}

fn unique_code_exhausted() -> AppError {
    AppError::Internal("gagal membuat kode undangan unik setelah 5 percobaan".into())
}

#[utoipa::path(
    get, path = "/vaults", tag = "vaults", operation_id = "listVaults",
    responses(
        (status = 200, description = "Brankas aktif tempat saya menjadi anggota", body = Vec<VaultSummary>),
        (status = 401, body = ErrorBody, description = "Token tidak ada/tidak valid (AUTH-003)"),
    )
)]
pub async fn list_vaults(
    State(state): State<AppState>,
    user: CurrentUser,
) -> AppResult<Json<Vec<VaultSummary>>> {
    Ok(Json(active(&state.db, user.id).await?))
}

/// Ringkasan brankas aktif tempat `user_id` menjadi anggota (dipakai juga oleh dashboard).
pub(crate) async fn active(db: &sqlx::PgPool, user_id: Uuid) -> AppResult<Vec<VaultSummary>> {
    let all = load(db, user_id, &[], true).await?;
    Ok(all.into_iter().map(|d| d.summary).collect())
}

#[utoipa::path(
    post, path = "/vaults", tag = "vaults", operation_id = "createVault",
    request_body = VaultInput,
    responses(
        (status = 201, description = "Dibuat; pembuatnya menjadi owner", body = VaultDetail),
        (status = 401, body = ErrorBody, description = "Token tidak ada/tidak valid (AUTH-003)"),
        (status = 422, body = ErrorBody, description = "VALIDATION_FAILED"),
    )
)]
pub async fn create_vault(
    State(state): State<AppState>,
    user: CurrentUser,
    ApiJson(i): ApiJson<VaultInput>,
) -> AppResult<(StatusCode, Json<VaultDetail>)> {
    let today = today_in(user.tz, Utc::now());
    let (name, target, date) = validate_vault(i.name, i.target_amount, i.target_date, today)
        .map_err(AppError::Validation)?;

    let id = Uuid::now_v7();
    let mut tx = state.db.begin().await?;
    // ON CONFLICT pada kode: bentrok kode tidak menggagalkan transaksi, cukup coba kode lain.
    let mut created = false;
    for _ in 0..5 {
        let done = sqlx::query(
            "INSERT INTO vaults (id, name, target_amount, target_date, invite_code, created_by)
             VALUES ($1, $2, $3, $4, $5, $6)
             ON CONFLICT (invite_code) DO NOTHING",
        )
        .bind(id)
        .bind(&name)
        .bind(target)
        .bind(date)
        .bind(generate_invite_code())
        .bind(user.id)
        .execute(&mut *tx)
        .await?;
        if done.rows_affected() == 1 {
            created = true;
            break;
        }
    }
    if !created {
        return Err(unique_code_exhausted());
    }
    let (accent, shape) = member_style(0);
    sqlx::query(
        "INSERT INTO vault_members (vault_id, user_id, role, accent, shape)
         VALUES ($1, $2, 'owner', $3, $4)",
    )
    .bind(id)
    .bind(user.id)
    .bind(accent)
    .bind(shape)
    .execute(&mut *tx)
    .await?;
    tx.commit().await?;
    Ok((
        StatusCode::CREATED,
        Json(detail(&state.db, &user, id).await?),
    ))
}

#[utoipa::path(
    post, path = "/vaults/join", tag = "vaults", operation_id = "joinVault",
    request_body = JoinInput,
    responses(
        (status = 200, description = "Bergabung (atau sudah anggota: tanpa perubahan)", body = VaultDetail),
        (status = 401, body = ErrorBody, description = "Token tidak ada/tidak valid (AUTH-003)"),
        (status = 404, body = ErrorBody, description = "INVITE_NOT_FOUND: kode tidak ada atau brankas diarsipkan"),
        (status = 409, body = ErrorBody, description = "VAULT_FULL: sudah 12 anggota"),
        (status = 422, body = ErrorBody, description = "Body bukan JSON yang sah"),
    )
)]
pub async fn join_vault(
    State(state): State<AppState>,
    user: CurrentUser,
    ApiJson(i): ApiJson<JoinInput>,
) -> AppResult<Json<VaultDetail>> {
    // Toleran terhadap huruf kecil dan spasi di tepi (kode diketik dari pesan WhatsApp).
    let code = i.invite_code.trim().to_ascii_uppercase();
    if !is_valid_invite_code(&code) {
        return Err(invite_not_found());
    }
    let mut tx = state.db.begin().await?;
    // Setelah menunggu kunci, Postgres mengevaluasi ulang WHERE: kode yang keburu diganti → tidak ada baris.
    let vault_id: Uuid = sqlx::query_scalar(
        "SELECT id FROM vaults WHERE invite_code = $1 AND archived_at IS NULL FOR UPDATE",
    )
    .bind(&code)
    .fetch_optional(&mut *tx)
    .await?
    .ok_or_else(invite_not_found)?;

    let already: bool = sqlx::query_scalar(
        "SELECT EXISTS (SELECT 1 FROM vault_members WHERE vault_id = $1 AND user_id = $2)",
    )
    .bind(vault_id)
    .bind(user.id)
    .fetch_one(&mut *tx)
    .await?;
    if !already {
        let count: i64 =
            sqlx::query_scalar("SELECT count(*) FROM vault_members WHERE vault_id = $1")
                .bind(vault_id)
                .fetch_one(&mut *tx)
                .await?;
        if count >= MAX_MEMBERS {
            return Err(err(
                StatusCode::CONFLICT,
                "VAULT_FULL",
                "Brankas ini sudah berisi 12 anggota.",
            ));
        }
        let (accent, shape) = member_style(count);
        sqlx::query(
            "INSERT INTO vault_members (vault_id, user_id, role, accent, shape)
             VALUES ($1, $2, 'member', $3, $4)",
        )
        .bind(vault_id)
        .bind(user.id)
        .bind(accent)
        .bind(shape)
        .execute(&mut *tx)
        .await?;
    }
    tx.commit().await?;
    Ok(Json(detail(&state.db, &user, vault_id).await?))
}

#[utoipa::path(
    get, path = "/vaults/{vault_id}", tag = "vaults", operation_id = "getVault",
    params(("vault_id" = Uuid, Path, description = "ID brankas")),
    responses(
        (status = 200, description = "Detail brankas", body = VaultDetail),
        (status = 401, body = ErrorBody, description = "Token tidak ada/tidak valid (AUTH-003)"),
        (status = 404, body = ErrorBody, description = "Tidak ada atau bukan anggota (VLT-008)"),
    )
)]
pub async fn get_vault(
    State(state): State<AppState>,
    user: CurrentUser,
    ApiPath(vault_id): ApiPath<Uuid>,
) -> AppResult<Json<VaultDetail>> {
    Ok(Json(detail(&state.db, &user, vault_id).await?))
}

#[utoipa::path(
    post, path = "/vaults/{vault_id}/invite-code", tag = "vaults", operation_id = "regenerateInviteCode",
    params(("vault_id" = Uuid, Path, description = "ID brankas")),
    responses(
        (status = 200, description = "Kode baru; kode lama tidak berlaku lagi", body = InviteCode),
        (status = 401, body = ErrorBody, description = "Token tidak ada/tidak valid (AUTH-003)"),
        (status = 403, body = ErrorBody, description = "NOT_VAULT_OWNER"),
        (status = 404, body = ErrorBody, description = "Tidak ada atau bukan anggota"),
        (status = 409, body = ErrorBody, description = "VAULT_ARCHIVED"),
    )
)]
pub async fn regenerate_invite_code(
    State(state): State<AppState>,
    user: CurrentUser,
    ApiPath(vault_id): ApiPath<Uuid>,
) -> AppResult<Json<InviteCode>> {
    let mut tx = state.db.begin().await?;
    let (owner, archived) = lock_member(&mut tx, vault_id, &user).await?;
    if !owner {
        return Err(not_owner());
    }
    if archived {
        return Err(err(
            StatusCode::CONFLICT,
            "VAULT_ARCHIVED",
            "Brankas sudah diarsipkan dan hanya bisa dibaca.",
        ));
    }
    let code = replace_code(&mut tx, vault_id).await?;
    tx.commit().await?;
    Ok(Json(InviteCode { invite_code: code }))
}

#[utoipa::path(
    post, path = "/vaults/{vault_id}/leave", tag = "vaults", operation_id = "leaveVault",
    params(("vault_id" = Uuid, Path, description = "ID brankas")),
    responses(
        (status = 204, description = "Keluar; setoran tetap tercatat"),
        (status = 401, body = ErrorBody, description = "Token tidak ada/tidak valid (AUTH-003)"),
        (status = 404, body = ErrorBody, description = "Tidak ada atau bukan anggota"),
        (status = 409, body = ErrorBody, description = "OWNER_CANNOT_LEAVE: owner harus mengarsipkan brankas"),
    )
)]
pub async fn leave_vault(
    State(state): State<AppState>,
    user: CurrentUser,
    ApiPath(vault_id): ApiPath<Uuid>,
) -> AppResult<StatusCode> {
    let mut tx = state.db.begin().await?;
    let (owner, _) = lock_member(&mut tx, vault_id, &user).await?;
    if owner {
        return Err(err(
            StatusCode::CONFLICT,
            "OWNER_CANNOT_LEAVE",
            "Pemilik tidak bisa keluar. Arsipkan brankas atau hapus akun.",
        ));
    }
    sqlx::query("DELETE FROM vault_members WHERE vault_id = $1 AND user_id = $2")
        .bind(vault_id)
        .bind(user.id)
        .execute(&mut *tx)
        .await?;
    tx.commit().await?;
    Ok(StatusCode::NO_CONTENT)
}

#[utoipa::path(
    post, path = "/vaults/{vault_id}/archive", tag = "vaults", operation_id = "archiveVault",
    params(("vault_id" = Uuid, Path, description = "ID brankas")),
    responses(
        (status = 204, description = "Diarsipkan (idempoten); hanya-baca bagi semua anggota"),
        (status = 401, body = ErrorBody, description = "Token tidak ada/tidak valid (AUTH-003)"),
        (status = 403, body = ErrorBody, description = "NOT_VAULT_OWNER"),
        (status = 404, body = ErrorBody, description = "Tidak ada atau bukan anggota"),
    )
)]
pub async fn archive_vault(
    State(state): State<AppState>,
    user: CurrentUser,
    ApiPath(vault_id): ApiPath<Uuid>,
) -> AppResult<StatusCode> {
    let mut tx = state.db.begin().await?;
    let (owner, _) = lock_member(&mut tx, vault_id, &user).await?;
    if !owner {
        return Err(not_owner());
    }
    sqlx::query("UPDATE vaults SET archived_at = COALESCE(archived_at, now()) WHERE id = $1")
        .bind(vault_id)
        .execute(&mut *tx)
        .await?;
    tx.commit().await?;
    Ok(StatusCode::NO_CONTENT)
}
