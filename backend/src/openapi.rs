//! Spesifikasi OpenAPI yang dihasilkan dari kode (utoipa).
//! Endpoint baru WAJIB didaftarkan di `paths(...)` di bawah.

use utoipa::OpenApi;

#[derive(OpenApi)]
#[openapi(
    info(title = "Stashly API", version = "0.1.0"),
    servers((url = "https://api.stashly.id/v1"), (url = "http://localhost:8080/v1")),
    paths(crate::health::healthz),
    components(schemas(crate::error::ErrorBody, crate::health::Health)),
    tags((name = "system"))
)]
pub struct ApiDoc;
