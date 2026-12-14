//! Hapus user di Firebase setelah akunnya terhapus dari Postgres — AUTH-022.
//!
//! `DELETE /me` mencatat `firebase_uid` di `pending_firebase_deletions` dalam transaksinya.
//! Loop di sini memanggil Identity Toolkit `accounts:delete` untuk setiap baris, lalu menghapus
//! barisnya. Kegagalan tidak pernah membatalkan penghapusan data: dicatat lalu dicoba ulang
//! dengan jeda `attempts²` menit (0, 1, 4, 9, 16), maksimal [`MAX_ATTEMPTS`] kali. Setelah itu
//! baris dibiarkan (dicatat sebagai error) untuk ditangani manual.

use std::{sync::Arc, time::Duration};

use serde_json::{Value, json};
use sqlx::PgPool;

use crate::{error::AppResult, notify::TokenSource};

pub const MAX_ATTEMPTS: i16 = 5;
const BATCH: i64 = 50;
const SCOPE: &str = "https://www.googleapis.com/auth/cloud-platform";
const BASE: &str = "https://identitytoolkit.googleapis.com";

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum DeleteOutcome {
    /// Terhapus, atau memang sudah tidak ada (hasil akhirnya sama).
    Deleted,
    /// Gagal sementara atau masalah kredensial server: coba lagi nanti.
    Retry(String),
}

pub struct FirebaseAdmin {
    http: reqwest::Client,
    delete_url: String,
    auth: TokenSource,
}

impl FirebaseAdmin {
    /// Produksi: kredensial dari `GOOGLE_APPLICATION_CREDENTIALS`.
    pub async fn from_env(project_id: &str) -> Result<Self, String> {
        Ok(Self::build(
            BASE,
            project_id,
            TokenSource::from_env().await?,
        ))
    }

    /// Untuk test: endpoint lokal palsu dan token OAuth tetap.
    pub fn with_endpoint(base_url: &str, project_id: &str, bearer: &str) -> Self {
        Self::build(
            base_url,
            project_id,
            TokenSource::Static(bearer.to_string()),
        )
    }

    fn build(base_url: &str, project_id: &str, auth: TokenSource) -> Self {
        Self {
            http: reqwest::Client::builder()
                .timeout(Duration::from_secs(10))
                .build()
                .expect("klien HTTP"),
            delete_url: format!(
                "{}/v1/projects/{project_id}/accounts:delete",
                base_url.trim_end_matches('/')
            ),
            auth,
        }
    }

    pub async fn delete_user(&self, firebase_uid: &str) -> DeleteOutcome {
        let bearer = match self.auth.bearer(SCOPE).await {
            Ok(b) => b,
            Err(e) => return DeleteOutcome::Retry(format!("token OAuth: {e}")),
        };
        let res = match self
            .http
            .post(&self.delete_url)
            .bearer_auth(bearer)
            .json(&json!({ "localId": firebase_uid }))
            .send()
            .await
        {
            Ok(r) => r,
            Err(e) => return DeleteOutcome::Retry(e.to_string()),
        };
        let status = res.status();
        if status.is_success() {
            return DeleteOutcome::Deleted;
        }
        classify_error(status.as_u16(), &res.text().await.unwrap_or_default())
    }
}

/// Respons gagal Identity Toolkit → hasil. `USER_NOT_FOUND` berarti user sudah tidak ada: sukses.
pub fn classify_error(status: u16, body: &str) -> DeleteOutcome {
    let message = serde_json::from_str::<Value>(body)
        .ok()
        .and_then(|v| v["error"]["message"].as_str().map(str::to_string))
        .unwrap_or_default();
    if message.starts_with("USER_NOT_FOUND") {
        DeleteOutcome::Deleted
    } else {
        DeleteOutcome::Retry(format!("{status} {message}"))
    }
}

#[derive(Debug, Default, Clone, PartialEq, Eq)]
pub struct Stats {
    pub deleted: u32,
    pub retried: u32,
    pub gave_up: u32,
}

/// Proses satu batch baris yang sudah waktunya dicoba. Aman dijalankan paralel (`SKIP LOCKED`).
pub async fn run_once(db: &PgPool, admin: &FirebaseAdmin) -> AppResult<Stats> {
    let mut tx = db.begin().await?;
    let due: Vec<(String, i16)> = sqlx::query_as(
        "SELECT firebase_uid, attempts FROM pending_firebase_deletions
         WHERE attempts < $1
           AND created_at + (attempts::int * attempts::int) * interval '1 minute' <= now()
         ORDER BY created_at
         LIMIT $2
         FOR UPDATE SKIP LOCKED",
    )
    .bind(MAX_ATTEMPTS)
    .bind(BATCH)
    .fetch_all(&mut *tx)
    .await?;

    let mut stats = Stats::default();
    for (uid, attempts) in due {
        match admin.delete_user(&uid).await {
            DeleteOutcome::Deleted => {
                sqlx::query("DELETE FROM pending_firebase_deletions WHERE firebase_uid = $1")
                    .bind(&uid)
                    .execute(&mut *tx)
                    .await?;
                stats.deleted += 1;
            }
            DeleteOutcome::Retry(error) => {
                sqlx::query(
                    "UPDATE pending_firebase_deletions SET attempts = attempts + 1
                     WHERE firebase_uid = $1",
                )
                .bind(&uid)
                .execute(&mut *tx)
                .await?;
                if attempts + 1 >= MAX_ATTEMPTS {
                    // Jangan log uid penuh; cukup untuk dicari manual lewat tabelnya.
                    tracing::error!(%error, "hapus user Firebase gagal permanen; perlu ditangani manual");
                    stats.gave_up += 1;
                } else {
                    tracing::warn!(%error, attempt = attempts + 1, "hapus user Firebase dicoba lagi nanti");
                    stats.retried += 1;
                }
            }
        }
    }
    tx.commit().await?;
    Ok(stats)
}

/// Loop latar: satu tick per `interval`; error dicatat lalu dilanjutkan.
pub async fn run_loop(db: PgPool, admin: Arc<FirebaseAdmin>, interval: Duration) {
    let mut ticker = tokio::time::interval(interval);
    ticker.set_missed_tick_behavior(tokio::time::MissedTickBehavior::Delay);
    loop {
        ticker.tick().await;
        match run_once(&db, &admin).await {
            Ok(s) if s != Stats::default() => tracing::info!(?s, "tick hapus user Firebase"),
            Ok(_) => {}
            Err(e) => tracing::error!(error = %e, "tick hapus user Firebase gagal"),
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn auth_022_user_not_found_counts_as_deleted() {
        let body =
            r#"{"error":{"code":400,"message":"USER_NOT_FOUND","status":"INVALID_ARGUMENT"}}"#;
        assert_eq!(classify_error(400, body), DeleteOutcome::Deleted);
    }

    #[test]
    fn auth_022_other_errors_are_retried() {
        let denied = r#"{"error":{"code":403,"message":"PERMISSION_DENIED"}}"#;
        assert!(matches!(
            classify_error(403, denied),
            DeleteOutcome::Retry(_)
        ));
        assert!(matches!(
            classify_error(503, "bukan json"),
            DeleteOutcome::Retry(_)
        ));
    }
}
