use std::{sync::Arc, time::Duration};

use sqlx::postgres::PgPoolOptions;
use stashly_api::{
    AppState, app,
    auth::{FirebaseVerifier, KeyStore},
    config::Config,
    firebase_admin::{self, FirebaseAdmin},
    notify::{self, FcmClient},
    subscriptions,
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
    // Perpanjangan/arsip langganan tidak butuh FCM, jadi selalu aktif.
    tokio::spawn(subscriptions::rollover::run_loop(
        db.clone(),
        Duration::from_secs(config.job_interval_secs),
    ));
    if config.push_enabled {
        let fcm = FcmClient::from_env(&config.firebase_project_id)
            .await
            .unwrap_or_else(|e| panic!("kredensial FCM tidak bisa dimuat: {e}"));
        tokio::spawn(notify::run_loop(
            db.clone(),
            Arc::new(fcm),
            Duration::from_secs(config.job_interval_secs),
        ));
        let admin = FirebaseAdmin::from_env(&config.firebase_project_id)
            .await
            .unwrap_or_else(|e| panic!("kredensial Firebase admin tidak bisa dimuat: {e}"));
        tokio::spawn(firebase_admin::run_loop(
            db.clone(),
            Arc::new(admin),
            Duration::from_secs(config.job_interval_secs),
        ));
        tracing::info!(
            "loop notifikasi dan hapus user Firebase aktif tiap {} detik",
            config.job_interval_secs
        );
    } else {
        tracing::warn!(
            "GOOGLE_APPLICATION_CREDENTIALS belum di-set: push notifikasi dan penghapusan user Firebase NONAKTIF"
        );
    }

    let contact_email: Arc<str> = config.contact_email.as_str().into();
    let auth = Arc::new(FirebaseVerifier::new(
        config.firebase_project_id,
        KeyStore::google(),
    ));
    axum::serve(
        listener,
        app(AppState {
            db,
            auth,
            contact_email,
        }),
    )
    .with_graceful_shutdown(async {
        let _ = tokio::signal::ctrl_c().await;
    })
    .await
    .expect("server berhenti dengan error");
}
