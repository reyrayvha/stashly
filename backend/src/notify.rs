//! Push notifikasi lewat FCM HTTP v1 + loop outbox `reminders` (ADR-0004, AUTH-013).
//!
//! Alur satu tick ([`run_once`]):
//! 1. Klaim ≤ [`BATCH`] reminder jatuh tempo dengan `FOR UPDATE SKIP LOCKED` di satu transaksi,
//!    sehingga 2 instance tidak pernah memproses baris yang sama (SUB-022).
//! 2. Render isi push per `kind` lewat fungsi `render` dari fitur (SUB-024, VLT-030/031).
//!    Kind yang belum punya renderer dibiarkan pending, tidak hilang.
//! 3. Kirim ke semua perangkat penerima. Token `UNREGISTERED` dihapus (AUTH-013).
//! 4. Tandai `sent` / `skipped`, atau tambah `attempts` untuk error sementara
//!    (dicoba lagi tick berikutnya, `failed` setelah [`MAX_ATTEMPTS`]).
//!
//! Jaminannya "paling sedikit sekali": bila proses mati setelah FCM menerima tetapi sebelum
//! commit, push bisa terkirim ulang satu kali. Tidak ada duplikat dalam kondisi normal.

use std::{future::Future, sync::Arc, time::Duration};

use chrono::{DateTime, Utc};
use serde::Deserialize;
use serde_json::json;
use sqlx::{PgPool, Postgres, Transaction};
use uuid::Uuid;

use crate::error::{AppError, AppResult};

pub const BATCH: i64 = 100;
pub const MAX_ATTEMPTS: i16 = 5;
pub const FCM_SCOPE: &str = "https://www.googleapis.com/auth/firebase.messaging";
const FCM_BASE: &str = "https://fcm.googleapis.com";

/// Isi push yang sudah dirender.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Push {
    pub title: String,
    pub body: String,
    /// Deep link di app, mis. `/radar`.
    pub route: Option<String>,
}

/// Hasil renderer fitur untuk satu reminder.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum Render {
    Send(Push),
    /// Tidak perlu dikirim lagi (mis. langganan sudah diarsipkan, SUB-023).
    Skip,
    /// Kind ini belum punya renderer; biarkan pending.
    Unsupported,
}

#[derive(Debug, Clone, sqlx::FromRow)]
pub struct Reminder {
    pub id: Uuid,
    pub user_id: Uuid,
    pub kind: String,
    pub ref_id: Uuid,
    pub due_at: DateTime<Utc>,
    pub attempts: i16,
}

/// Hasil kirim ke satu token perangkat.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum SendOutcome {
    Delivered,
    /// Token tidak berlaku lagi (app di-uninstall, dsb.) → hapus (AUTH-013).
    Unregistered,
    /// Error sementara (jaringan, 429, 5xx, token OAuth): coba lagi nanti.
    Retry(String),
    /// Ditolak permanen untuk token ini (mis. `INVALID_ARGUMENT`): jangan dicoba lagi.
    Rejected(String),
}

/// Sumber token OAuth Google. Dipakai juga oleh `firebase_admin`.
pub(crate) enum TokenSource {
    Gcp(Arc<dyn gcp_auth::TokenProvider>),
    Static(String),
}

impl TokenSource {
    pub(crate) async fn from_env() -> Result<Self, String> {
        let provider = gcp_auth::provider().await.map_err(|e| e.to_string())?;
        Ok(Self::Gcp(provider))
    }

    pub(crate) async fn bearer(&self, scope: &str) -> Result<String, String> {
        match self {
            TokenSource::Static(t) => Ok(t.clone()),
            TokenSource::Gcp(p) => p
                .token(&[scope])
                .await
                .map(|t| t.as_str().to_string())
                .map_err(|e| e.to_string()),
        }
    }
}

/// Klien FCM HTTP v1. Token OAuth di-cache oleh `gcp_auth`.
pub struct FcmClient {
    http: reqwest::Client,
    send_url: String,
    auth: TokenSource,
}

impl FcmClient {
    /// Produksi: kredensial dari `GOOGLE_APPLICATION_CREDENTIALS` (service account).
    pub async fn from_env(project_id: &str) -> Result<Self, String> {
        Ok(Self::build(
            FCM_BASE,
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
            send_url: format!(
                "{}/v1/projects/{project_id}/messages:send",
                base_url.trim_end_matches('/')
            ),
            auth,
        }
    }

    pub async fn send(&self, device_token: &str, push: &Push) -> SendOutcome {
        let bearer = match self.auth.bearer(FCM_SCOPE).await {
            Ok(b) => b,
            Err(e) => return SendOutcome::Retry(format!("token OAuth: {e}")),
        };
        let mut message = json!({
            "token": device_token,
            "notification": { "title": push.title, "body": push.body },
            "android": { "priority": "high" },
        });
        if let Some(route) = &push.route {
            message["data"] = json!({ "route": route });
        }
        let res = match self
            .http
            .post(&self.send_url)
            .bearer_auth(bearer)
            .json(&json!({ "message": message }))
            .send()
            .await
        {
            Ok(r) => r,
            Err(e) => return SendOutcome::Retry(e.to_string()),
        };
        let status = res.status();
        if status.is_success() {
            return SendOutcome::Delivered;
        }
        let body = res.text().await.unwrap_or_default();
        classify_error(status.as_u16(), &body)
    }
}

#[derive(Deserialize)]
struct FcmErrorBody {
    error: FcmError,
}

#[derive(Deserialize)]
struct FcmError {
    #[serde(default)]
    status: String,
    #[serde(default)]
    details: Vec<FcmErrorDetail>,
}

#[derive(Deserialize)]
struct FcmErrorDetail {
    #[serde(rename = "errorCode", default)]
    error_code: Option<String>,
}

/// Petakan respons gagal FCM v1 ke [`SendOutcome`].
/// Ref: https://firebase.google.com/docs/reference/fcm/rest/v1/ErrorCode
pub fn classify_error(status: u16, body: &str) -> SendOutcome {
    let parsed = serde_json::from_str::<FcmErrorBody>(body).ok();
    let code = parsed
        .as_ref()
        .and_then(|b| b.error.details.iter().find_map(|d| d.error_code.clone()))
        .or_else(|| parsed.as_ref().map(|b| b.error.status.clone()))
        .unwrap_or_default();
    match (status, code.as_str()) {
        (_, "UNREGISTERED") => SendOutcome::Unregistered,
        (429 | 500..=599, _) | (_, "UNAVAILABLE" | "INTERNAL" | "QUOTA_EXCEEDED") => {
            SendOutcome::Retry(format!("{status} {code}"))
        }
        // 401/403: kredensial server bermasalah, bukan salah token perangkat.
        (401 | 403, _) => SendOutcome::Retry(format!("{status} {code}")),
        _ => SendOutcome::Rejected(format!("{status} {code}")),
    }
}

/// Ringkasan satu tick, untuk log dan test.
#[derive(Debug, Default, Clone, PartialEq, Eq)]
pub struct Stats {
    pub sent: u32,
    pub skipped: u32,
    pub retried: u32,
    pub failed: u32,
    pub unsupported: u32,
    pub tokens_removed: u32,
}

/// Proses satu batch reminder jatuh tempo. Lihat dok modul.
pub async fn run_once<F, Fut>(db: &PgPool, fcm: &FcmClient, render: F) -> AppResult<Stats>
where
    F: Fn(PgPool, Reminder) -> Fut,
    Fut: Future<Output = AppResult<Render>>,
{
    let mut tx = db.begin().await?;
    let due: Vec<Reminder> = sqlx::query_as(
        "SELECT id, user_id, kind, ref_id, due_at, attempts FROM reminders
         WHERE sent_at IS NULL AND due_at <= now()
         ORDER BY due_at
         LIMIT $1
         FOR UPDATE SKIP LOCKED",
    )
    .bind(BATCH)
    .fetch_all(&mut *tx)
    .await?;

    let mut stats = Stats::default();
    for reminder in due {
        process(&mut tx, db, fcm, &render, reminder, &mut stats).await?;
    }
    tx.commit().await?;
    Ok(stats)
}

async fn process<F, Fut>(
    tx: &mut Transaction<'_, Postgres>,
    db: &PgPool,
    fcm: &FcmClient,
    render: &F,
    reminder: Reminder,
    stats: &mut Stats,
) -> AppResult<()>
where
    F: Fn(PgPool, Reminder) -> Fut,
    Fut: Future<Output = AppResult<Render>>,
{
    let id = reminder.id;
    let user_id = reminder.user_id;
    let attempts = reminder.attempts;

    let push = match render(db.clone(), reminder).await? {
        Render::Unsupported => {
            stats.unsupported += 1;
            return Ok(());
        }
        Render::Skip => {
            stats.skipped += 1;
            return finish(tx, id, "skipped").await;
        }
        Render::Send(push) => push,
    };

    // Saklar global pengguna (SUB-023, VLT-030).
    let enabled: bool = sqlx::query_scalar("SELECT notify_enabled FROM users WHERE id = $1")
        .bind(user_id)
        .fetch_one(&mut **tx)
        .await?;
    let tokens: Vec<String> = if enabled {
        sqlx::query_scalar("SELECT fcm_token FROM devices WHERE user_id = $1")
            .bind(user_id)
            .fetch_all(&mut **tx)
            .await?
    } else {
        Vec::new()
    };

    let (mut delivered, mut retry) = (false, None);
    for token in &tokens {
        match fcm.send(token, &push).await {
            SendOutcome::Delivered => delivered = true,
            SendOutcome::Unregistered => {
                sqlx::query("DELETE FROM devices WHERE fcm_token = $1")
                    .bind(token)
                    .execute(&mut **tx)
                    .await?;
                stats.tokens_removed += 1;
            }
            SendOutcome::Retry(e) => retry = Some(e),
            SendOutcome::Rejected(e) => {
                tracing::warn!(reminder = %id, error = %e, "FCM menolak token");
            }
        }
    }

    if delivered {
        stats.sent += 1;
        finish(tx, id, "sent").await
    } else if let Some(e) = retry {
        if attempts + 1 >= MAX_ATTEMPTS {
            tracing::error!(reminder = %id, error = %e, "push gagal permanen");
            stats.failed += 1;
            sqlx::query(
                "UPDATE reminders SET attempts = attempts + 1, sent_at = now(), outcome = 'failed'
                 WHERE id = $1",
            )
            .bind(id)
            .execute(&mut **tx)
            .await?;
        } else {
            tracing::warn!(reminder = %id, error = %e, "push dicoba lagi tick berikutnya");
            stats.retried += 1;
            sqlx::query("UPDATE reminders SET attempts = attempts + 1 WHERE id = $1")
                .bind(id)
                .execute(&mut **tx)
                .await?;
        }
        Ok(())
    } else {
        // Notifikasi dimatikan, tidak ada perangkat, atau semua token mati/ditolak.
        stats.skipped += 1;
        finish(tx, id, "skipped").await
    }
}

async fn finish(tx: &mut Transaction<'_, Postgres>, id: Uuid, outcome: &str) -> AppResult<()> {
    sqlx::query("UPDATE reminders SET sent_at = now(), outcome = $2 WHERE id = $1")
        .bind(id)
        .bind(outcome)
        .execute(&mut **tx)
        .await?;
    Ok(())
}

/// Renderer produksi. Setiap fitur menambah cabang `kind`-nya di sini bersama PR yang mulai
/// menyisipkan reminder kind itu (`subscription_due` di `subscriptions::push`, `vault_*` di `vaults::push`).
pub async fn render(db: PgPool, reminder: Reminder) -> AppResult<Render> {
    match reminder.kind.as_str() {
        "subscription_due" => crate::subscriptions::push::render_due(db, reminder).await,
        "vault_deposit" => crate::vaults::push::render_deposit(db, reminder).await,
        "vault_reached" => crate::vaults::push::render_reached(db, reminder).await,
        other => Err(AppError::Internal(format!(
            "kind reminder tak dikenal: {other}"
        ))),
    }
}

/// Loop latar: satu tick per `interval`, error dicatat lalu dilanjutkan.
pub async fn run_loop(db: PgPool, fcm: Arc<FcmClient>, interval: Duration) {
    let mut ticker = tokio::time::interval(interval);
    ticker.set_missed_tick_behavior(tokio::time::MissedTickBehavior::Delay);
    loop {
        ticker.tick().await;
        match run_once(&db, &fcm, render).await {
            Ok(s) if s != Stats::default() => tracing::info!(?s, "tick notifikasi"),
            Ok(_) => {}
            Err(e) => tracing::error!(error = %e, "tick notifikasi gagal"),
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    const UNREGISTERED: &str = r#"{"error":{"code":404,"message":"Requested entity was not found.","status":"NOT_FOUND",
        "details":[{"@type":"type.googleapis.com/google.firebase.fcm.v1.FcmError","errorCode":"UNREGISTERED"}]}}"#;

    #[test]
    fn auth_013_unregistered_is_detected_from_error_code() {
        assert_eq!(classify_error(404, UNREGISTERED), SendOutcome::Unregistered);
    }

    #[test]
    fn transient_errors_are_retried() {
        assert!(matches!(classify_error(503, "{}"), SendOutcome::Retry(_)));
        assert!(matches!(classify_error(429, ""), SendOutcome::Retry(_)));
        assert!(matches!(classify_error(401, ""), SendOutcome::Retry(_)));
        let unavailable =
            r#"{"error":{"status":"UNAVAILABLE","details":[{"errorCode":"UNAVAILABLE"}]}}"#;
        assert!(matches!(
            classify_error(500, unavailable),
            SendOutcome::Retry(_)
        ));
    }

    #[test]
    fn invalid_token_is_rejected_not_deleted() {
        let invalid = r#"{"error":{"status":"INVALID_ARGUMENT","details":[{"errorCode":"INVALID_ARGUMENT"}]}}"#;
        assert!(matches!(
            classify_error(400, invalid),
            SendOutcome::Rejected(_)
        ));
    }
}
