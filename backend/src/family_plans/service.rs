//! Aturan murni family plan: iuran per slot, beban host, dan periode berjalan.
//! Pembulatan: docs/glossary.md#pembulatan. FAM-010, FAM-011, FAM-023.

use chrono::{DateTime, Utc};
use chrono_tz::Tz;

use crate::{
    money::{ceil_div, ceil_to},
    time::today_in,
};

/// FAM-010: harga dibagi rata ke SEMUA slot (terisi atau kosong), dibulatkan ke atas ke Rp 100.
pub fn share_per_slot(price: i64, total_slots: i64) -> i64 {
    ceil_to(ceil_div(price, total_slots), 100)
}

/// FAM-011: `price − share × (filled − 1)`, minimal 0. Slot host dihitung terisi, jadi
/// `filled ≥ 1`; selisih pembulatan ke atas bisa membuat hasil mentahnya negatif.
pub fn host_net_cost(price: i64, total_slots: i64, filled_slots: i64) -> i64 {
    let others = (filled_slots - 1).max(0);
    (price - share_per_slot(price, total_slots) * others).max(0)
}

/// FAM-020/023: periode berjalan `YYYY-MM` di zona host. Berganti bulan = periode baru, jadi
/// semua anggota non-host otomatis `unpaid` tanpa job (barisnya belum ada).
pub fn current_period(tz: Tz, now: DateTime<Utc>) -> String {
    today_in(tz, now).format("%Y-%m").to_string()
}

/// Bentuk periode yang sah: `YYYY-MM`, bulan 01–12 (sama dengan CHECK di migrasi).
pub fn is_valid_period(s: &str) -> bool {
    let b = s.as_bytes();
    b.len() == 7
        && b[4] == b'-'
        && b[..4].iter().all(u8::is_ascii_digit)
        && matches!(
            &s[5..],
            "01" | "02" | "03" | "04" | "05" | "06" | "07" | "08" | "09" | "10" | "11" | "12"
        )
}

#[cfg(test)]
mod tests {
    use super::*;
    use chrono::TimeZone;

    #[test]
    fn fam_010_011_table_from_the_design() {
        // (harga, slot, terisi, share, host_net)
        let rows = [
            (186_000, 4, 4, 46_500, 46_500),
            (86_900, 6, 5, 14_500, 28_900),
            (100_000, 3, 1, 33_400, 100_000),
            (50_000, 2, 2, 25_000, 25_000),
        ];
        for (price, total, filled, share, net) in rows {
            assert_eq!(share_per_slot(price, total), share, "share {price}/{total}");
            assert_eq!(
                host_net_cost(price, total, filled),
                net,
                "net {price}/{total}/{filled}"
            );
        }
    }

    #[test]
    fn fam_010_share_is_a_multiple_of_100_and_never_below_the_exact_split() {
        for price in (1_000..=200_000).step_by(1_337) {
            for total in 2..=10 {
                let s = share_per_slot(price, total);
                assert_eq!(s % 100, 0);
                assert!(s * total >= price, "{price}/{total}");
                assert!(
                    s * total < price + 100 * total + total,
                    "{price}/{total}: kelebihan wajar"
                );
            }
        }
    }

    #[test]
    fn fam_011_host_cost_never_goes_negative() {
        // pembulatan ke atas: 1.050 / 10 = 105 → 200; 9 × 200 = 1.800 > 1.050
        assert_eq!(share_per_slot(1_050, 10), 200);
        assert_eq!(host_net_cost(1_050, 10, 10), 0);
    }

    #[test]
    fn fam_011_host_alone_pays_the_full_price_and_filled_zero_is_treated_as_one() {
        assert_eq!(host_net_cost(186_000, 4, 1), 186_000);
        assert_eq!(host_net_cost(186_000, 4, 0), 186_000);
    }

    #[test]
    fn fam_011_each_filled_slot_lowers_the_host_cost() {
        let costs: Vec<i64> = (1..=4).map(|f| host_net_cost(186_000, 4, f)).collect();
        assert_eq!(costs, [186_000, 139_500, 93_000, 46_500]);
    }

    #[test]
    fn fam_023_period_is_the_month_in_the_hosts_zone() {
        let jkt: Tz = "Asia/Jakarta".parse().unwrap();
        let la: Tz = "America/Los_Angeles".parse().unwrap();
        // 31 Des 2026 17:00 UTC = 1 Jan 2027 00:00 WIB = 31 Des 09:00 PST
        let t = Utc.with_ymd_and_hms(2026, 12, 31, 17, 0, 0).unwrap();
        assert_eq!(current_period(jkt, t), "2027-01");
        assert_eq!(current_period(la, t), "2026-12");
        let just_before = Utc.with_ymd_and_hms(2026, 12, 31, 16, 59, 59).unwrap();
        assert_eq!(current_period(jkt, just_before), "2026-12");
        assert_eq!(
            current_period(jkt, Utc.with_ymd_and_hms(2026, 3, 5, 0, 0, 0).unwrap()),
            "2026-03"
        );
    }

    #[test]
    fn fam_020_period_shape_matches_the_database_check() {
        for ok in ["2026-12", "2026-01", "1999-09"] {
            assert!(is_valid_period(ok), "{ok}");
        }
        for bad in [
            "",
            "2026-13",
            "2026-00",
            "2026-1",
            "202612",
            "26-12",
            "2026-12-01",
            "abcd-12",
            "2026/12",
            " 2026-12",
            "2026-1２",
        ] {
            assert!(!is_valid_period(bad), "{bad:?}");
        }
    }
}
