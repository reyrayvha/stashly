use std::sync::Arc;

use sqlx::postgres::PgPoolOptions;
use stashly_api::{
    AppState, app,
    auth::{FirebaseVerifier, KeyStore},
    config::Config,
};
use tracing_subscriber::EnvFilter;

#[tokio::main]
async fn main() {
    let _ = dotenvy::dotenv();
    tracing_subscriber::fmt()
        .with_env_filter(EnvFilter::try_from_default_env().unwrap_or_else(|_| "info".into()))
        .init();

    let config = Config::from_env().unwrap_or_else(|e| panic!("konfigurasi: {e}"));

    let db = PgPoolOptions::new()
        .max_connections(10)
        .connect(&config.database_url)
        .await
        .expect("tidak bisa terhubung ke database");
    sqlx::migrate!("./migrations")
        .run(&db)
        .await
        .expect("migrasi gagal");

    let listener = tokio::net::TcpListener::bind(config.addr)
        .await
        .expect("tidak bisa bind port");
    tracing::info!("Stashly API mendengarkan di {}", config.addr);
    let auth = Arc::new(FirebaseVerifier::new(
        config.firebase_project_id,
        KeyStore::google(),
    ));
    axum::serve(listener, app(AppState { db, auth }))
        .with_graceful_shutdown(async {
            let _ = tokio::signal::ctrl_c().await;
        })
        .await
        .expect("server berhenti dengan error");
}
