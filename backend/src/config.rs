use std::net::SocketAddr;

/// Konfigurasi dari environment variable (lihat docs/architecture.md).
#[derive(Debug, Clone)]
pub struct Config {
    pub database_url: String,
    pub addr: SocketAddr,
    /// Untuk cek `aud`/`iss` ID token (ADR-0002).
    pub firebase_project_id: String,
    /// Email kontak di halaman publik `/hapus-akun` dan `/privasi` (AUTH-023).
    pub contact_email: String,
    /// Jeda antar tick loop notifikasi (ADR-0004). Default 60 detik.
    pub job_interval_secs: u64,
    /// Push aktif hanya bila `GOOGLE_APPLICATION_CREDENTIALS` di-set (service account FCM).
    pub push_enabled: bool,
}

impl Config {
    pub fn from_env() -> Result<Self, String> {
        let database_url =
            std::env::var("DATABASE_URL").map_err(|_| "DATABASE_URL belum di-set".to_string())?;
        let contact_email = std::env::var("CONTACT_EMAIL")
            .ok()
            .map(|v| v.trim().to_string())
            .filter(|v| valid_contact_email(v))
            .ok_or_else(|| {
                "CONTACT_EMAIL belum di-set atau bukan alamat email valid".to_string()
            })?;
        let port: u16 = std::env::var("PORT")
            .ok()
            .map(|p| p.parse().map_err(|_| format!("PORT tidak valid: {p}")))
            .transpose()?
            .unwrap_or(8080);
        let firebase_project_id = std::env::var("FIREBASE_PROJECT_ID")
            .ok()
            .filter(|v| !v.trim().is_empty())
            .ok_or_else(|| "FIREBASE_PROJECT_ID belum di-set".to_string())?;
        let job_interval_secs: u64 = std::env::var("JOB_INTERVAL_SECS")
            .ok()
            .map(|v| {
                v.parse()
                    .map_err(|_| format!("JOB_INTERVAL_SECS tidak valid: {v}"))
            })
            .transpose()?
            .unwrap_or(60);
        if job_interval_secs == 0 {
            return Err("JOB_INTERVAL_SECS harus > 0".into());
        }
        let push_enabled =
            std::env::var("GOOGLE_APPLICATION_CREDENTIALS").is_ok_and(|v| !v.trim().is_empty());
        Ok(Self {
            database_url,
            addr: SocketAddr::from(([0, 0, 0, 0], port)),
            firebase_project_id,
            contact_email,
            job_interval_secs,
            push_enabled,
        })
    }
}

/// Alamat email sederhana yang aman ditaruh di HTML dan `mailto:`: satu `@`, domain bertitik,
/// tanpa spasi atau karakter `<>"'&,;()`.
pub fn valid_contact_email(s: &str) -> bool {
    let Some((local, domain)) = s.split_once('@') else {
        return false;
    };
    s.len() <= 254
        && !local.is_empty()
        && !domain.contains('@')
        && domain.contains('.')
        && !domain.starts_with('.')
        && !domain.ends_with('.')
        && !s
            .chars()
            .any(|c| c.is_whitespace() || c.is_control() || "<>\"'&,;()".contains(c))
}

#[cfg(test)]
mod tests {
    use super::valid_contact_email;

    #[test]
    fn contact_email_accepts_plain_addresses() {
        assert!(valid_contact_email("kontak@contoh.id"));
        assert!(valid_contact_email("privasi+stashly@sub.contoh.co.id"));
    }

    #[test]
    fn contact_email_rejects_unsafe_or_malformed() {
        for bad in [
            "",
            "tanpa-at",
            "@contoh.id",
            "a@b",
            "a@@contoh.id",
            "a b@contoh.id",
            "a@contoh.id.",
            "a@.contoh.id",
            "a\"x@contoh.id",
            "<b>@contoh.id",
            "a@contoh.id,b@contoh.id",
            "a&b@contoh.id",
        ] {
            assert!(!valid_contact_email(bad), "{bad:?}");
        }
    }
}
