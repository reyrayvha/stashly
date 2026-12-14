//! Otorisasi kepemilikan — AUTH-031: resource milik orang lain → `404`, bukan `403`.
//! Dengan begitu API tidak membocorkan apakah sebuah ID ada.
//!
//! Pola pakai di setiap handler yang menerima ID di path:
//! 1. Ambil ID lewat [`ApiPath`] (ID rusak → 404).
//! 2. Cek resource induk: [`owned`] untuk goal/langganan/family plan, [`vault_role`] untuk brankas.
//! 3. Query anak (setoran, anggota plan, dst.) SELALU difilter ID induk juga, mis.
//!    `WHERE id = $entry AND goal_id = $goal`, supaya entry dari goal lain ikut jadi 404.
//!
//! Query daftar (`GET /goals`, dst.) tidak memakai helper ini: cukup `WHERE user_id = $1`.

use axum::{
    extract::{FromRequestParts, Path},
    http::request::Parts,
};
use serde::de::DeserializeOwned;
use sqlx::PgPool;
use uuid::Uuid;

use crate::{
    auth::CurrentUser,
    error::{AppError, AppResult},
};

/// Resource yang dimiliki tepat satu pengguna.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Owned {
    /// `goals.user_id`
    Goal,
    /// `subscriptions.user_id`
    Subscription,
    /// `family_plans.host_id` — hanya host yang memakai Stashly untuk plan itu.
    FamilyPlan,
}

impl Owned {
    /// SQL statis per jenis; tidak ada nama tabel dari input.
    fn exists_sql(self) -> &'static str {
        match self {
            Owned::Goal => "SELECT EXISTS (SELECT 1 FROM goals WHERE id = $1 AND user_id = $2)",
            Owned::Subscription => {
                "SELECT EXISTS (SELECT 1 FROM subscriptions WHERE id = $1 AND user_id = $2)"
            }
            Owned::FamilyPlan => {
                "SELECT EXISTS (SELECT 1 FROM family_plans WHERE id = $1 AND host_id = $2)"
            }
        }
    }
}

/// `Ok(())` bila `id` ada DAN milik `user`; selain itu `404 NOT_FOUND`.
pub async fn owned(db: &PgPool, kind: Owned, id: Uuid, user: &CurrentUser) -> AppResult<()> {
    let ok: bool = sqlx::query_scalar(kind.exists_sql())
        .bind(id)
        .bind(user.id)
        .fetch_one(db)
        .await?;
    if ok { Ok(()) } else { Err(AppError::NotFound) }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum VaultRole {
    Owner,
    Member,
}

impl VaultRole {
    pub fn is_owner(self) -> bool {
        self == VaultRole::Owner
    }
}

/// Peran `user` di brankas. Bukan anggota (termasuk yang sudah keluar) atau brankas tidak ada
/// → `404` (VLT-008). Aksi khusus owner dicek pemanggil (anggota biasa → `403 NOT_VAULT_OWNER`).
pub async fn vault_role(db: &PgPool, vault_id: Uuid, user: &CurrentUser) -> AppResult<VaultRole> {
    let role: Option<String> =
        sqlx::query_scalar("SELECT role FROM vault_members WHERE vault_id = $1 AND user_id = $2")
            .bind(vault_id)
            .bind(user.id)
            .fetch_optional(db)
            .await?;
    match role.as_deref() {
        Some("owner") => Ok(VaultRole::Owner),
        Some("member") => Ok(VaultRole::Member),
        Some(other) => Err(AppError::Internal(format!(
            "role brankas tak dikenal: {other}"
        ))),
        None => Err(AppError::NotFound),
    }
}

/// Seperti `axum::extract::Path`, tetapi parameter yang tidak valid (mis. bukan UUID)
/// dibalas `404 NOT_FOUND` berbentuk JSON — sama seperti ID yang tidak ada.
pub struct ApiPath<T>(pub T);

impl<S, T> FromRequestParts<S> for ApiPath<T>
where
    T: DeserializeOwned + Send,
    S: Send + Sync,
{
    type Rejection = AppError;

    async fn from_request_parts(parts: &mut Parts, state: &S) -> Result<Self, AppError> {
        match Path::<T>::from_request_parts(parts, state).await {
            Ok(Path(v)) => Ok(Self(v)),
            Err(rejection) => {
                tracing::debug!(%rejection, "parameter path ditolak");
                Err(AppError::NotFound)
            }
        }
    }
}
