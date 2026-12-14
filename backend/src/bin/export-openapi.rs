//! `cargo run --bin export-openapi > ../api/openapi.generated.yaml`

use stashly_api::openapi::ApiDoc;
use utoipa::OpenApi;

fn main() {
    print!(
        "{}",
        ApiDoc::openapi()
            .to_yaml()
            .expect("gagal serialisasi OpenAPI")
    );
}
