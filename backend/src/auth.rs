//! Autentikasi Firebase (ADR-0002): verifikasi ID token + extractor `CurrentUser`.
//! AUTH-003 (token tidak valid → 401), AUTH-004 (upsert user di request pertama).

use std::{
    collections::HashMap,
    time::{Duration, Instant, SystemTime, UNIX_EPOCH},
};

use axum::{extract::FromRequestParts, http::request::Parts};
use chrono_tz::Tz;
use jsonwebtoken::{Algorithm, DecodingKey, Validation, decode, decode_header, jwk::JwkSet};
use serde::Deserialize;
use sqlx::PgPool;
use tokio::sync::RwLock;
use uuid::Uuid;

use crate::{
    AppState,
    error::AppError,
    time::{DEFAULT_TZ, parse_tz},
};

/// Kunci publik Google untuk token Firebase, format JWK.
pub const GOOGLE_JWKS_URL: &str =
    "https://www.googleapis.com/service_accounts/v1/jwk/securetoken@system.gserviceaccount.com";

/// Toleransi selisih jam antara HP, Google, dan server.
const LEEWAY_SECS: u64 = 30;
/// Jeda minimum antar pengambilan ulang kunci saat `kid` tidak dikenal.
const MIN_REFETCH: Duration = Duration::from_secs(60);
/// Umur cache bila header `Cache-Control` tidak bisa dibaca.
const DEFAULT_MAX_AGE: Duration = Duration::from_secs(3600);

/// Klaim yang dipakai dari ID token. `exp`, `aud`, `iss` dicek oleh `jsonwebtoken`.
#[derive(Debug, Clone, Deserialize)]
pub struct FirebaseClaims {
    pub sub: String,
    pub iat: u64,
    #[serde(default)]
    pub auth_time: Option<u64>,
    #[serde(default)]
    pub email: Option<String>,
    #[serde(default)]
    pub name: Option<String>,
}

#[derive(Debug, thiserror::Error)]
pub enum AuthError {
    #[error("token tidak valid: {0}")]
    Invalid(String),
    #[error("gagal mengambil kunci publik: {0}")]
    KeyFetch(String),
}

impl From<AuthError> for AppError {
    fn from(e: AuthError) -> Self {
        match e {
            AuthError::Invalid(reason) => {
                tracing::debug!(%reason, "token ditolak");
                AppError::Unauthenticated
            }
            // Google tidak terjangkau bukan salah pengguna: jangan paksa logout (401).
            AuthError::KeyFetch(reason) => {
                tracing::warn!(%reason, "kunci publik Google tidak bisa diambil");
                AppError::Unavailable
            }
        }
    }
}

enum KeySource {
    Google { http: reqwest::Client, url: String },
    Fixed,
}

struct Cache {
    keys: HashMap<String, DecodingKey>,
    expires_at: Option<Instant>,
    last_fetch: Option<Instant>,
}

/// Cache kunci publik per `kid`, diperbarui sesuai `Cache-Control: max-age`.
pub struct KeyStore {
    source: KeySource,
    cache: RwLock<Cache>,
}

impl KeyStore {
    /// Kunci asli dari Google (produksi).
    pub fn google() -> Self {
        Self {
            source: KeySource::Google {
                http: reqwest::Client::builder()
                    .timeout(Duration::from_secs(5))
                    .build()
                    .expect("klien HTTP"),
                url: GOOGLE_JWKS_URL.to_string(),
            },
            cache: RwLock::new(Cache {
                keys: HashMap::new(),
                expires_at: None,
                last_fetch: None,
            }),
        }
    }

    /// Kunci tetap, tanpa jaringan. Hanya untuk test; tidak bisa dipilih lewat konfigurasi.
    pub fn fixed(keys: impl IntoIterator<Item = (String, DecodingKey)>) -> Self {
        Self {
            source: KeySource::Fixed,
            cache: RwLock::new(Cache {
                keys: keys.into_iter().collect(),
                expires_at: None,
                last_fetch: None,
            }),
        }
    }

    async fn key(&self, kid: &str) -> Result<DecodingKey, AuthError> {
        {
            let cache = self.cache.read().await;
            let fresh = cache.expires_at.is_none_or(|t| Instant::now() < t);
            if fresh && let Some(k) = cache.keys.get(kid) {
                return Ok(k.clone());
            }
        }
        let KeySource::Google { http, url } = &self.source else {
            return Err(AuthError::Invalid(format!("kid tidak dikenal: {kid}")));
        };

        let mut cache = self.cache.write().await;
        // Request lain mungkin sudah memperbarui cache saat kita menunggu lock.
        let fresh = cache.expires_at.is_some_and(|t| Instant::now() < t);
        let recently = cache.last_fetch.is_some_and(|t| t.elapsed() < MIN_REFETCH);
        if !(fresh && recently) {
            let (keys, max_age) = fetch_google_keys(http, url).await?;
            cache.keys = keys;
            cache.expires_at = Some(Instant::now() + max_age);
            cache.last_fetch = Some(Instant::now());
        }
        cache
            .keys
            .get(kid)
            .cloned()
            .ok_or_else(|| AuthError::Invalid(format!("kid tidak dikenal: {kid}")))
    }
}

async fn fetch_google_keys(
    http: &reqwest::Client,
    url: &str,
) -> Result<(HashMap<String, DecodingKey>, Duration), AuthError> {
    let res = http
        .get(url)
        .send()
        .await
        .and_then(|r| r.error_for_status())
        .map_err(|e| AuthError::KeyFetch(e.to_string()))?;
    let max_age = res
        .headers()
        .get(reqwest::header::CACHE_CONTROL)
        .and_then(|v| v.to_str().ok())
        .and_then(parse_max_age)
        .unwrap_or(DEFAULT_MAX_AGE);
    let set: JwkSet = res
        .json()
        .await
        .map_err(|e| AuthError::KeyFetch(e.to_string()))?;
    let keys = set
        .keys
        .iter()
        .filter_map(|jwk| {
            let kid = jwk.common.key_id.clone()?;
            DecodingKey::from_jwk(jwk).ok().map(|k| (kid, k))
        })
        .collect();
    Ok((keys, max_age))
}

/// Ambil `max-age` dari header `Cache-Control`, mis. `public, max-age=19830, must-revalidate`.
fn parse_max_age(header: &str) -> Option<Duration> {
    header
        .split(',')
        .find_map(|part| part.trim().strip_prefix("max-age="))
        .and_then(|v| v.parse().ok())
        .map(Duration::from_secs)
}

/// Pemverifikasi ID token Firebase untuk satu proyek.
pub struct FirebaseVerifier {
    project_id: String,
    keys: KeyStore,
}

impl FirebaseVerifier {
    pub fn new(project_id: impl Into<String>, keys: KeyStore) -> Self {
        Self {
            project_id: project_id.into(),
            keys,
        }
    }

    /// Aturan: https://firebase.google.com/docs/auth/admin/verify-id-tokens
    pub async fn verify(&self, token: &str) -> Result<FirebaseClaims, AuthError> {
        let header = decode_header(token).map_err(|e| AuthError::Invalid(e.to_string()))?;
        if header.alg != Algorithm::RS256 {
            return Err(AuthError::Invalid(format!("alg {:?}", header.alg)));
        }
        let kid = header
            .kid
            .ok_or_else(|| AuthError::Invalid("kid kosong".into()))?;
        let key = self.keys.key(&kid).await?;

        let mut v = Validation::new(Algorithm::RS256);
        v.leeway = LEEWAY_SECS;
        v.set_audience(&[&self.project_id]);
        v.set_issuer(&[format!(
            "https://securetoken.google.com/{}",
            self.project_id
        )]);
        v.set_required_spec_claims(&["exp", "aud", "iss", "sub"]);
        let claims = decode::<FirebaseClaims>(token, &key, &v)
            .map_err(|e| AuthError::Invalid(e.to_string()))?
            .claims;

        let now = SystemTime::now()
            .duration_since(UNIX_EPOCH)
            .expect("jam sistem")
            .as_secs();
        if claims.iat > now + LEEWAY_SECS {
            return Err(AuthError::Invalid("iat di masa depan".into()));
        }
        if claims.auth_time.is_some_and(|t| t > now + LEEWAY_SECS) {
            return Err(AuthError::Invalid("auth_time di masa depan".into()));
        }
        if claims.sub.is_empty() || claims.sub.len() > 128 {
            return Err(AuthError::Invalid("sub kosong/terlalu panjang".into()));
        }
        Ok(claims)
    }
}

/// Pengguna yang sedang login. Pakai sebagai argumen handler.
#[derive(Debug, Clone)]
pub struct CurrentUser {
    pub id: Uuid,
    pub firebase_uid: String,
    pub tz: Tz,
}

impl FromRequestParts<AppState> for CurrentUser {
    type Rejection = AppError;

    async fn from_request_parts(parts: &mut Parts, state: &AppState) -> Result<Self, AppError> {
        let token = bearer_token(parts).ok_or(AppError::Unauthenticated)?;
        let claims = state.auth.verify(token).await?;
        upsert_user(&state.db, &claims).await
    }
}

fn bearer_token(parts: &Parts) -> Option<&str> {
    let value = parts
        .headers
        .get(axum::http::header::AUTHORIZATION)?
        .to_str()
        .ok()?;
    let (scheme, token) = value.split_once(' ')?;
    (scheme.eq_ignore_ascii_case("bearer") && !token.trim().is_empty()).then(|| token.trim())
}

/// AUTH-004: nama tampilan = nama di token, atau bagian email sebelum `@`, maksimal 24 karakter.
pub fn initial_display_name(name: Option<&str>, email: Option<&str>) -> String {
    let from_name = name.map(str::trim).filter(|n| !n.is_empty());
    let from_email = email
        .and_then(|e| e.split('@').next())
        .map(str::trim)
        .filter(|n| !n.is_empty());
    from_name
        .or(from_email)
        .unwrap_or("Pengguna")
        .chars()
        .take(24)
        .collect()
}

async fn upsert_user(db: &PgPool, claims: &FirebaseClaims) -> Result<CurrentUser, AppError> {
    let display_name = initial_display_name(claims.name.as_deref(), claims.email.as_deref());
    // Request pertama membuat user; berikutnya hanya memperbarui email. Nama tidak ditimpa,
    // karena pengguna bisa mengubahnya sendiri (AUTH-006).
    let (id, tz): (Uuid, String) = sqlx::query_as(
        "INSERT INTO users (id, firebase_uid, display_name, email)
         VALUES ($1, $2, $3, $4)
         ON CONFLICT (firebase_uid) DO UPDATE SET email = COALESCE(EXCLUDED.email, users.email)
         RETURNING id, tz",
    )
    .bind(Uuid::now_v7())
    .bind(&claims.sub)
    .bind(&display_name)
    .bind(&claims.email)
    .fetch_one(db)
    .await?;
    Ok(CurrentUser {
        id,
        firebase_uid: claims.sub.clone(),
        tz: parse_tz(&tz).unwrap_or(DEFAULT_TZ),
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn auth_004_display_name_prefers_token_name() {
        assert_eq!(
            initial_display_name(Some(" Raka Pratama "), Some("raka@x.id")),
            "Raka Pratama"
        );
    }

    #[test]
    fn auth_004_display_name_falls_back_to_email_prefix() {
        assert_eq!(initial_display_name(None, Some("nadia.p@x.id")), "nadia.p");
        assert_eq!(initial_display_name(Some("  "), Some("bima@x.id")), "bima");
        assert_eq!(initial_display_name(None, None), "Pengguna");
    }

    #[test]
    fn auth_004_display_name_is_truncated_to_24_chars() {
        let long = "Siti Nurhaliza Binti Abdullah Rahman";
        assert_eq!(initial_display_name(Some(long), None).chars().count(), 24);
    }

    #[test]
    fn parses_cache_control_max_age() {
        assert_eq!(
            parse_max_age("public, max-age=19830, must-revalidate, no-transform"),
            Some(Duration::from_secs(19830))
        );
        assert_eq!(parse_max_age("no-cache"), None);
    }
}
