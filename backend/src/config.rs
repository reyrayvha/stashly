use std::net::SocketAddr;

/// Konfigurasi dari environment variable (lihat docs/architecture.md).
#[derive(Debug, Clone)]
pub struct Config {
    pub database_url: String,
    pub addr: SocketAddr,
    /// Untuk cek `aud`/`iss` ID token (ADR-0002).
    pub firebase_project_id: String,
}

impl Config {
    pub fn from_env() -> Result<Self, String> {
        let database_url =
            std::env::var("DATABASE_URL").map_err(|_| "DATABASE_URL belum di-set".to_string())?;
        let port: u16 = std::env::var("PORT")
            .ok()
            .map(|p| p.parse().map_err(|_| format!("PORT tidak valid: {p}")))
            .transpose()?
            .unwrap_or(8080);
        let firebase_project_id = std::env::var("FIREBASE_PROJECT_ID")
            .ok()
            .filter(|v| !v.trim().is_empty())
            .ok_or_else(|| "FIREBASE_PROJECT_ID belum di-set".to_string())?;
        Ok(Self {
            database_url,
            addr: SocketAddr::from(([0, 0, 0, 0], port)),
            firebase_project_id,
        })
    }
}
