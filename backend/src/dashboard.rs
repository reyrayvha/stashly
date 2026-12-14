//! `GET /v1/dashboard`: seluruh data layar Home dalam satu request (fitur 005).
//!
//! Hanya menyusun ulang hasil modul lain (`goals`, `subscriptions`, `vaults`, `family_plans`);
//! aturan hitungnya ada di fungsi murni bagian `service` di bawah.

use std::collections::HashMap;

use axum::{Json, Router, extract::State, routing::get};
use chrono::Utc;
use serde::Serialize;
use utoipa::ToSchema;
use uuid::Uuid;

use crate::{
    AppState,
    auth::CurrentUser,
    error::{AppResult, ErrorBody},
    family_plans, goals,
    goals::{Goal, service::SimState},
    subscriptions::Subscription,
    time::month_start_utc,
    vaults::{self, VaultSummary},
};

pub fn routes() -> Router<AppState> {
    Router::new().route("/dashboard", get(get_dashboard))
}

#[derive(Debug, Serialize, ToSchema)]
pub struct DashboardPlan {
    pub id: Uuid,
    pub name: String,
    pub filled_slots: i64,
    pub total_slots: i64,
    pub unpaid_count: i64,
}

#[derive(Debug, Serialize, ToSchema)]
pub struct Dashboard {
    /// Σ saldo target aktif + Σ kontribusi bersih sendiri di brankas aktif (HOME-001).
    pub total_savings: i64,
    /// Persen bulat ke bawah; `null` bila total awal bulan 0 (HOME-003).
    pub growth_percent_this_month: Option<i64>,
    pub goal_count: i64,
    pub vault_count: i64,
    /// Beban langganan bersih per bulan (HOME-010).
    pub monthly_net_burn: i64,
    pub monthly_gross: i64,
    /// Σ simulasi harian target `on_track` (HOME-011).
    pub daily_target: i64,
    /// Langganan 0–3 hari lagi, terdekat dulu, lalu nominal terbesar (HOME-020/021).
    pub due_soon: Vec<Subscription>,
    /// Sampai 2 target belum tercapai dengan `target_date` terdekat (HOME-030).
    #[schema(max_items = 2)]
    pub goals: Vec<Goal>,
    /// Sampai 2 brankas aktif: belum tercapai dulu, `target_date` terdekat (HOME-031).
    #[schema(max_items = 2)]
    pub vaults: Vec<VaultSummary>,
    pub family_plans: Vec<DashboardPlan>,
}

/// Aturan hitung murni (tanpa I/O).
pub mod service {
    use std::collections::HashMap;

    use uuid::Uuid;

    use crate::subscriptions::Subscription;

    /// HOME-010: langganan tertaut ke plan dihitung `host_net_cost` plan-nya, sisanya ekuivalen
    /// bulanannya. `host_net` memetakan `subscription_id` → beban bersih host.
    pub fn monthly_net_burn(subs: &[Subscription], host_net: &HashMap<Uuid, i64>) -> i64 {
        subs.iter()
            .map(|s| host_net.get(&s.id).copied().unwrap_or(s.monthly_equivalent))
            .sum()
    }

    /// HOME-003: `(sekarang − awal) × 100 / awal`, dibulatkan ke bawah; `None` bila awal = 0.
    pub fn growth_percent(now: i64, start: i64) -> Option<i64> {
        (start != 0).then(|| (now - start).saturating_mul(100).div_euclid(start))
    }

    /// HOME-020: hanya `days_until_due` 0–3; terdekat dulu, lalu nominal bulanan terbesar.
    pub fn due_soon(subs: &[Subscription]) -> Vec<&Subscription> {
        let mut v: Vec<&Subscription> = subs
            .iter()
            .filter(|s| (0..=3).contains(&s.days_until_due))
            .collect();
        v.sort_by(|a, b| {
            (a.days_until_due, std::cmp::Reverse(a.amount), a.id).cmp(&(
                b.days_until_due,
                std::cmp::Reverse(b.amount),
                b.id,
            ))
        });
        v
    }
}

/// Saldo bersih sebelum `before` untuk target aktif dan kontribusi sendiri di brankas aktif.
async fn savings_before(
    db: &sqlx::PgPool,
    user_id: Uuid,
    before: chrono::DateTime<Utc>,
) -> AppResult<i64> {
    let goals: i64 = sqlx::query_scalar(
        "SELECT COALESCE(SUM(CASE d.kind
                    WHEN 'deposit' THEN d.amount
                    WHEN 'withdrawal' THEN -d.amount
                    ELSE CASE r.kind WHEN 'deposit' THEN -d.amount ELSE d.amount END END), 0)::bigint
         FROM goal_deposits d
         JOIN goals g ON g.id = d.goal_id AND g.user_id = $1 AND g.archived_at IS NULL
         LEFT JOIN goal_deposits r ON r.id = d.reverses_id
         WHERE d.occurred_at < $2",
    )
    .bind(user_id)
    .bind(before)
    .fetch_one(db)
    .await?;
    let vaults: i64 = sqlx::query_scalar(
        "SELECT COALESCE(SUM(CASE d.kind WHEN 'deposit' THEN d.amount ELSE -d.amount END), 0)::bigint
         FROM vault_deposits d
         JOIN vaults v ON v.id = d.vault_id AND v.archived_at IS NULL
         JOIN vault_members m ON m.vault_id = v.id AND m.user_id = $1
         WHERE d.user_id = $1 AND d.occurred_at < $2",
    )
    .bind(user_id)
    .bind(before)
    .fetch_one(db)
    .await?;
    Ok(goals + vaults)
}

#[utoipa::path(
    get, path = "/dashboard", tag = "dashboard", operation_id = "getDashboard",
    responses(
        (status = 200, description = "Seluruh data layar Home", body = Dashboard),
        (status = 401, body = ErrorBody, description = "Token tidak ada/tidak valid (AUTH-003)"),
    )
)]
pub async fn get_dashboard(
    State(state): State<AppState>,
    user: CurrentUser,
) -> AppResult<Json<Dashboard>> {
    let now = Utc::now();
    let all_goals = goals::active(&state.db, &user).await?;
    let subs = crate::subscriptions::active(&state.db, &user).await?;
    let all_vaults = vaults::active(&state.db, user.id).await?;
    let plans = family_plans::all(&state.db, &user).await?;

    let total_savings = all_goals.iter().map(|g| g.saved).sum::<i64>()
        + all_vaults.iter().map(|v| v.my_contribution).sum::<i64>();
    let start = savings_before(&state.db, user.id, month_start_utc(user.tz, now)).await?;

    let host_net: HashMap<Uuid, i64> = plans
        .iter()
        .filter_map(|p| p.subscription_id.map(|s| (s, p.host_net_cost)))
        .collect();
    let daily_target = all_goals
        .iter()
        .filter(|g| g.simulation.state == SimState::OnTrack)
        .map(|g| g.simulation.daily)
        .sum();

    Ok(Json(Dashboard {
        total_savings,
        growth_percent_this_month: service::growth_percent(total_savings, start),
        goal_count: all_goals.len() as i64,
        vault_count: all_vaults.len() as i64,
        monthly_net_burn: service::monthly_net_burn(&subs, &host_net),
        monthly_gross: subs.iter().map(|s| s.monthly_equivalent).sum(),
        daily_target,
        due_soon: service::due_soon(&subs).into_iter().cloned().collect(),
        goals: all_goals
            .into_iter()
            .filter(|g| g.remaining > 0)
            .take(2)
            .collect(),
        vaults: {
            // Yang belum tercapai dulu, lalu `target_date` terdekat (sama dengan target, HOME-030).
            let mut v = all_vaults;
            v.sort_by_key(|x| (x.percent >= 100, x.target_date));
            v.into_iter().take(2).collect()
        },
        family_plans: plans
            .into_iter()
            .map(|p| DashboardPlan {
                id: p.id,
                name: p.name,
                filled_slots: p.filled_slots,
                total_slots: p.total_slots,
                unpaid_count: p.unpaid_count,
            })
            .collect(),
    }))
}
