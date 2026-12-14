//! Radar langganan: `/v1/subscriptions` (fitur 002). Logika murni ada di [`service`].
//!
//! Pengingat H-3 dijadwalkan di sini (T002-03) lewat tabel `reminders`; isi dan pengirimannya
//! ada di [`push`] (T002-04), dan perpanjangan/arsip otomatis setelah jatuh tempo di
//! [`rollover`] (T002-05).

pub mod push;
pub mod rollover;
pub mod service;

use axum::{
    Json, Router,
    extract::State,
    http::StatusCode,
    routing::{get, post},
};
use chrono::{DateTime, Datelike, NaiveDate, Utc};
use serde::{Deserialize, Deserializer, Serialize};
use utoipa::ToSchema;
use uuid::Uuid;

use crate::{
    AppState,
    auth::CurrentUser,
    authz::ApiPath,
    error::{AppError, AppResult, ErrorBody},
    extract::ApiJson,
    time::{days_until, today_in},
};
use service::{Cycle, Fields, Invalid, monthly_equivalent, schedule_at, validate};

pub fn routes() -> Router<AppState> {
    Router::new()
        .route(
            "/subscriptions",
            get(list_subscriptions).post(create_subscription),
        )
        .route(
            "/subscriptions/{subscription_id}",
            axum::routing::patch(update_subscription),
        )
        .route(
            "/subscriptions/{subscription_id}/archive",
            post(archive_subscription),
        )
}

/// Membedakan field yang tidak dikirim (`None`) dari `null` eksplisit (`Some(None)`).
pub(crate) fn double_option<'de, D, T>(d: D) -> Result<Option<Option<T>>, D::Error>
where
    D: Deserializer<'de>,
    T: Deserialize<'de>,
{
    Option::<T>::deserialize(d).map(Some)
}

/// Body `POST /subscriptions`. Divalidasi manual supaya kesalahannya dilaporkan per field.
#[derive(Debug, Deserialize, ToSchema)]
pub struct SubscriptionInput {
    #[schema(required = true, nullable = false, min_length = 1, max_length = 40)]
    pub name: Option<String>,
    #[schema(
        required = true,
        nullable = false,
        minimum = 1000,
        maximum = 100_000_000_i64
    )]
    pub amount: Option<i64>,
    #[schema(required = true, nullable = false, value_type = Option<CycleDoc>)]
    pub cycle: Option<String>,
    #[schema(required = true, nullable = false)]
    pub next_due_date: Option<NaiveDate>,
    /// Label bebas, mis. "Gopay Auto". Ditolak bila memuat 8 digit berurutan atau lebih (SUB-002).
    #[serde(default, deserialize_with = "double_option")]
    #[schema(value_type = Option<String>, max_length = 24)]
    pub payment_label: Option<Option<String>>,
    #[schema(required = true, nullable = false, value_type = Option<crate::style::Accent>)]
    pub accent: Option<String>,
    #[schema(nullable = false, default = true)]
    pub auto_renew: Option<bool>,
}

/// Body `PATCH /subscriptions/{id}`: hanya field yang dikirim yang diubah; `payment_label: null` menghapus label.
#[derive(Debug, Default, Deserialize, ToSchema)]
pub struct SubscriptionPatch {
    #[schema(nullable = false, min_length = 1, max_length = 40)]
    pub name: Option<String>,
    #[schema(nullable = false, minimum = 1000, maximum = 100_000_000_i64)]
    pub amount: Option<i64>,
    #[schema(nullable = false, value_type = Option<CycleDoc>)]
    pub cycle: Option<String>,
    #[schema(nullable = false)]
    pub next_due_date: Option<NaiveDate>,
    #[serde(default, deserialize_with = "double_option")]
    #[schema(value_type = Option<String>, max_length = 24)]
    pub payment_label: Option<Option<String>>,
    #[schema(nullable = false, value_type = Option<crate::style::Accent>)]
    pub accent: Option<String>,
    #[schema(nullable = false)]
    pub auto_renew: Option<bool>,
}

/// Hanya untuk dokumentasi OpenAPI.
#[derive(ToSchema)]
#[schema(rename_all = "lowercase")]
#[allow(dead_code)]
pub enum CycleDoc {
    Monthly,
    Yearly,
}

#[derive(Debug, Clone, Serialize, ToSchema)]
pub struct Subscription {
    pub id: Uuid,
    pub name: String,
    pub amount: i64,
    #[schema(value_type = CycleDoc)]
    pub cycle: String,
    pub next_due_date: NaiveDate,
    pub payment_label: Option<String>,
    #[schema(value_type = crate::style::Accent)]
    pub accent: String,
    pub auto_renew: bool,
    /// Dihitung di zona pengguna; 0 = hari ini, negatif = sudah lewat.
    pub days_until_due: i64,
    pub monthly_equivalent: i64,
    /// Family plan yang terhubung ke langganan ini (SUB-032), bila ada.
    pub family_plan_id: Option<Uuid>,
}

#[derive(Debug, Serialize, ToSchema)]
pub struct SubscriptionList {
    pub items: Vec<Subscription>,
    /// Σ ekuivalen bulanan semua langganan aktif (SUB-030).
    pub monthly_gross: i64,
    pub active_count: i64,
}

#[derive(sqlx::FromRow)]
struct Row {
    id: Uuid,
    name: String,
    amount: i64,
    cycle: String,
    next_due_date: NaiveDate,
    payment_label: Option<String>,
    accent: String,
    auto_renew: bool,
    family_plan_id: Option<Uuid>,
}

impl Row {
    fn monthly_equivalent_now(&self) -> i64 {
        monthly_equivalent(
            self.amount,
            Cycle::parse(&self.cycle).unwrap_or(Cycle::Monthly),
        )
    }

    fn into_subscription(self, today: NaiveDate) -> Subscription {
        let cycle = Cycle::parse(&self.cycle).unwrap_or(Cycle::Monthly);
        Subscription {
            monthly_equivalent: monthly_equivalent(self.amount, cycle),
            days_until_due: days_until(today, self.next_due_date),
            id: self.id,
            name: self.name,
            amount: self.amount,
            cycle: self.cycle,
            next_due_date: self.next_due_date,
            payment_label: self.payment_label,
            accent: self.accent,
            auto_renew: self.auto_renew,
            family_plan_id: self.family_plan_id,
        }
    }
}

const SELECT_SUB: &str = "SELECT s.id, s.name, s.amount, s.cycle, s.next_due_date, s.payment_label,
        s.accent, s.auto_renew,
        (SELECT fp.id FROM family_plans fp WHERE fp.subscription_id = s.id) AS family_plan_id
     FROM subscriptions s";

fn today(user: &CurrentUser) -> NaiveDate {
    today_in(user.tz, Utc::now())
}

/// Hari jangkar tagih (`subscriptions.due_day`, SUB-028) dari tanggal yang dipilih pengguna.
fn anchor_of(due: NaiveDate) -> i16 {
    due.day() as i16
}

fn invalid(e: Invalid) -> AppError {
    match e {
        Invalid::Fields(fields) => AppError::Validation(fields),
        Invalid::SensitiveLabel => AppError::Conflict {
            status: StatusCode::UNPROCESSABLE_ENTITY,
            code: "PAYMENT_LABEL_LOOKS_SENSITIVE",
            message: "Label metode bayar tampak seperti nomor kartu atau rekening. \
                      Tulis nama metodenya saja, mis. \"Gopay Auto\"."
                .into(),
        },
    }
}

fn to_fields(
    name: Option<String>,
    amount: Option<i64>,
    cycle: Option<String>,
    next_due_date: Option<NaiveDate>,
    payment_label: Option<Option<String>>,
    accent: Option<String>,
    auto_renew: Option<bool>,
) -> Fields {
    Fields {
        name,
        amount,
        cycle,
        next_due_date,
        payment_label,
        accent,
        auto_renew,
    }
}

/// Ganti pengingat H-3 yang belum terkirim dengan satu yang baru (SUB-020/021). Satu transaksi
/// dengan pemanggil. Pengingat yang sudah terkirim tidak disentuh, dan `UNIQUE` pada
/// `(user, kind, ref, due_at)` mencegah pengingat yang sama dibuat dua kali.
pub(super) async fn reschedule(
    tx: &mut sqlx::PgConnection,
    user_id: Uuid,
    tz: chrono_tz::Tz,
    id: Uuid,
    due: NaiveDate,
    now: DateTime<Utc>,
) -> AppResult<()> {
    clear_pending(tx, id).await?;
    sqlx::query(
        "INSERT INTO reminders (id, user_id, kind, ref_id, due_at)
         VALUES ($1, $2, 'subscription_due', $3, $4)
         ON CONFLICT (user_id, kind, ref_id, due_at) DO NOTHING",
    )
    .bind(Uuid::now_v7())
    .bind(user_id)
    .bind(id)
    .bind(schedule_at(due, tz, now))
    .execute(&mut *tx)
    .await?;
    Ok(())
}

/// SUB-027: zona waktu pengguna berubah → pengingat langganan aktif yang BELUM terkirim dihitung
/// ulang ke pukul 09:00 zona baru. Yang sudah terkirim tidak disentuh dan langganan tanpa
/// pengingat tertunda tidak dibuatkan yang baru (supaya tidak ada pengiriman ganda).
pub(crate) async fn reschedule_for_tz(
    tx: &mut sqlx::PgConnection,
    user_id: Uuid,
    tz: chrono_tz::Tz,
    now: DateTime<Utc>,
) -> AppResult<()> {
    let pending: Vec<(Uuid, NaiveDate)> = sqlx::query_as(
        "SELECT s.id, s.next_due_date
         FROM subscriptions s
         WHERE s.user_id = $1 AND s.archived_at IS NULL
           AND EXISTS (SELECT 1 FROM reminders r
                        WHERE r.kind = 'subscription_due' AND r.ref_id = s.id AND r.sent_at IS NULL)",
    )
    .bind(user_id)
    .fetch_all(&mut *tx)
    .await?;
    for (id, due) in pending {
        reschedule(&mut *tx, user_id, tz, id, due, now).await?;
    }
    Ok(())
}

pub(super) async fn clear_pending(tx: &mut sqlx::PgConnection, id: Uuid) -> AppResult<()> {
    sqlx::query(
        "DELETE FROM reminders
         WHERE kind = 'subscription_due' AND ref_id = $1 AND sent_at IS NULL",
    )
    .bind(id)
    .execute(&mut *tx)
    .await?;
    Ok(())
}

async fn fetch(db: impl sqlx::PgExecutor<'_>, user: &CurrentUser, id: Uuid) -> AppResult<Row> {
    let sql = format!("{SELECT_SUB} WHERE s.id = $1 AND s.user_id = $2");
    sqlx::query_as::<_, Row>(sqlx::AssertSqlSafe(sql))
        .bind(id)
        .bind(user.id)
        .fetch_optional(db)
        .await?
        .ok_or(AppError::NotFound)
}

#[utoipa::path(
    get, path = "/subscriptions", tag = "subscriptions", operation_id = "listSubscriptions",
    responses(
        (status = 200, description = "Langganan aktif, urut next_due_date naik, dengan total", body = SubscriptionList),
        (status = 401, body = ErrorBody, description = "Token tidak ada/tidak valid (AUTH-003)"),
    )
)]
pub async fn list_subscriptions(
    State(state): State<AppState>,
    user: CurrentUser,
) -> AppResult<Json<SubscriptionList>> {
    let items = active(&state.db, &user).await?;
    Ok(Json(SubscriptionList {
        monthly_gross: items.iter().map(|s| s.monthly_equivalent).sum(),
        active_count: items.len() as i64,
        items,
    }))
}

/// Langganan aktif milik `user`, urut `next_due_date` naik (dipakai juga oleh dashboard).
pub(crate) async fn active(db: &sqlx::PgPool, user: &CurrentUser) -> AppResult<Vec<Subscription>> {
    let sql = format!(
        "{SELECT_SUB} WHERE s.user_id = $1 AND s.archived_at IS NULL
         ORDER BY s.next_due_date, s.created_at, s.id"
    );
    let rows = sqlx::query_as::<_, Row>(sqlx::AssertSqlSafe(sql))
        .bind(user.id)
        .fetch_all(db)
        .await?;
    let today = today(user);
    Ok(rows
        .into_iter()
        .map(|r| r.into_subscription(today))
        .collect())
}

#[utoipa::path(
    post, path = "/subscriptions", tag = "subscriptions", operation_id = "createSubscription",
    request_body = SubscriptionInput,
    responses(
        (status = 201, description = "Dibuat", body = Subscription),
        (status = 401, body = ErrorBody, description = "Token tidak ada/tidak valid (AUTH-003)"),
        (status = 422, body = ErrorBody, description = "VALIDATION_FAILED atau PAYMENT_LABEL_LOOKS_SENSITIVE"),
    )
)]
pub async fn create_subscription(
    State(state): State<AppState>,
    user: CurrentUser,
    ApiJson(i): ApiJson<SubscriptionInput>,
) -> AppResult<(StatusCode, Json<Subscription>)> {
    let today = today(&user);
    let f = validate(
        to_fields(
            i.name,
            i.amount,
            i.cycle,
            i.next_due_date,
            i.payment_label,
            i.accent,
            i.auto_renew,
        ),
        today,
        true,
    )
    .map_err(invalid)?;

    let id = Uuid::now_v7();
    let mut tx = state.db.begin().await?;
    sqlx::query(
        "INSERT INTO subscriptions
             (id, user_id, name, amount, cycle, next_due_date, payment_label, accent, auto_renew,
              due_day)
         VALUES ($1, $2, $3, $4, $5, $6, $7, $8, COALESCE($9, true), $10)",
    )
    .bind(id)
    .bind(user.id)
    .bind(f.name)
    .bind(f.amount)
    .bind(f.cycle)
    .bind(f.next_due_date)
    .bind(f.payment_label.flatten())
    .bind(f.accent)
    .bind(f.auto_renew)
    // SUB-028: jangkar = hari dari tanggal tagih pertama.
    .bind(f.next_due_date.map(anchor_of))
    .execute(&mut *tx)
    .await?;
    if let Some(due) = f.next_due_date {
        reschedule(&mut tx, user.id, user.tz, id, due, Utc::now()).await?;
    }
    let row = fetch(&mut *tx, &user, id).await?;
    tx.commit().await?;
    Ok((StatusCode::CREATED, Json(row.into_subscription(today))))
}

#[utoipa::path(
    patch, path = "/subscriptions/{subscription_id}", tag = "subscriptions",
    operation_id = "updateSubscription",
    params(("subscription_id" = Uuid, Path)),
    request_body = SubscriptionPatch,
    responses(
        (status = 200, body = Subscription),
        (status = 401, body = ErrorBody, description = "Token tidak ada/tidak valid (AUTH-003)"),
        (status = 404, body = ErrorBody, description = "Tidak ada atau bukan milik Anda (AUTH-031)"),
        (status = 409, body = ErrorBody, description = "SUBSCRIPTION_ARCHIVED"),
        (status = 422, body = ErrorBody, description = "VALIDATION_FAILED atau PAYMENT_LABEL_LOOKS_SENSITIVE"),
    )
)]
pub async fn update_subscription(
    State(state): State<AppState>,
    user: CurrentUser,
    ApiPath(id): ApiPath<Uuid>,
    ApiJson(i): ApiJson<SubscriptionPatch>,
) -> AppResult<Json<Subscription>> {
    let today = today(&user);
    let mut tx = state.db.begin().await?;
    // Kunci baris supaya arsip dan edit yang bersamaan tidak saling menimpa.
    let current: Option<(bool, NaiveDate)> = sqlx::query_as(
        "SELECT archived_at IS NOT NULL, next_due_date FROM subscriptions
         WHERE id = $1 AND user_id = $2 FOR UPDATE",
    )
    .bind(id)
    .bind(user.id)
    .fetch_optional(&mut *tx)
    .await?;
    let old_due = match current {
        None => return Err(AppError::NotFound),
        Some((true, _)) => {
            return Err(AppError::Conflict {
                status: StatusCode::CONFLICT,
                code: "SUBSCRIPTION_ARCHIVED",
                message: "Langganan ini sudah diarsipkan.".into(),
            });
        }
        Some((false, due)) => due,
    };

    let f = validate(
        to_fields(
            i.name,
            i.amount,
            i.cycle,
            i.next_due_date,
            i.payment_label,
            i.accent,
            i.auto_renew,
        ),
        today,
        false,
    )
    .map_err(invalid)?;

    let money_changed = f.amount.is_some() || f.cycle.is_some();
    // SUB-028: jangkar mengikuti tanggal tagih baru hanya bila tanggalnya benar-benar berubah.
    // Form yang mengirim ulang tanggal yang sama (mis. 28 Feb hasil rollover jangkar 31) tidak
    // menurunkan jangkar ke 28.
    let changed_due = f.next_due_date.filter(|d| *d != old_due);
    let (set_label, label) = match f.payment_label {
        Some(label) => (true, label),
        None => (false, None),
    };
    sqlx::query(
        "UPDATE subscriptions SET
             name          = COALESCE($2, name),
             amount        = COALESCE($3, amount),
             cycle         = COALESCE($4, cycle),
             next_due_date = COALESCE($5, next_due_date),
             payment_label = CASE WHEN $6 THEN $7 ELSE payment_label END,
             accent        = COALESCE($8, accent),
             auto_renew    = COALESCE($9, auto_renew),
             due_day       = COALESCE($10, due_day)
         WHERE id = $1",
    )
    .bind(id)
    .bind(f.name)
    .bind(f.amount)
    .bind(f.cycle)
    .bind(f.next_due_date)
    .bind(set_label)
    .bind(label)
    .bind(f.accent)
    .bind(f.auto_renew)
    .bind(changed_due.map(anchor_of))
    .execute(&mut *tx)
    .await?;
    // Jadwal ulang hanya bila tanggal tagih berubah. Mengubah nama atau nominal saja tidak
    // menyentuh pengingat (isi push dirender saat dikirim), jadi pengingat yang sudah terkirim
    // untuk tanggal yang sama tidak terkirim lagi (SUB-022).
    if let Some(due) = changed_due {
        reschedule(&mut tx, user.id, user.tz, id, due, Utc::now()).await?;
    }
    let row = fetch(&mut *tx, &user, id).await?;
    // FAM-003: harga family plan yang tertaut mengikuti nominal/siklus baru, satu transaksi.
    if money_changed {
        crate::family_plans::sync_price(&mut tx, id, row.monthly_equivalent_now()).await?;
    }
    tx.commit().await?;
    Ok(Json(row.into_subscription(today)))
}

#[utoipa::path(
    post, path = "/subscriptions/{subscription_id}/archive", tag = "subscriptions",
    operation_id = "archiveSubscription",
    params(("subscription_id" = Uuid, Path)),
    responses(
        (status = 204, description = "Diarsipkan (idempoten)"),
        (status = 401, body = ErrorBody, description = "Token tidak ada/tidak valid (AUTH-003)"),
        (status = 404, body = ErrorBody, description = "Tidak ada atau bukan milik Anda (AUTH-031)"),
    )
)]
pub async fn archive_subscription(
    State(state): State<AppState>,
    user: CurrentUser,
    ApiPath(id): ApiPath<Uuid>,
) -> AppResult<StatusCode> {
    // Keluar dari daftar dan total karena daftar hanya memuat yang aktif, dan pengingat yang
    // belum terkirim dihapus (SUB-005). Satu transaksi supaya tidak ada pengingat yatim.
    let mut tx = state.db.begin().await?;
    let result = sqlx::query(
        "UPDATE subscriptions SET archived_at = COALESCE(archived_at, now())
         WHERE id = $1 AND user_id = $2",
    )
    .bind(id)
    .bind(user.id)
    .execute(&mut *tx)
    .await?;
    if result.rows_affected() == 0 {
        return Err(AppError::NotFound);
    }
    clear_pending(&mut tx, id).await?;
    crate::family_plans::detach(&mut tx, id).await?;
    tx.commit().await?;
    Ok(StatusCode::NO_CONTENT)
}
