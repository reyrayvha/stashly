//! Extractor body JSON yang error-nya tetap berbentuk `{code, message, fields}` (AUTH-030).
//! Pakai `ApiJson<T>` di handler, bukan `axum::Json<T>`.

use std::collections::BTreeMap;

use axum::{
    Json,
    extract::{FromRequest, Request, rejection::JsonRejection},
};

use crate::error::AppError;

pub struct ApiJson<T>(pub T);

impl<S, T> FromRequest<S> for ApiJson<T>
where
    Json<T>: FromRequest<S, Rejection = JsonRejection>,
    S: Send + Sync,
{
    type Rejection = AppError;

    async fn from_request(req: Request, state: &S) -> Result<Self, AppError> {
        match Json::<T>::from_request(req, state).await {
            Ok(Json(v)) => Ok(Self(v)),
            Err(rejection) => {
                tracing::debug!(%rejection, "body JSON ditolak");
                let message = match rejection {
                    JsonRejection::MissingJsonContentType(_) => {
                        "Header Content-Type harus application/json."
                    }
                    JsonRejection::JsonDataError(_) => "Ada isian dengan tipe yang salah.",
                    _ => "Format JSON tidak valid.",
                };
                Err(AppError::Validation(BTreeMap::from([(
                    "body".to_string(),
                    message.to_string(),
                )])))
            }
        }
    }
}
