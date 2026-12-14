//! AUTH-023: halaman publik `/hapus-akun` dan `/privasi` (untuk Google Play).

mod common;

use std::sync::Arc;

use axum::{
    body::Body,
    http::{HeaderMap, Request},
};
use common::{no_db, state};
use http_body_util::BodyExt;
use stashly_api::{AppState, app};
use tower::ServiceExt;

async fn fetch(state: AppState, uri: &str) -> (u16, HeaderMap, String) {
    let res = app(state)
        .oneshot(Request::get(uri).body(Body::empty()).unwrap())
        .await
        .unwrap();
    let status = res.status().as_u16();
    let headers = res.headers().clone();
    let bytes = res.into_body().collect().await.unwrap().to_bytes();
    (status, headers, String::from_utf8(bytes.to_vec()).unwrap())
}

async fn page(uri: &str) -> String {
    let (status, _, body) = fetch(state(no_db()), uri).await;
    assert_eq!(status, 200, "{uri}");
    body
}

#[tokio::test]
async fn auth_023_pages_are_public_html_without_login() {
    for uri in ["/hapus-akun", "/privasi"] {
        let (status, headers, body) = fetch(state(no_db()), uri).await;
        assert_eq!(status, 200, "{uri}");
        assert_eq!(headers["content-type"], "text/html; charset=utf-8");
        assert!(body.starts_with("<!DOCTYPE html>"), "{uri}");
        assert!(body.contains(r#"<html lang="id">"#), "{uri}");
    }
}

#[tokio::test]
async fn auth_023_delete_page_explains_steps_and_gives_contact_email() {
    let body = page("/hapus-akun").await;
    assert!(body.contains("Hapus Akun"));
    assert!(
        body.contains("<code>HAPUS</code>"),
        "langkah konfirmasi harus disebut"
    );
    assert!(
        body.contains("mailto:kontak@contoh.id"),
        "email kontak dari konfigurasi"
    );
    assert!(
        body.contains("Anggota terhapus"),
        "apa yang tetap ada harus jelas"
    );
    assert!(body.contains(r#"href="/privasi""#));
}

#[tokio::test]
async fn auth_023_privacy_page_covers_data_third_parties_and_contact() {
    let body = page("/privasi").await;
    for needle in [
        "Data yang kami simpan",
        "Firebase Authentication",
        "Firebase Cloud Messaging",
        "tidak memindahkan uang",
        "mailto:kontak@contoh.id",
        r#"href="/hapus-akun""#,
        "14 Desember 2026",
    ] {
        assert!(body.contains(needle), "kurang: {needle}");
    }
}

#[tokio::test]
async fn auth_023_no_placeholders_left_behind() {
    for uri in ["/hapus-akun", "/privasi"] {
        assert!(!page(uri).await.contains("{{"), "{uri}");
    }
}

#[tokio::test]
async fn auth_023_pages_load_nothing_external_and_have_no_scripts() {
    for uri in ["/hapus-akun", "/privasi"] {
        let body = page(uri).await;
        assert!(!body.contains("<script"), "{uri}");
        for attr in ["src=", "<link", "<img", "<iframe", "@import", "url("] {
            assert!(!body.contains(attr), "{uri} memuat {attr}");
        }
        // Satu-satunya tautan: antar halaman dan mailto.
        for href in body.split(r#"href=""#).skip(1) {
            let target = href.split('"').next().unwrap();
            assert!(
                target.starts_with("mailto:") || target.starts_with('/'),
                "{uri}: tautan tak terduga {target}"
            );
        }
    }
}

#[tokio::test]
async fn auth_023_security_headers_are_set() {
    let (_, h, _) = fetch(state(no_db()), "/privasi").await;
    assert_eq!(h["x-content-type-options"], "nosniff");
    assert_eq!(h["referrer-policy"], "no-referrer");
    let csp = h["content-security-policy"].to_str().unwrap();
    assert!(csp.contains("default-src 'none'") && csp.contains("frame-ancestors 'none'"));
    assert!(h["cache-control"].to_str().unwrap().contains("max-age"));
}

#[tokio::test]
async fn auth_023_contact_email_is_html_escaped() {
    let mut s = state(no_db());
    s.contact_email = Arc::from(r#"a"><script>x</script>@contoh.id"#);
    let (_, _, body) = fetch(s, "/privasi").await;
    assert!(
        !body.contains("<script>x"),
        "email tidak boleh menyisipkan HTML"
    );
    assert!(body.contains("&lt;script&gt;"));
}

#[tokio::test]
async fn auth_023_pages_live_outside_v1_and_unknown_paths_stay_json_404() {
    let (status, _, body) = fetch(state(no_db()), "/v1/privasi").await;
    assert_eq!(status, 404);
    assert!(body.contains("NOT_FOUND"));
    let (status, _, body) = fetch(state(no_db()), "/privasi/lain").await;
    assert_eq!(status, 404);
    assert!(body.contains("NOT_FOUND"));
}
