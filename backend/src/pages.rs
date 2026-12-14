//! Halaman web publik `/hapus-akun` dan `/privasi` — AUTH-023.
//!
//! Wajib untuk Google Play: tautan hapus akun dan kebijakan privasi harus bisa dibuka tanpa
//! login. HTML statis disisipkan saat kompilasi; hanya `{{EMAIL}}` (dari `CONTACT_EMAIL`) dan
//! `{{UPDATED}}` yang diganti saat request. Tanpa script dan tanpa sumber eksternal.

use axum::{
    Router,
    extract::State,
    http::header,
    response::{IntoResponse, Response},
    routing::get,
};

use crate::AppState;

const HAPUS_AKUN: &str = include_str!("pages/hapus-akun.html");
const PRIVASI: &str = include_str!("pages/privasi.html");
/// Ubah tanggal ini setiap isi `privasi.html` atau `hapus-akun.html` berubah.
const UPDATED: &str = "14 Desember 2026";

pub fn routes() -> Router<AppState> {
    Router::new()
        .route("/hapus-akun", get(hapus_akun))
        .route("/privasi", get(privasi))
}

async fn hapus_akun(State(state): State<AppState>) -> Response {
    page(HAPUS_AKUN, &state.contact_email)
}

async fn privasi(State(state): State<AppState>) -> Response {
    page(PRIVASI, &state.contact_email)
}

fn page(template: &str, contact_email: &str) -> Response {
    let body = template
        .replace("{{EMAIL}}", &escape_html(contact_email))
        .replace("{{UPDATED}}", UPDATED);
    (
        [
            (header::CONTENT_TYPE, "text/html; charset=utf-8"),
            (header::CACHE_CONTROL, "public, max-age=3600"),
            (header::X_CONTENT_TYPE_OPTIONS, "nosniff"),
            (header::REFERRER_POLICY, "no-referrer"),
            (
                header::CONTENT_SECURITY_POLICY,
                "default-src 'none'; style-src 'unsafe-inline'; base-uri 'none'; \
                 form-action 'none'; frame-ancestors 'none'",
            ),
        ],
        body,
    )
        .into_response()
}

fn escape_html(s: &str) -> String {
    s.chars()
        .map(|c| match c {
            '&' => "&amp;".to_string(),
            '<' => "&lt;".to_string(),
            '>' => "&gt;".to_string(),
            '"' => "&quot;".to_string(),
            '\'' => "&#39;".to_string(),
            c => c.to_string(),
        })
        .collect()
}

#[cfg(test)]
mod tests {
    use super::escape_html;

    #[test]
    fn escapes_html_special_characters() {
        assert_eq!(
            escape_html(r#"<a href="x">&'"#),
            "&lt;a href=&quot;x&quot;&gt;&amp;&#39;"
        );
        assert_eq!(escape_html("kontak@contoh.id"), "kontak@contoh.id");
    }
}
