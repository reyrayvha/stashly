//! Isi dan keputusan kirim untuk pengingat `subscription_due` (SUB-023, SUB-024).
//! Dipanggil oleh loop di `notify` lewat [`crate::notify::render`].

use chrono::{Datelike, NaiveDate};
use sqlx::PgPool;

use crate::{
    error::AppResult,
    money::format_rupiah,
    notify::{Push, Reminder, Render},
    time::{DEFAULT_TZ, days_until, parse_tz, today_in},
};

const MONTHS: [&str; 12] = [
    "Jan", "Feb", "Mar", "Apr", "Mei", "Jun", "Jul", "Agu", "Sep", "Okt", "Nov", "Des",
];

/// `16 Des` (tanpa tahun), sesuai tampilan Radar (SUB-012).
pub fn short_date(d: NaiveDate) -> String {
    format!("{} {}", d.day(), MONTHS[d.month0() as usize])
}

/// SUB-024. Judul `H-3: {nama} akan terpotong`; isi `{tanggal} dari {label} • Rp {nominal}`
/// (tanpa "dari …" bila tidak ada label). Pengingat yang terlambat dikirim memuat sisa hari yang
/// sebenarnya (`H-2`, `H-1`, `Hari ini`), bukan "H-3" yang sudah tidak benar.
pub fn compose(
    name: &str,
    amount: i64,
    due: NaiveDate,
    label: Option<&str>,
    days_until_due: i64,
) -> Push {
    let when = if days_until_due == 0 {
        "Hari ini".to_string()
    } else {
        format!("H-{days_until_due}")
    };
    let from = label.map(|l| format!(" dari {l}")).unwrap_or_default();
    Push {
        title: format!("{when}: {name} akan terpotong"),
        body: format!("{}{from} • Rp {}", short_date(due), format_rupiah(amount)),
        route: Some("/radar".into()),
    }
}

#[derive(sqlx::FromRow)]
struct Row {
    name: String,
    amount: i64,
    next_due_date: NaiveDate,
    payment_label: Option<String>,
    archived: bool,
    tz: String,
}

/// Render untuk satu pengingat. Data dibaca saat kirim, jadi nama dan nominal terbaru ikut terkirim.
///
/// `Skip` bila langganan sudah tidak ada atau diarsipkan (SUB-023), atau tanggal tagihnya sudah
/// lewat: "akan terpotong" setelah terpotong menyesatkan. Saklar notifikasi pengguna diperiksa
/// oleh loop `notify`, yang juga menandainya `skipped`.
pub async fn render_due(db: PgPool, reminder: Reminder) -> AppResult<Render> {
    let row: Option<Row> = sqlx::query_as(
        "SELECT s.name, s.amount, s.next_due_date, s.payment_label,
                s.archived_at IS NOT NULL AS archived, u.tz
         FROM subscriptions s JOIN users u ON u.id = s.user_id
         WHERE s.id = $1 AND s.user_id = $2",
    )
    .bind(reminder.ref_id)
    .bind(reminder.user_id)
    .fetch_optional(&db)
    .await?;
    let Some(row) = row.filter(|r| !r.archived) else {
        return Ok(Render::Skip);
    };
    let tz = parse_tz(&row.tz).unwrap_or(DEFAULT_TZ);
    let days = days_until(today_in(tz, chrono::Utc::now()), row.next_due_date);
    if days < 0 {
        return Ok(Render::Skip);
    }
    Ok(Render::Send(compose(
        &row.name,
        row.amount,
        row.next_due_date,
        row.payment_label.as_deref(),
        days,
    )))
}

#[cfg(test)]
mod tests {
    use super::*;

    fn d(y: i32, m: u32, day: u32) -> NaiveDate {
        NaiveDate::from_ymd_opt(y, m, day).unwrap()
    }

    #[test]
    fn sub_024_title_and_body_match_the_spec_example() {
        let p = compose("Netflix", 186_000, d(2026, 12, 16), Some("Gopay Auto"), 3);
        assert_eq!(p.title, "H-3: Netflix akan terpotong");
        assert_eq!(p.body, "16 Des dari Gopay Auto • Rp 186.000");
        assert_eq!(p.route.as_deref(), Some("/radar"));
    }

    #[test]
    fn sub_024_body_without_label_omits_the_from_part() {
        let p = compose("Spotify", 54_990, d(2027, 1, 5), None, 3);
        assert_eq!(p.body, "5 Jan • Rp 54.990");
    }

    #[test]
    fn sub_024_late_reminders_state_the_real_remaining_days() {
        let t = |days| compose("Netflix", 1_000, d(2026, 12, 16), None, days).title;
        assert_eq!(t(2), "H-2: Netflix akan terpotong");
        assert_eq!(t(1), "H-1: Netflix akan terpotong");
        assert_eq!(t(0), "Hari ini: Netflix akan terpotong");
    }

    #[test]
    fn short_date_uses_indonesian_month_abbreviations() {
        let names: Vec<_> = (1..=12).map(|m| short_date(d(2026, m, 1))).collect();
        assert_eq!(
            names,
            [
                "1 Jan", "1 Feb", "1 Mar", "1 Apr", "1 Mei", "1 Jun", "1 Jul", "1 Agu", "1 Sep",
                "1 Okt", "1 Nov", "1 Des"
            ]
        );
    }
}
