//! Stashly API — satu monolit modular (ADR-0001).

pub mod account;
pub mod auth;
pub mod authz;
pub mod config;
pub mod dashboard;
pub mod devices;
pub mod error;
pub mod extract;
pub mod family_plans;
pub mod firebase_admin;
pub mod goals;
pub mod health;
pub mod me;
pub mod money;
pub mod notify;
pub mod openapi;
pub mod pages;
pub mod style;
pub mod subscriptions;
pub mod time;
pub mod vaults;

use std::sync::Arc;

use axum::Router;
use sqlx::PgPool;

/// State bersama untuk semua handler.
#[derive(Clone)]
pub struct AppState {
    pub db: PgPool,
    pub auth: Arc<auth::FirebaseVerifier>,
    /// Email kontak untuk halaman publik (AUTH-023).
    pub contact_email: Arc<str>,
}

/// Router lengkap. Semua endpoint berada di bawah `/v1` (lihat `servers` di api/openapi.yaml).
pub fn app(state: AppState) -> Router {
    let v1 = Router::new()
        .merge(health::routes())
        .merge(me::routes())
        .merge(devices::routes())
        .merge(goals::routes())
        .merge(subscriptions::routes())
        .merge(vaults::routes())
        .merge(family_plans::routes())
        .merge(dashboard::routes());
    Router::new()
        .nest("/v1", v1)
        // Halaman web publik di luar `/v1` (ditautkan di Play Console).
        .merge(pages::routes())
        // Route tak dikenal tetap memakai bentuk error JSON (AUTH-030).
        .fallback(|| async { error::AppError::NotFound })
        .with_state(state)
}
