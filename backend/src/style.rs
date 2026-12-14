//! Aksen warna dan bentuk ikon (design system Bauhaus) yang dipakai target, langganan, dan brankas.

use utoipa::ToSchema;

pub const ACCENTS: [&str; 4] = ["blue", "red", "yellow", "black"];
pub const SHAPES: [&str; 3] = ["square", "circle", "triangle"];

/// Hanya untuk dokumentasi OpenAPI. Field di request/response bertipe `String` dan divalidasi
/// manual, supaya nilai yang salah jadi `fields.accent` (422), bukan error JSON umum.
#[derive(ToSchema)]
#[schema(rename_all = "lowercase")]
#[allow(dead_code)]
pub enum Accent {
    Blue,
    Red,
    Yellow,
    Black,
}

#[derive(ToSchema)]
#[schema(rename_all = "lowercase")]
#[allow(dead_code)]
pub enum Shape {
    Square,
    Circle,
    Triangle,
}

pub fn valid_accent(s: &str) -> bool {
    ACCENTS.contains(&s)
}

pub fn valid_shape(s: &str) -> bool {
    SHAPES.contains(&s)
}
