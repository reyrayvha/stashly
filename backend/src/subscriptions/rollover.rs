//! Perpanjangan dan arsip otomatis setelah tanggal tagih lewat (SUB-025, SUB-026, SUB-028).
//!
//! Satu tick ([`run_once`]) memproses langganan aktif yang `next_due_date`-nya sudah lewat di
//! zona pengguna:
//! - `auto_renew = true`  → majukan tanggal tagih (satu siklus, atau lebih bila tertinggal) dari
//!   hari jangkar `due_day`, lalu jadwalkan ulang pengingat H-3 untuk tanggal baru;
//! - `auto_renew = false` → arsipkan dan hapus pengingat yang belum terkirim.
//!
//! Berjalan di tiap tick job (`JOB_INTERVAL_SECS`, default 2 menit), jadi perpanjangan terjadi
//! beberapa menit setelah tengah malam zona pengguna, jauh sebelum batas pukul 01:00.
//! Aman dengan banyak instance: baris dikunci `FOR UPDATE SKIP LOCKED` dan kondisinya dicek ulang
//! setelah commit instance lain, sehingga satu langganan tidak pernah dimajukan dua kali.

use std::time::Duration;

use chrono::{DateTime, NaiveDate, Utc};
use sqlx::PgPool;
use uuid::Uuid;

use super::{
    clear_pending, reschedule,
    service::{Cycle, roll_forward},
};
use crate::{
    error::AppResult,
    time::{DEFAULT_TZ, parse_tz, today_in},
};

pub const BATCH: i64 = 100;

#[derive(Debug, Default, Clone, PartialEq, Eq)]
pub struct Stats {
    pub renewed: u32,
    pub archived: u32,
}

#[derive(sqlx::FromRow)]
struct Due {
    id: Uuid,
    user_id: Uuid,
    cycle: String,
    next_due_date: NaiveDate,
    due_day: i16,
    auto_renew: bool,
}

/// Satu tick pada waktu sekarang.
pub async fn run_once(db: &PgPool) -> AppResult<Stats> {
    run_once_at(db, Utc::now()).await
}

/// Satu tick pada waktu `now` (dipisah agar test bisa memajukan jam).
pub async fn run_once_at(db: &PgPool, now: DateTime<Utc>) -> AppResult<Stats> {
    let mut stats = Stats::default();
    // Zona waktu dikelompokkan di Rust (chrono-tz) supaya tidak bergantung pada tzdata Postgres,
    // dan zona yang tak dikenal memakai zona default alih-alih menggagalkan seluruh tick.
    // Calon kasar: tanggal tagih ≤ tanggal UTC hari ini. Hari lokal mana pun ada dalam UTC±1 hari
    // dan yang terlewat jatuh di pemeriksaan eksak per zona di bawah.
    let zones: Vec<String> = sqlx::query_scalar(
        "SELECT DISTINCT u.tz FROM subscriptions s JOIN users u ON u.id = s.user_id
         WHERE s.archived_at IS NULL AND s.next_due_date < $1::date + 1",
    )
    .bind(now.date_naive())
    .fetch_all(db)
    .await?;

    for name in zones {
        let tz = parse_tz(&name).unwrap_or(DEFAULT_TZ);
        let today = today_in(tz, now);
        loop {
            let n = process_batch(db, &name, tz, today, now, &mut stats).await?;
            if n < BATCH {
                break;
            }
        }
    }
    Ok(stats)
}

async fn process_batch(
    db: &PgPool,
    tz_name: &str,
    tz: chrono_tz::Tz,
    today: NaiveDate,
    now: DateTime<Utc>,
    stats: &mut Stats,
) -> AppResult<i64> {
    let mut tx = db.begin().await?;
    let due: Vec<Due> = sqlx::query_as(
        "SELECT s.id, s.user_id, s.cycle, s.next_due_date, s.due_day, s.auto_renew
         FROM subscriptions s JOIN users u ON u.id = s.user_id
         WHERE s.archived_at IS NULL AND u.tz = $1 AND s.next_due_date < $2
         ORDER BY s.next_due_date, s.id
         LIMIT $3
         FOR UPDATE OF s SKIP LOCKED",
    )
    .bind(tz_name)
    .bind(today)
    .bind(BATCH)
    .fetch_all(&mut *tx)
    .await?;
    let n = due.len() as i64;

    for s in due {
        if s.auto_renew {
            let cycle = Cycle::parse(&s.cycle).unwrap_or(Cycle::Monthly);
            // Jangkar `due_day` tidak diubah: 31 Jan → 28 Feb → 31 Mar (SUB-028).
            let anchor = u32::try_from(s.due_day).unwrap_or(1);
            let next = roll_forward(s.next_due_date, cycle, anchor, today);
            sqlx::query("UPDATE subscriptions SET next_due_date = $2 WHERE id = $1")
                .bind(s.id)
                .bind(next)
                .execute(&mut *tx)
                .await?;
            reschedule(&mut tx, s.user_id, tz, s.id, next, now).await?;
            stats.renewed += 1;
        } else {
            sqlx::query("UPDATE subscriptions SET archived_at = $2 WHERE id = $1")
                .bind(s.id)
                .bind(now)
                .execute(&mut *tx)
                .await?;
            clear_pending(&mut tx, s.id).await?;
            crate::family_plans::detach(&mut tx, s.id).await?;
            stats.archived += 1;
        }
    }
    tx.commit().await?;
    Ok(n)
}

/// Loop latar: satu tick per `interval`, error dicatat lalu dilanjutkan.
pub async fn run_loop(db: PgPool, interval: Duration) {
    let mut ticker = tokio::time::interval(interval);
    ticker.set_missed_tick_behavior(tokio::time::MissedTickBehavior::Delay);
    loop {
        ticker.tick().await;
        match run_once(&db).await {
            Ok(s) if s != Stats::default() => tracing::info!(?s, "tick rollover langganan"),
            Ok(_) => {}
            Err(e) => tracing::error!(error = %e, "tick rollover langganan gagal"),
        }
    }
}
