use std::net::SocketAddr;

/// Konfigurasi dari environment variable (lihat docs/architecture.md).
#[derive(Debug, Clone)]
pub struct Config {
    pub database_url: String,
    pub addr: SocketAddr,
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
        Ok(Self {
            database_url,
            addr: SocketAddr::from(([0, 0, 0, 0], port)),
        })
    }
}
