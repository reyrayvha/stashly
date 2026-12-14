//! Waktu & tanggal. Penyimpanan UTC, perhitungan "hari ini" di zona pengguna.
//! Semua fungsi menerima `now`/`today` sebagai parameter agar test tidak bergantung jam sistem.

use chrono::{DateTime, Datelike, Days, NaiveDate, NaiveTime, TimeZone, Utc};
use chrono_tz::Tz;

pub const DEFAULT_TZ: Tz = chrono_tz::Asia::Jakarta;

/// Parse nama zona IANA (`Asia/Jakarta`). `None` bila tidak valid.
pub fn parse_tz(name: &str) -> Option<Tz> {
    name.parse().ok()
}

/// Tanggal kalender "hari ini" di zona `tz`.
pub fn today_in(tz: Tz, now: DateTime<Utc>) -> NaiveDate {
    now.with_timezone(&tz).date_naive()
}

/// Awal bulan berjalan (00:00 di zona `tz`) sebagai instan UTC. HOME-003.
pub fn month_start_utc(tz: Tz, now: DateTime<Utc>) -> DateTime<Utc> {
    let first = today_in(tz, now).with_day(1).expect("tanggal 1 selalu ada");
    // Bila 00:00 jatuh di celah DST, ambil instan paling awal sesudahnya.
    let mut midnight = first.and_time(NaiveTime::MIN);
    loop {
        if let Some(local) = tz.from_local_datetime(&midnight).earliest() {
            return local.with_timezone(&Utc);
        }
        midnight += chrono::Duration::minutes(30);
    }
}

/// Jumlah hari tersisa sampai `target`, **inklusif hari ini** (target hari ini = 1).
/// Bernilai ≤ 0 bila target sudah lewat.
pub fn days_left_inclusive(today: NaiveDate, target: NaiveDate) -> i64 {
    (target - today).num_days() + 1
}

/// Selisih hari menuju tanggal tagih (hari ini = 0). Dipakai badge `H-n`.
pub fn days_until(today: NaiveDate, due: NaiveDate) -> i64 {
    (due - today).num_days()
}

/// Jam lokal pengiriman pengingat.
pub const REMINDER_HOUR: u32 = 9;

/// Waktu kirim pengingat H-3: `(due − 3 hari) 09:00` di zona `tz`, dalam UTC (ADR-0004).
pub fn reminder_due_at(due: NaiveDate, tz: Tz) -> DateTime<Utc> {
    let day = due.checked_sub_days(Days::new(3)).unwrap_or(due);
    let local = day.and_time(NaiveTime::from_hms_opt(REMINDER_HOUR, 0, 0).expect("jam valid"));
    // Zona Indonesia tanpa DST, tapi tetap aman untuk zona lain: ambil waktu paling awal yang valid.
    tz.from_local_datetime(&local)
        .earliest()
        .unwrap_or_else(|| Utc.from_utc_datetime(&local).with_timezone(&tz))
        .with_timezone(&Utc)
}

#[cfg(test)]
mod tests {
    use super::*;

    fn d(y: i32, m: u32, day: u32) -> NaiveDate {
        NaiveDate::from_ymd_opt(y, m, day).unwrap()
    }

    #[test]
    fn today_follows_user_timezone_not_utc() {
        // 2026-12-13 18:30 UTC = 2026-12-14 01:30 WIB
        let now = Utc.with_ymd_and_hms(2026, 12, 13, 18, 30, 0).unwrap();
        assert_eq!(today_in(DEFAULT_TZ, now), d(2026, 12, 14));
        assert_eq!(today_in(chrono_tz::UTC, now), d(2026, 12, 13));
    }

    #[test]
    fn days_left_is_inclusive_of_today() {
        assert_eq!(days_left_inclusive(d(2026, 12, 14), d(2026, 12, 14)), 1);
        assert_eq!(days_left_inclusive(d(2026, 12, 14), d(2026, 12, 15)), 2);
        assert_eq!(days_left_inclusive(d(2026, 12, 14), d(2026, 12, 13)), 0);
    }

    #[test]
    fn days_until_due_today_is_zero() {
        assert_eq!(days_until(d(2026, 12, 13), d(2026, 12, 16)), 3);
        assert_eq!(days_until(d(2026, 12, 16), d(2026, 12, 16)), 0);
    }

    #[test]
    fn sub_020_reminder_at_h_minus_3_nine_am_local() {
        // Contoh di docs/testing-strategy.md: tagih 16 Des 2026, WIB → 2026-12-13T02:00:00Z
        let at = reminder_due_at(d(2026, 12, 16), DEFAULT_TZ);
        assert_eq!(at, Utc.with_ymd_and_hms(2026, 12, 13, 2, 0, 0).unwrap());
    }

    #[test]
    fn reminder_respects_other_indonesian_zones() {
        // WIT (UTC+9): 09:00 lokal = 00:00 UTC
        let at = reminder_due_at(d(2026, 12, 16), chrono_tz::Asia::Jayapura);
        assert_eq!(at, Utc.with_ymd_and_hms(2026, 12, 13, 0, 0, 0).unwrap());
    }

    #[test]
    fn parse_tz_accepts_iana_and_rejects_garbage() {
        assert_eq!(parse_tz("Asia/Makassar"), Some(chrono_tz::Asia::Makassar));
        assert_eq!(parse_tz("WIB"), None);
    }

    #[test]
    fn home_003_month_start_follows_the_users_zone() {
        let jkt = chrono_tz::Asia::Jakarta;
        let la = chrono_tz::America::Los_Angeles;
        // 31 Des 2026 17:00 UTC = 1 Jan 2027 00:00 di Jakarta, masih 31 Des 09:00 di Los Angeles
        let now = Utc.with_ymd_and_hms(2026, 12, 31, 17, 0, 0).unwrap();
        assert_eq!(
            month_start_utc(jkt, now),
            Utc.with_ymd_and_hms(2026, 12, 31, 17, 0, 0).unwrap()
        );
        assert_eq!(
            month_start_utc(la, now),
            Utc.with_ymd_and_hms(2026, 12, 1, 8, 0, 0).unwrap()
        );
        let mid = Utc.with_ymd_and_hms(2026, 3, 15, 5, 0, 0).unwrap();
        assert_eq!(
            month_start_utc(jkt, mid),
            Utc.with_ymd_and_hms(2026, 2, 28, 17, 0, 0).unwrap()
        );
    }
}
